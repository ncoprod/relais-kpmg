import Foundation
import Testing

@testable import Relais

/// The app must decode exactly what the Relais server returns.
@Test func decodesALevel1Answer() throws {
    let json = """
    {"ask_id":"abc","level":"N1","price_eur":500.0,"jurisdiction":"IN","escalation_reasons":[],
     "answer":[{"text":"Withholding applies.","citations":[{"memo_id":"in-2026-001","passage_id":"p1",
       "quote":"Payments for software licences are royalties."}]}],
     "memos":[{"id":"in-2026-001","firm_iso":"IN","author_id":"a-in-1","author_name":"Priya","date":"2026-03-01",
       "valid_until":"2027-03-01","mode":"auto","question":"Q?","jurisdictions":["IN"],"domains":["withholding_tax"],
       "score":80,"matched_terms":["software"],"why":"Same topic."},
      {"id":"in-2026-002","firm_iso":"IN","author_id":"a-in-2","author_name":"Ravi","date":"2026-01-01",
       "valid_until":"2027-01-01","mode":"contact_only","jurisdictions":["IN"],"domains":["transfer_pricing"]}]}
    """
    let r = try decoder.decode(AskResult.self, from: Data(json.utf8))
    #expect(r.isLevel1)
    #expect(r.answer?.first?.citations.first?.memoId == "in-2026-001")
    #expect(r.memos[1].isContactOnly && r.memos[1].question == nil)
}

private let decoder: JSONDecoder = {
    let d = JSONDecoder()
    d.keyDecodingStrategy = .convertFromSnakeCase
    return d
}()

/// POST /ask for N1 now holds the answer back: answer null, a preview, the cited memos and the price.
@Test func decodesALevel1Preview() throws {
    let json = """
    {"ask_id":"4fece5c157cb","level":"N1","answer":null,"price_eur":500.0,"jurisdiction":null,
     "escalation_reasons":[],"preview":{"checked":true},
     "memos":[{"id":"fr-2026-111","firm_iso":"FR","author_id":"a-fr-12","author_name":"Thomas Garnier",
       "author_service":"International Tax","date":"2026-02-24","valid_until":"2029-02-24","mode":"auto",
       "jurisdictions":["FR","LU"],"domains":["withholding_tax"],"question":"Q?","score":50,
       "matched_terms":["rate"],"why":"Same distribution, same parent."}]}
    """
    let r = try decoder.decode(AskResult.self, from: Data(json.utf8))
    #expect(r.isLevel1 && r.answer == nil)
    #expect(r.preview == AnswerPreview(checked: true))
    #expect(r.memos.first?.why == "Same distribution, same parent.")
    let turn = Turn(question: "Q", askedAt: .now, result: r)
    #expect(turn.answer == nil && turn.payments.isEmpty && turn.paidEur == 0)
}

/// POST /ask/{id}/validate returns the re-invoicing lines and the released answer.
@Test func decodesAValidationAndARefund() throws {
    let json = """
    {"payments":[{"payer":"FR","payee":"firm:IT","author_id":"a-it-1","memo_id":"it-2026-001","amount_eur":500.0,
       "reason":"N1 reuse of memo","matter":"2026-0142"}],
     "answer":[{"text":"Withholding applies.","citations":[{"memo_id":"it-2026-001","passage_id":"p2",
       "quote":"Payments for software licences are royalties."}]}],
     "memos":[{"id":"it-2026-001","firm_iso":"IT","author_id":"a-it-1","author_name":"Giulia Romano",
       "date":"2026-01-13","valid_until":"2027-01-13","mode":"auto","jurisdictions":["IT"],"domains":["vat"],
       "question":"Q?","why":"Same invoicing rule."}]}
    """
    let v = try decoder.decode(Validation.self, from: Data(json.utf8))
    #expect(v.payments.first?.matter == "2026-0142")
    var turn = Turn(question: "Q", askedAt: .now, validation: v, matter: "2026-0142", validatedAt: .now)
    #expect(turn.answer?.first?.citations.first?.passageId == "p2")
    #expect(turn.paidEur == 500)
    #expect(Billing.receipt(turn).hasSuffix("refacturés à KPMG Italie sur le dossier 2026-0142."))
    #expect(Billing.canRefund(turn))

    let refund = """
    {"refunds":[{"payer":"firm:IT","payee":"FR","author_id":"a-it-1","memo_id":"it-2026-001","amount_eur":-500.0,
       "matter":"2026-0142","reason":"Not my question"}]}
    """
    turn.refunds = try decoder.decode(RefundResult.self, from: Data(refund.utf8)).refunds
    #expect(turn.refunded && turn.paidEur == 0 && !Billing.canRefund(turn))
}

/// Conversations saved before the preview step (answer inline, `ledger`) still open.
@Test func readsOlderSavedTurns() throws {
    let json = """
    {"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","question":"Q","askedAt":0,
     "result":{"askId":"a","level":"N1","answer":[{"text":"T.","citations":[]}],"memos":[],
       "escalationReasons":[],"priceEur":500},
     "ledger":[{"payer":"FR","payee":"firm:DE","amountEur":400,"reason":"N1"}]}
    """
    let t = try JSONDecoder().decode(Turn.self, from: Data(json.utf8))
    #expect(t.answer?.count == 1 && t.paidEur == 400)
}

@Test func citationsAreNumberedOncePerPassage() {
    let a = Citation(memoId: "m1", passageId: "p1", quote: "q")
    let b = Citation(memoId: "m1", passageId: "p2", quote: "q")
    let index = CitationIndex([.init(text: "One.", citations: [a]), .init(text: "Two.", citations: [b, a])])
    #expect(index.entries.map(\.n) == [1, 2])
    #expect(index.number(a) == 1 && index.number(b) == 2)
}

@Test func plainFrenchForReasonsAndFigures() {
    #expect(humanReason("in-2026-002: contact only").contains("mise en relation"))
    #expect(humanReason("de-2026-004: best match is expired").contains("expiré"))
    #expect(Format.firm("DE") == "KPMG Allemagne")
    #expect(Format.day("2026-03-12") == "12 mars 2026")
    #expect(Format.euros(3000).filter(\.isNumber) == "3000")
    #expect(Format.firm("firm:IT") == "KPMG Italie")
    #expect(Format.list(["a", "b", "c"]) == "a, b et c")
}

@Test func decodesTheExpertQuoteAndTheDecision() throws {
    // as GET /ask/{id}/status returns them (the server)
    let json = """
    [{"kind":"n2_request","at":"2026-11-26T14:40:11+00:00","status":"sent","expert_author_id":"a-de-01","price_eur":3000.0},
     {"kind":"n2_reply","at":"2026-11-26T14:40:12+00:00","accepted":true,"price_eur":1800.0,"message":"Demain 10 h ?"},
     {"kind":"contest","at":"2026-11-26T14:41:00+00:00","ground":"off_topic","accepted":false,"why":"on topic"},
     {"kind":"contest_decision","at":"2026-11-26T14:42:00+00:00","accepted":true,"reviewer_name":"Jonas Weber","note":"B2B"}]
    """
    var turn = Turn(question: "q", askedAt: .now)
    turn.status = try decoder.decode([StatusEvent].self, from: Data(json.utf8))
    #expect(turn.quote?.priceEur == 1800 && turn.quote?.message == "Demain 10 h ?")
    #expect(turn.decision?.reviewerName == "Jonas Weber" && turn.decision?.accepted == true)
    let inbox = """
    [{"request_id":"9a0d","ask_id":"a9fd","question":"VAT on newspapers?","requester_firm":"FR","suggested_price_eur":3000.0}]
    """
    #expect(try decoder.decode([ExpertInboxItem].self, from: Data(inbox.utf8)).first?.suggestedPriceEur == 3000)
    let engaged = """
    {"payments":[{"payer":"FR","payee":"firm:DE","author_id":"a-de-01","author_name":"Katrin Hoffmann","amount_eur":1800.0,"reason":"N2 expert answer","matter":"2026-0413"}]}
    """
    #expect(try decoder.decode(EngageResult.self, from: Data(engaged.utf8)).payments.first?.amountEur == 1800)
    let todo = """
    [{"ask_id":"6c64","question":"SaaS VAT?","requester_firm":"FR","answer":null,"authors":[],"paid_eur":500.0,
      "contests":[{"ground":"other","detail":"B2B only","accepted":null,"why":"the author's firm decides"}],"appeal":null}]
    """
    #expect(try decoder.decode([ContestToDecide].self, from: Data(todo.utf8)).first?.paidEur == 500)
}

@Test func mailtoTakesOnePlainAddressOnly() {
    #expect(mailto("katrin.hoffmann@de.kpmg.example", subject: "Relais : TVA ?")?.absoluteString
            == "mailto:katrin.hoffmann@de.kpmg.example?subject=Relais%20:%20TVA%20?")
    for bad in ["a@b.example?body=secret", "a@b.example,evil@x.example", "a@b.example&cc=evil@x.example",
                "a%40b.example", "not an address"] {
        #expect(mailto(bad) == nil)
    }
}

/// An invitation pasted as one line, as a line of the list, or copied from a PDF where it wraps: all three join.
@Test func invitationSurvivesLineBreaks() throws {
    let json = #"{"v":1,"url":"https://relais.example/equipe/a","key":"\#(String(repeating: "k", count: 40))","model":"\#(Seal.b64(Data(count: 32)))","seat":"a"}"#
    let code = "relais1." + Seal.b64(Data(json.utf8))
    let wrapped = stride(from: 0, to: code.count, by: 50).map { i in
        String(code.dropFirst(i).prefix(50)) }.joined(separator: "\n")
    for pasted in [code, "equipe-a  " + code, wrapped, "  " + wrapped + " \n"] {
        #expect(Invitation.parse(pasted)?.seat == "a")
    }
    #expect(Invitation.parse("relais1.pasuncode") == nil)
    #expect(Invitation.parse("rien") == nil)
}
