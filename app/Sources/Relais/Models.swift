import Foundation

// Mirrors the Relais API. Keys arrive in snake_case and are converted by the decoder.

struct Requester: Codable, Hashable {
    var id: String
    var firmIso: String
}

struct AskRequest: Encodable {
    let question: String
    let jurisdiction: String?
    let requester: Requester
    var progressId: String? = nil  // follows the network engine's steps while it works (GET /progress/{id})
}

/// One step of the network engine on a question, as it happens: the countries it read in the question, the firms that
/// opened their memos on them, the reading, the outcome.
struct EngineStep: Codable, Hashable {
    let step: String
    var countries: [String]?
    var firms: [String]?
    var memos: Int?
    var asked: Int?  // how many firms the engine asked
    var usable: Int?
    var level: String?
    var parts: [String]?
    var passes: Int?          // the engine's passes over the memos (tool calls)
    var cited: Int?           // how many memos the answer rests on (never whose: that is for after payment)
    var quotes: Bool?         // every statement quoted word for word
    var figures: Bool?        // every figure found in the memos
    var until: String?        // the cited memos are in force until
    var covered: Int?
    var aspects: Int?
    var score: Int?
}

/// One country of the question and what answers it: the memos and their firms.
struct FoundPart: Codable, Hashable {
    let country: String
    var memos: [String]?
    var firms: [String]?
    var level: String?
}

struct Citation: Codable, Hashable {
    let memoId: String
    let passageId: String
    let quote: String
}

struct AnswerSentence: Codable, Hashable {
    let text: String
    let citations: [Citation]
}

struct MemoRef: Codable, Hashable, Identifiable {
    let id: String
    let firmIso: String
    let authorId: String
    let authorName: String
    let authorService: String?
    var authorEmail: String?  // a work address: the requester may simply write to the author
    let date: String
    let validUntil: String?
    let mode: String
    let question: String?
    let jurisdictions: [String]?
    let domains: [String]?
    let score: Int?
    let matchedTerms: [String]?
    let why: String?

    var isContactOnly: Bool { mode != "auto" }
}

/// Before payment: checks made by code on the memos, and which aspects of the question the answer covers, never what
/// it says. No sentence or quote counts: the model chooses them, so a question could make them encode the answer.
struct AnswerPreview: Codable, Hashable {
    var checked: Bool?
    var checks: PreviewChecks?
    var coverage: Coverage?
    var found: Found?  // what the engine found, built without seeing the answer
}

/// Before payment, in plain words: does the held answer cover the whole question, how sure the engine is, one sentence
/// per country on what the memo deals with, and a question to ask back when the case is ambiguous. Never the answer.
/// Every field is optional and decoded leniently: an older or partial server must not break the preview.
struct Found: Codable, Hashable {
    var answers: String?  // "all" | "part", from coverage
    var notCovered: [String]?  // aspect keys of the question the answer leaves out (same keys as coverage points)
    var confidence: Confidence?
    var parts: [FoundSummary]?
    var clarify: String?

    var answersAll: Bool { answers == "all" }
    var clarifyText: String? { clarify.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }
}

extension Found {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        answers = try? c.decodeIfPresent(String.self, forKey: .answers)
        notCovered = try? c.decodeIfPresent([String].self, forKey: .notCovered)
        confidence = try? c.decodeIfPresent(Confidence.self, forKey: .confidence)
        parts = try? c.decodeIfPresent([FoundSummary].self, forKey: .parts)
        clarify = try? c.decodeIfPresent(String.self, forKey: .clarify)
    }
}

struct Confidence: Codable, Hashable {
    var score: Double?  // 0 to 100
    var level: String?  // high | medium | low
    var reasons: [String]?
    var factors: [ScoreFactor]?  // how the score is computed: 100 times each weight

    var isLow: Bool { level == "low" }
}

/// One factor of the confidence score: "Cas des mémos", "situation proche", 0.9.
struct ScoreFactor: Codable, Hashable {
    var label: String
    var value: String
    var weight: Double
}

extension Confidence {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        score = try? c.decodeIfPresent(Double.self, forKey: .score)
        level = try? c.decodeIfPresent(String.self, forKey: .level)
        reasons = try? c.decodeIfPresent([String].self, forKey: .reasons)
        factors = try? c.decodeIfPresent([ScoreFactor].self, forKey: .factors)
    }
}

/// One country of the question: which memo answers it, how close its client's situation is to the requester's
/// (exact | close | different), what it deals with. `missing` is kept for older servers (now always empty).
struct FoundSummary: Codable, Hashable {
    var country: String
    var memoId: String?
    var match: String?
    var summary: String?
    var missing: String?
}

extension FoundSummary {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        country = (try? c.decodeIfPresent(String.self, forKey: .country)) ?? ""
        memoId = try? c.decodeIfPresent(String.self, forKey: .memoId)
        match = try? c.decodeIfPresent(String.self, forKey: .match)
        summary = try? c.decodeIfPresent(String.self, forKey: .summary)
        missing = try? c.decodeIfPresent(String.self, forKey: .missing)
    }
}

/// A country of the question that no usable memo answers: nothing about it is in the answer (or in the price); its
/// expert, the author of the closest memo on that country's law, can be contacted for free.
struct OpenPart: Codable, Hashable, Identifiable {
    struct Expert: Codable, Hashable, Identifiable {
        var id: String { authorId }
        var authorId: String
        var authorName: String
        var authorService: String?
        var firmIso: String?
    }
    var id: String { country }
    var country: String
    var experts: [Expert]?
}

/// A memo of another firm on the same situation, but for a client of another country. Not used in the answer, not
/// paid; contacting its author is free.
struct RelatedMemo: Codable, Hashable, Identifiable {
    var id: String
    var firmIso: String
    var authorId: String
    var authorName: String
    var authorService: String?
    var date: String?
    var question: String?
    var jurisdictions: [String]?
    var country: String?  // where that client is
}

extension RelatedMemo {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        firmIso = (try? c.decodeIfPresent(String.self, forKey: .firmIso)) ?? ""
        authorId = (try? c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorName = (try? c.decodeIfPresent(String.self, forKey: .authorName)) ?? ""
        authorService = try? c.decodeIfPresent(String.self, forKey: .authorService)
        date = try? c.decodeIfPresent(String.self, forKey: .date)
        question = try? c.decodeIfPresent(String.self, forKey: .question)
        jurisdictions = try? c.decodeIfPresent([String].self, forKey: .jurisdictions)
        country = try? c.decodeIfPresent(String.self, forKey: .country)
    }
}

/// The signed receipt of a released answer: its SHA-256, each cited memo's SHA-256, the engine's signature, and
/// whether the local bridge verified it against the engine node's public key.
struct Receipt: Codable, Hashable {
    struct MemoPrint: Codable, Hashable { var id: String; var sha256: String }
    var sha256: String?
    var signedBy: String?
    var keyId: String?
    var signature: String?
    var verified: Bool?
    var at: String?
    var memos: [MemoPrint]?
    var signedBody: String?  // the exact bytes the engine signed (base64url)
    var hashedBody: String?  // the exact bytes whose SHA-256 the engine signed: the answer, its brief, memos, payments
    var checkedHere: Bool?   // checked on this Mac by ReceiptCheck (signature, fingerprint, answer shown)
}

extension Receipt {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sha256 = try? c.decodeIfPresent(String.self, forKey: .sha256)
        signedBy = try? c.decodeIfPresent(String.self, forKey: .signedBy)
        keyId = try? c.decodeIfPresent(String.self, forKey: .keyId)
        signature = try? c.decodeIfPresent(String.self, forKey: .signature)
        verified = try? c.decodeIfPresent(Bool.self, forKey: .verified)
        at = try? c.decodeIfPresent(String.self, forKey: .at)
        memos = try? c.decodeIfPresent([MemoPrint].self, forKey: .memos)
        signedBody = try? c.decodeIfPresent(String.self, forKey: .signedBody)
        hashedBody = try? c.decodeIfPresent(String.self, forKey: .hashedBody)
        checkedHere = try? c.decodeIfPresent(Bool.self, forKey: .checkedHere)
    }
}

struct PreviewChecks: Codable, Hashable {
    var wordForWord: Bool?
    var figuresInMemos: Bool?
    var inForceUntil: String?
    var country: CountryCheck?
    var published: Bool?
    var authors: [String]?
}

struct CountryCheck: Codable, Hashable {
    var asked: String?
    var covered: Bool?
}

struct Coverage: Codable, Hashable {
    var points: [CoveredAspect]
    var percent: Int
}

struct CoveredAspect: Codable, Hashable {
    var aspect: String
    var covered: Bool

    /// The server's fixed list of aspects, shown in English.
    var label: String {
        ["rate": "Rate", "threshold": "Threshold", "deadline": "Deadline", "conditions": "Conditions",
         "exemption": "Exemption", "documents": "Supporting documents", "procedure": "Procedure",
         "penalties": "Penalties", "scope": "Scope", "treaty": "Tax treaty"][aspect] ?? aspect
    }
}

struct AskResult: Codable, Hashable, Identifiable {
    let askId: String
    let level: String
    let answer: [AnswerSentence]?  // null for N1 until validated: see `preview`
    var preview: AnswerPreview?
    let memos: [MemoRef]
    let escalationReasons: [String]
    let priceEur: Double
    var n2PriceEur: Double?  // sent with an N1 preview: the price of talking to the author
    let jurisdiction: String?
    var parts: [FoundPart]?
    var related: [RelatedMemo]?  // other firms, same situation, another country's client: not in the answer
    var open: [OpenPart]?  // countries of the question no usable memo answers: each with its expert, free to contact

    var id: String { askId }
    var isLevel1: Bool { level == "N1" }
}

/// One internal re-invoicing line (a refund is the same line with a negative amount).
struct LedgerEntry: Codable, Hashable {
    let payer: String
    let payee: String
    let authorId: String?
    let memoId: String?
    let amountEur: Double
    let reason: String
    var matter: String?
}

/// POST /ask/{id}/validate: the re-invoicing lines, then the answer the server was holding.
struct Validation: Codable, Hashable {
    let payments: [LedgerEntry]
    let answer: [AnswerSentence]?
    let memos: [MemoRef]?
    var brief: Brief? = nil
    var receipt: Receipt? = nil
    var documents: [Memo]? = nil  // the paid memos in full, checked against the signed receipt; kept on this Mac
}

/// The paid answer laid out for reading, one part per country: the engine's title, short answer and key figures (a
/// figure is kept only if the memos give it), then the quotes, each located word for word in its memo by code.
struct Brief: Codable, Hashable {
    let parts: [BriefPart]
}

struct BriefPart: Codable, Hashable, Identifiable {
    var id: String { country }
    let country: String
    var memos: [String]?
    var title: String?
    var summary: String?
    var figures: [BriefFigure]?
    var points: [BriefPoint]?
}

struct BriefFigure: Codable, Hashable {
    let label: String
    let value: String
}

struct BriefPoint: Codable, Hashable {
    let quote: String
    var translation: String?
    let memoId: String
    let passageId: String
}

/// POST /ask/{id}/refund: the contest's outcome. Refunds only when accepted; pending means the author's firm decides.
struct RefundResult: Codable, Hashable {
    let refunds: [LedgerEntry]
    var accepted: Bool?
    var pending: Bool?
    var why: String?
}

/// The fixed grounds a paid answer can be contested on (the server).
enum ContestGround: String, CaseIterable, Identifiable {
    case offTopic = "off_topic", expired, wrongCountry = "wrong_country", badQuote = "bad_quote", other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .offTopic: "The answer does not address my question"
        case .expired: "The memo was expired or superseded"
        case .wrongCountry: "The memo does not cover the requested country"
        case .badQuote: "A quote does not appear in the memo"
        case .other: "Other reason (the author's firm decides)"
        }
    }
}

struct ExpertRequest: Codable, Hashable {
    let requestId: String
    let expertAuthorId: String?
    let priceEur: Double
}

/// GET /ask/{id}/status: what the expert or the author's firm decided, for the requester.
struct StatusEvent: Codable, Hashable {
    let kind: String  // contest, contest_decision, n2_request, n2_reply, n2_payment
    let at: String
    var accepted: Bool?
    var priceEur: Double?
    var message: String?
    var reviewerName: String?
    var note: String?
    var why: String?
    var amountEur: Double?
    var authorName: String?
}

/// An expert's inbox: a colleague's question, sent through Relais.
struct ExpertInboxItem: Codable, Hashable, Identifiable {
    let requestId: String
    let askId: String
    let question: String
    let requesterFirm: String
    let suggestedPriceEur: Double
    var id: String { askId }
}

/// A contest the reviewer of the author's firm decides.
struct ContestToDecide: Codable, Hashable, Identifiable {
    let askId: String
    let question: String
    let requesterFirm: String
    var paidEur: Double?
    var contests: [ContestLine]?
    var appeal: String?
    var id: String { askId }
}

struct ContestLine: Codable, Hashable {
    var ground: String?
    var detail: String?
    var accepted: Bool?
    var why: String?
}

struct EngageResult: Codable, Hashable {
    let payments: [LedgerEntry]
}

struct AuditEvent: Codable, Hashable, Identifiable {
    let seq: Int
    let at: String
    let askId: String?
    let kind: String
    let data: JSONValue
    let prev: String?
    let hash: String?

    var id: Int { seq }
}

struct Health: Codable, Hashable {
    let provider: String
    let engine: String?
    let memos: Int
    let auditLogIntact: Bool
    let firstBrokenEvent: Int?
}

struct AuthorDashboard: Codable, Hashable {
    let authorId: String
    let memos: [MemoRef]
    let uses: Int
    let earningsEur: Double
    let expertRequests: Int
    /// On the network, from the author's firm's node: the questions it released their memos for to the network's
    /// engine, and whether automatic answers are paid at the engine (their payments are then not counted here).
    var released: Int?
    var paidAtEngine: Bool?
}

struct Memo: Codable, Hashable, Identifiable {
    struct Firm: Codable, Hashable { let iso: String; let name: String }
    struct Author: Codable, Hashable { let id: String; let name: String; let service: String? }
    struct Passage: Codable, Hashable, Identifiable { let id: String; let text: String }
    struct Source: Codable, Hashable { let ref: String; let url: String? }

    let id: String
    let firm: Firm
    let author: Author
    let date: String
    let validUntil: String
    let jurisdictions: [String]
    let domains: [String]
    let question: String?
    let solution: String?
    let passages: [Passage]?
    let sources: [Source]?
    let mode: String
}

struct Contribution: Encodable {
    struct Author: Encodable { let id: String; let name: String; let service: String? }
    let text: String
    let filename: String?
    let firmIso: String
    let author: Author
    let mode: String
    let validUntil: String
}

/// One question and what came back. Kept on this Mac; the server's audit log is the record that counts.
struct Turn: Codable, Hashable, Identifiable {
    var id = UUID()
    let question: String
    let askedAt: Date
    var result: AskResult?
    var failure: String?
    var needsSubscription: Bool?  // the failure is the requester's model subscription (missing, refused or expired)
    var ledger: [LedgerEntry]?  // before the preview step, validate returned the lines only
    var validation: Validation?
    var matter: String?
    var validatedAt: Date?
    var refunds: [LedgerEntry]?
    var refundReason: String?
    var contest: String?  // the contest's outcome in plain words, when it did not refund
    var expert: ExpertRequest?
    var status: [StatusEvent]?   // the expert's quote, the author's firm's decision
    var engaged: [LedgerEntry]?  // the expert's quote, accepted
    var appealed: Bool?
    var steps: [EngineStep]?  // the engine's steps, shown while it works and kept above the result
    var confirmed: Bool?  // the requester said the memos found fit their situation (true) or not (false)
    var answeredAt: Date?  // when the engine's result arrived: "Analyse faite en 31 s"

    /// The expert's last reply, if any.
    var quote: StatusEvent? { status?.last { $0.kind == "n2_reply" } }
    var decision: StatusEvent? { status?.last { $0.kind == "contest_decision" } }

    var waiting: Bool { result == nil && failure == nil }
    /// The answer once released by validation (older saves carried it in the result).
    // once paid, only the answer of the validation (the one the receipt is checked against), never the ask's
    var answer: [AnswerSentence]? { validation.map { $0.answer } ?? result?.answer }
    var memos: [MemoRef] { validation?.memos ?? result?.memos ?? [] }
    var brief: Brief? { validation?.brief }
    var receipt: Receipt? { validation?.receipt }
    var related: [RelatedMemo] { (result?.related ?? []).filter { !$0.authorId.isEmpty } }
    var openParts: [OpenPart] { (result?.open ?? []).filter { !$0.country.isEmpty } }
    var payments: [LedgerEntry] { validation?.payments ?? ledger ?? [] }
    var refunded: Bool { !(refunds ?? []).isEmpty }
    /// Net amount re-invoiced for this question, from the server's lines.
    var paidEur: Double { (payments + (refunds ?? [])).reduce(0) { $0 + $1.amountEur } }
}

/// A conversation in the sidebar: a thread of turns, ChatGPT style.
struct Conversation: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var createdAt: Date
    var turns: [Turn]
}

/// Arbitrary JSON, for audit event payloads.
enum JSONValue: Codable, Hashable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }

    /// Short human-readable rendering for the audit timeline.
    var summary: String {
        switch self {
        case .string(let v): v
        case .number(let v): v.rounded() == v ? String(Int(v)) : String(v)
        case .bool(let v): v ? "yes" : "no"
        case .null: "none"
        case .array(let v): v.map(\.summary).joined(separator: ", ")
        case .object(let v): v.keys.sorted().map { "\($0): \(v[$0]!.summary)" }.joined(separator: ", ")
        }
    }
}
