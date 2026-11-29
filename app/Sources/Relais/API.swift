import Foundation

/// Thin HTTP client for the Relais server. One method per API endpoint.
struct RelaisAPI: Sendable {
    var baseURL: URL
    /// Sent with every request (the test network's access key, X-Relais-Access).
    var headers: [String: String] = [:]

    struct ServerError: LocalizedError {
        let status: Int
        let detail: String
        var errorDescription: String? { detail.isEmpty ? "The server responded with \(status)." : detail }
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    /// `model`: the requester's own model subscription, sealed on this Mac for the network's model provider.
    func ask(_ body: AskRequest, model: String? = nil) async throws -> AskResult {
        try await send("POST", "ask", headers: model.map { ["X-Relais-Model": $0] } ?? [:], body: body)
    }
    func progress(_ id: String) async throws -> [EngineStep] {
        struct Steps: Decodable { let steps: [EngineStep] }
        let r: Steps = try await send("GET", "progress/\(id)")
        return r.steps
    }
    /// Pays and opens the answer; `countries`: only these country reports (nil: all of them).
    func validate(_ askId: String, matter: String, countries: [String]? = nil) async throws -> Validation {
        struct Body: Encodable { let matter: String; let countries: [String]? }
        var v: Validation = try await send("POST", "ask/\(askId)/validate", body: Body(matter: matter, countries: countries))
        // the receipt is checked here, on this Mac, with the engine's key pinned in the app: what the bridge says about
        // it does not count (a bridge on a server is not this Mac)
        if let r = v.receipt { v.receipt = ReceiptCheck.checked(r, validation: v, askId: askId) }
        // the full memos kept on this Mac: only those a receipt that holds here names, none without one. Their text is
        // matched to the signed prints by the bridge (it removes the author's e-mail first, so the app cannot recompute
        // that fingerprint itself)
        let signed = v.receipt?.checkedHere == true ? Set((v.receipt?.memos ?? []).map(\.id)) : []
        v.documents = v.documents?.filter { signed.contains($0.id) }
        return v
    }
    /// A contest on a fixed ground: only an accepted contest refunds (reading then cancelling is not free).
    func refund(_ askId: String, reason: String, ground: String) async throws -> RefundResult {
        struct Body: Encodable { let reason: String; let ground: String }
        return try await send("POST", "ask/\(askId)/refund", body: Body(reason: reason, ground: ground))
    }
    func escalate(_ askId: String, expertAuthorId: String? = nil) async throws -> ExpertRequest {
        struct Body: Encodable { let expertAuthorId: String? }
        return try await send("POST", "ask/\(askId)/escalate", body: Body(expertAuthorId: expertAuthorId))
    }
    func audit(_ askId: String) async throws -> [AuditEvent] { try await send("GET", "ask/\(askId)/audit") }
    func status(_ askId: String) async throws -> [StatusEvent] { try await send("GET", "ask/\(askId)/status") }
    func engage(_ askId: String, matter: String) async throws -> EngageResult {
        struct Body: Encodable { let matter: String }
        return try await send("POST", "ask/\(askId)/engage", body: Body(matter: matter))
    }
    func appeal(_ askId: String, detail: String) async throws -> JSONValue {
        struct Body: Encodable { let detail: String }
        return try await send("POST", "ask/\(askId)/appeal", body: Body(detail: detail))
    }
    /// The author space: on a local demo server, the app acts as the author it names (X-Relais-As).
    func inbox(as author: String) async throws -> [ExpertInboxItem] {
        try await send("GET", "experts/me/requests", headers: ["X-Relais-As": author])
    }
    func reply(_ askId: String, as author: String, accept: Bool, priceEur: Double?, message: String) async throws
        -> JSONValue {
        struct Body: Encodable { let accept: Bool; let priceEur: Double?; let message: String }
        return try await send("POST", "experts/requests/\(askId)/reply", headers: ["X-Relais-As": author],
                              body: Body(accept: accept, priceEur: priceEur, message: message))
    }
    func contests(as author: String) async throws -> [ContestToDecide] {
        try await send("GET", "reviews/contests", headers: ["X-Relais-As": author, "X-Relais-Role": "reviewer"])
    }
    func decide(_ askId: String, as author: String, accept: Bool, note: String) async throws -> JSONValue {
        struct Body: Encodable { let accept: Bool; let note: String }
        return try await send("POST", "reviews/contests/\(askId)/decide",
                              headers: ["X-Relais-As": author, "X-Relais-Role": "reviewer"],
                              body: Body(accept: accept, note: note))
    }
    func memo(_ id: String, askId: String?) async throws -> Memo {
        try await send("GET", "memos/\(id)", query: askId.map { [URLQueryItem(name: "ask_id", value: $0)] } ?? [])
    }
    func dashboard(_ authorId: String) async throws -> AuthorDashboard {
        try await send("GET", "authors/\(authorId)/dashboard")
    }
    func contribute(_ body: Contribution) async throws -> MemoRef { try await send("POST", "memos", body: body) }
    func health() async throws -> Health { try await send("GET", "health") }

    private func send<T: Decodable>(
        _ method: String, _ path: String, query: [URLQueryItem] = [], headers: [String: String] = [:],
        body: (some Encodable)? = String?.none
    ) async throws -> T {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 300  // a model call can take a while on a subscription CLI
        for (k, v) in self.headers.merging(headers, uniquingKeysWith: { $1 }) { req.setValue(v, forHTTPHeaderField: k) }
        if let body {
            req.httpBody = try Self.encoder.encode(body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            throw ServerError(status: status, detail: detail ?? String(decoding: data, as: UTF8.self))
        }
        return try Self.decoder.decode(T.self, from: data)
    }
}
