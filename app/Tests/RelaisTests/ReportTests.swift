import Foundation
import PDFKit
import Testing

@testable import Relais

private let decoder: JSONDecoder = {
    let d = JSONDecoder()
    d.keyDecodingStrategy = .convertFromSnakeCase
    return d
}()

/// POST /ask: `preview.found` and `related` decode, and a malformed field does not break the result.
@Test func decodesFoundAndRelated() throws {
    let json = """
    {"ask_id":"a","level":"N1","answer":null,"price_eur":1000,"jurisdiction":null,"escalation_reasons":[],
     "memos":[],
     "preview":{"checked":true,"found":{"answers":"part","not_covered":["deadline"],
       "confidence":{"score":88,"level":"high","reasons":["Couvre tous les points"]},
       "parts":[{"country":"DE","memo_id":"de-2026-001","match":"exact","summary":"Le mémo traite votre cas.","missing":""}],
       "clarify":"Où votre client est-il établi ?"}},
     "related":[{"id":"fr-2026-004","firm_iso":"FR","author_id":"a-fr-02","author_name":"Claire Martin",
       "author_service":"Indirect Tax","date":"2026-03-10","question":null,"jurisdictions":["FR","IN"],"country":"IN"}]}
    """
    let r = try decoder.decode(AskResult.self, from: Data(json.utf8))
    let found = try #require(r.preview?.found)
    #expect(found.answers == "part" && found.notCovered == ["deadline"])
    #expect(found.confidence?.score == 88 && found.confidence?.level == "high")
    #expect(found.parts?.first?.memoId == "de-2026-001" && found.clarifyText == "Où votre client est-il établi ?")
    #expect(r.related?.first?.country == "IN" && r.related?.first?.question == nil)

    let odd = """
    {"ask_id":"a","level":"N1","answer":null,"price_eur":1000,"jurisdiction":null,"escalation_reasons":[],"memos":[],
     "preview":{"found":{"answers":3,"confidence":{"score":"high"},"clarify":null}}}
    """
    let o = try decoder.decode(AskResult.self, from: Data(odd.utf8))
    #expect(o.preview?.found?.answers == nil && o.preview?.found?.confidence?.score == nil && o.related == nil)
    #expect(Format.inCountry("IN") == "in India" && Format.inCountry("US") == "in the United States")
}

/// The report: an A4 PDF, several pages, opens without a password, copying disabled, printing allowed.
@Test func rendersTheReport() throws {
    let receipt = Receipt(sha256: String(repeating: "ab", count: 32), signedBy: "XR", keyId: "9f3c2a71b0d45e88",
                          signature: "MEUCIQ==", verified: true, at: "2026-11-29T15:02:11Z",
                          memos: [.init(id: "de-2026-001", sha256: String(repeating: "cd", count: 32))])
    let memo = MemoRef(id: "de-2026-001", firmIso: "DE", authorId: "a-de-01", authorName: "Katrin Hoffmann",
                       authorService: "Indirect Tax", date: "2026-02-12", validUntil: "2027-02-12", mode: "auto",
                       question: "Q", jurisdictions: ["DE"], domains: ["vat"], score: 90, matchedTerms: nil, why: nil)
    let point = BriefPoint(quote: "B2C supplies are subject to German VAT at 19%.",
                           translation: "Les ventes aux particuliers sont soumises à la TVA allemande de 19 %.",
                           memoId: "de-2026-001", passageId: "p3")
    let part = BriefPart(country: "DE", memos: ["de-2026-001"], title: "TVA allemande", summary: "19 % en B2C.",
                         figures: [.init(label: "Taux", value: "19 %")], points: Array(repeating: point, count: 30))
    let input = ReportPDF.Input(question: "Quelle TVA pour un éditeur SaaS ?", requester: "Camille Martin",
                                firm: "KPMG France", matter: "2026-0142", date: .now, askId: "abc",
                                brief: Brief(parts: [part]),
                                answer: [AnswerSentence(text: "T.", citations: [Citation(memoId: "de-2026-001",
                                    passageId: "p3", quote: point.quote)])],
                                memos: [memo], receipt: receipt)
    let data = ReportPDF.make(input)
    if let out = ProcessInfo.processInfo.environment["RELAIS_PDF_OUT"] { try data.write(to: URL(filePath: out)) }
    let doc = try #require(PDFDocument(data: data))
    #expect(doc.pageCount >= 2)
    #expect(!doc.isLocked && doc.isEncrypted)
    #expect(!doc.allowsCopying && doc.allowsPrinting)
    #expect(ReportPDF.filename(input).hasPrefix("Relais-2026-0142-"))
}
