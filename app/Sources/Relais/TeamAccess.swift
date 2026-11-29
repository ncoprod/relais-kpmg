import CryptoKit
import Foundation
import Security

// The KPMG test network, for teammates: an invitation code says where their bridge is and carries its access key and
// the public key of the network's model provider. Each question carries the teammate's own model subscription
// (Claude or ChatGPT/Codex), sealed here, on this Mac, for that key only: the bridge, the router and the engine pass
// it on without being able to open it, and the network never runs a teammate's question on another subscription.

/// "relais1.<base64url JSON>": {"v": 1, "url", "key", "model", "seat"}.
struct Invitation: Codable, Equatable {
    var url: String
    var key: String
    var model: String
    var seat: String

    static func parse(_ code: String) -> Invitation? {
        // from "relais1." on, every space and line break is dropped: a whole line of the list ("equipe-a relais1.…")
        // and a code copied from a PDF, where it wraps over several lines, both work
        guard let start = code.range(of: "relais1.") else { return nil }
        let raw = String(code[start.lowerBound...].filter { !$0.isWhitespace })
        guard raw.hasPrefix("relais1."), let data = Seal.unb64(String(raw.dropFirst(8))),
              let inv = try? JSONDecoder().decode(Invitation.self, from: data),
              let u = URL(string: inv.url), u.scheme == "https", inv.key.count >= 32,
              Seal.unb64(inv.model)?.count == 32 else { return nil }
        return inv
    }

    var seatLabel: String { "Équipe \(seat.uppercased())" }
}

/// The server seal format, in CryptoKit: an ephemeral X25519 key, HKDF-SHA256 (salt = ephemeral key + recipient
/// key, info "relais/seal/v1"), AES-256-GCM with the associated data; the box is base64url JSON {"epk", "n", "ct"}.
enum Seal {
    static func seal(_ data: Data, for recipient: String, aad: String) throws -> String {
        guard let rpkRaw = unb64(recipient) else { throw CocoaError(.coderInvalidValue) }
        let rpk = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: rpkRaw)
        let eph = Curve25519.KeyAgreement.PrivateKey()
        let epk = eph.publicKey.rawRepresentation
        let shared = try eph.sharedSecretFromKeyAgreement(with: rpk)
        let key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: epk + rpkRaw,
                                                 sharedInfo: Data("relais/seal/v1".utf8), outputByteCount: 32)
        let nonce = AES.GCM.Nonce()
        let box = try AES.GCM.seal(data, using: key, nonce: nonce, authenticating: Data(aad.utf8))
        let json: [String: String] = ["epk": b64(epk), "n": b64(Data(nonce)), "ct": b64(box.ciphertext + box.tag)]
        return b64(try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]))
    }

    static func b64(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func unb64(_ s: String) -> Data? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        t += String(repeating: "=", count: (4 - t.count % 4) % 4)
        return Data(base64Encoded: t)
    }
}

/// The access key and the Claude token live in the login Keychain, never in the preferences or on disk.
enum Keychain {
    private static let service = "com.relais.mac"

    static func get(_ account: String) -> String? {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                  kSecAttrAccount: account, kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func set(_ account: String, _ value: String?) {
        let base: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                     kSecAttrAccount: account]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var add = base
        add[kSecValueData] = Data(value.utf8)
        add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}

/// The teammate's own model subscription.
enum ModelSubscription: String, CaseIterable, Identifiable {
    case claude, codex
    var id: String { rawValue }
    var label: String { self == .claude ? "Claude" : "ChatGPT / Codex" }

    struct Missing: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static let codexFile = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".codex/auth.json")

    /// The Codex app's sign-in on this Mac: its access token only (never its refresh token), read at each question.
    static func codexAccess() throws -> (token: String, exp: Int) {
        guard let d = try? Data(contentsOf: codexFile),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let tokens = j["tokens"] as? [String: Any], let access = tokens["access_token"] as? String else {
            throw Missing(message: "Aucune connexion Codex sur ce Mac. Installez Codex (npm i -g @openai/codex), "
                + "lancez « codex login » avec votre compte ChatGPT, puis réessayez.")
        }
        let parts = access.split(separator: ".")
        guard parts.count == 3, let p = Seal.unb64(String(parts[1])),
              let claims = try? JSONSerialization.jsonObject(with: p) as? [String: Any],
              let exp = (claims["exp"] as? NSNumber)?.intValue else {
            throw Missing(message: "La connexion Codex de ce Mac est illisible : relancez « codex login ».")
        }
        guard exp > Int(Date.now.timeIntervalSince1970) + 120 else {
            throw Missing(message: "La connexion Codex de ce Mac a expiré : lancez « codex » une fois (ou « codex login ») "
                + "pour la renouveler, puis réessayez.")
        }
        return (access, exp)
    }

    /// A sealed subscription is good for one question: 15 minutes, then the model provider refuses it.
    private static var validity: Int { Int(Date.now.timeIntervalSince1970) + 15 * 60 }

    /// The sealed header value for one question (X-Relais-Model), or why there is none.
    func sealed(for invitation: Invitation) throws -> String {
        let body: [String: Any]
        switch self {
        case .claude:
            guard let token = Keychain.get("claude-token"), !token.isEmpty else {
                throw Missing(message: "Collez votre jeton Claude dans Réglages > Modèle (« claude setup-token » "
                    + "dans le Terminal).")
            }
            body = ["provider": "anthropic", "token": token, "exp": Self.validity]
        case .codex:
            let c = try Self.codexAccess()
            body = ["provider": "openai-codex", "token": c.token, "exp": min(c.exp, Self.validity)]
        }
        return try Seal.seal(JSONSerialization.data(withJSONObject: body), for: invitation.model,
                             aad: "relais-model-credential/v1")
    }
}
