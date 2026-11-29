import CryptoKit
import Foundation

/// The signed receipt, checked on this Mac. It holds only if:
///  - the signature (Ed25519) over the exact signed bytes is right on the key of the node that signed, as pinned
///    below in the app (never a key the network sends);
///  - those bytes are a receipt ("relais-receipt") from that node;
///  - the fingerprinted bytes hash (SHA-256) to the fingerprint the engine signed, are for the same question, and
///    hold exactly what this app shows: the answer with its citations, the brief, the payments, the memo prints;
///  - and it is for the question asked (its id), not a receipt of another question replayed.
/// A receipt without those bytes (an older server) is shown as not verified.
enum ReceiptCheck {
    /// The test network's engine signing key (Ed25519, raw, base64url). The engine's public key, as published for the network.
    static let pinned: [String: String] = ["XR": "rhWE5NZx4OcUh5I19uNnXCYTQnDCQYb20x-cEdIXyEM"]

    /// The receipt as checked here. When it holds, what the app shows of it (fingerprint, memo prints, date) is
    /// taken from the signed bytes, never from the fields the bridge sent next to them.
    static func checked(_ receipt: Receipt, validation v: Validation, askId: String) -> Receipt {
        var r = receipt
        let s = verifiedBody(receipt, validation: v, askId: askId)
        r.checkedHere = s != nil
        r.verified = s != nil
        if let s {
            r.sha256 = s.sha256
            r.memos = s.memos
            r.at = s.ts.map { ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: TimeInterval($0))) }
            r.keyId = r.signedBy.flatMap { pinned[$0] }.flatMap(unb64).map { String(hex(SHA256.hash(data: $0)).prefix(16)) }
        } else {  // nothing the bridge said about it is shown as checked
            r.sha256 = nil
            r.keyId = nil
            r.memos = nil
        }
        return r
    }

    struct Signed: Decodable {
        let kind: String?, node: String?, askId: String?, sha256: String?, ts: Int?
        let memos: [Receipt.MemoPrint]?
    }

    static func holds(_ r: Receipt, validation v: Validation, askId: String, keys: [String: String] = pinned) -> Bool {
        verifiedBody(r, validation: v, askId: askId, keys: keys) != nil
    }

    /// The signed body, if: the signature is right on the pinned key of the node that signed; it is a receipt from that
    /// node for this question; the fingerprinted bytes hash to the signed fingerprint, are for this question, and hold
    /// exactly what the app shows: every sentence with its citations, the brief, the payments, the memo prints.
    static func verifiedBody(_ r: Receipt, validation v: Validation, askId: String,
                             keys: [String: String] = pinned) -> Signed? {
        struct Hashed: Decodable {
            let askId: String?
            let answer: [AnswerSentence]?
            let brief: Brief?
            let memos: [Receipt.MemoPrint]?
            let payments: [LedgerEntry]?
        }
        guard let node = r.signedBy, let key = keys[node].flatMap(unb64), let sig = r.signature.flatMap(unb64),
              let signed = r.signedBody.flatMap(unb64), let hashed = r.hashedBody.flatMap(unb64),
              let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
              pub.isValidSignature(sig, for: signed) else { return nil }
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        guard let s = try? d.decode(Signed.self, from: signed), s.kind == "relais-receipt", s.node == node,
              s.askId == askId, let h = try? d.decode(Hashed.self, from: hashed), h.askId == askId,
              hex(SHA256.hash(data: hashed)) == s.sha256 else { return nil }
        guard let shownAnswer = v.answer, let signedAnswer = h.answer, signedAnswer == shownAnswer,
              h.brief == v.brief, let signedPayments = h.payments, signedPayments == v.payments,
              (h.memos ?? []) == (s.memos ?? []),
              let shown = v.memos.map({ $0.map(\.id) }), let prints = s.memos.map({ $0.map(\.id) }),
              shown.count == prints.count, Set(shown).count == shown.count, Set(shown) == Set(prints)
        else { return nil }
        return s
    }

    static func unb64(_ s: String) -> Data? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }

    static func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }
}
