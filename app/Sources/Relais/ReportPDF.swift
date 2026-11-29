import AppKit
import CoreText
import CryptoKit
import PDFKit
import SwiftUI

/// The paid answer as an A4 PDF report: who asked, on which matter, the answer laid out like the app (in short, then
/// one section per country), then the sources with their fingerprints and the engine's signature. Every page carries a
/// diagonal watermark naming the requester and a footer with the answer's fingerprint. Copying text is disabled
/// (printing stays allowed) with a random owner password; no password is needed to open it.
enum ReportPDF {
    struct Input {
        var question: String
        var requester: String
        var firm: String  // "KPMG France"
        var matter: String?
        var date: Date
        var askId: String?
        var brief: Brief?
        var answer: [AnswerSentence]
        var memos: [MemoRef]
        var receipt: Receipt?
    }

    static func input(_ turn: Turn, requester: String, firmIso: String) -> Input {
        Input(question: turn.question, requester: requester, firm: Format.firm(firmIso),
              matter: turn.matter ?? turn.payments.compactMap(\.matter).first,
              date: turn.validatedAt ?? .now, askId: turn.result?.askId, brief: turn.brief,
              answer: turn.answer ?? [], memos: turn.memos, receipt: turn.receipt)
    }

    /// "Relais-2026-0142-2026-11-29.pdf"
    static func filename(_ input: Input) -> String {
        let matter = (input.matter ?? "matter").replacingOccurrences(of: "/", with: "-")
        return "Relais-\(matter)-\(input.date.formatted(.iso8601.year().month().day())).pdf"
    }

    /// The receipt's fingerprint of the released answer, or one computed here from its text when the server sent none.
    static func fingerprint(_ input: Input) -> (hex: String, signed: Bool) {
        if let h = input.receipt?.sha256, !h.isEmpty { return (h, true) }
        let text = input.answer.map(\.text).joined(separator: "\n")
        let digest = SHA256.hash(data: Data(text.utf8))
        return (digest.map { String(format: "%02x", $0) }.joined(), false)
    }

    static func make(_ input: Input) -> Data {
        let print = fingerprint(input)
        let layout = Layout()
        Body(input: input, fingerprint: print.hex, layout: layout).build()

        let day = input.date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "en_GB")))
        let mark = [input.requester, input.firm, input.matter.map { "Matter \($0)" }, day, "Confidential"]
            .compactMap { $0 }.joined(separator: " · ")
        let keywords = ["Relais", input.matter.map { "matter \($0)" }, "sha256:\(print.hex)",
                        input.receipt?.keyId.map { "key \($0)" }].compactMap { $0 }.joined(separator: "; ")
        // random owner password, 32 characters (the PDF limit): nobody can lift the copy restriction
        let password = String((0..<2).map { _ in UUID().uuidString }.joined().replacingOccurrences(of: "-", with: "").prefix(32))
        let info: [CFString: Any] = [
            kCGPDFContextTitle: "Relais — Answer to your question",
            kCGPDFContextAuthor: "\(input.requester), \(input.firm)",
            kCGPDFContextSubject: String(input.question.prefix(240)),
            kCGPDFContextKeywords: keywords,
            kCGPDFContextCreator: "Relais for macOS",
            kCGPDFContextOwnerPassword: password,
            kCGPDFContextAllowsCopying: kCFBooleanFalse as Any,
            kCGPDFContextAllowsPrinting: kCFBooleanTrue as Any,
            kCGPDFContextEncryptionKeyLength: 128,
        ]

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return Data() }
        var box = CGRect(origin: .zero, size: Layout.page)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &box, info as CFDictionary) else { return Data() }
        let total = layout.pages.count
        for (i, ops) in layout.pages.enumerated() {
            ctx.beginPDFPage(nil)
            ctx.textMatrix = .identity
            for op in ops { op(ctx) }
            watermark(ctx, mark)
            footer(ctx, fingerprint: print.hex, page: i + 1, of: total)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    // MARK: Page furniture

    private static func watermark(_ ctx: CGContext, _ text: String) {
        let line = CTLineCreateWithAttributedString(Style.run(text, Style.font(9, .medium), Style.grey(0.55, alpha: 0.13)))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.saveGState()
        ctx.translateBy(x: Layout.page.width / 2, y: Layout.page.height / 2)
        ctx.rotate(by: .pi / 6)
        let step = width + 48
        for row in -9...9 {
            let shift = row.isMultiple(of: 2) ? 0 : step / 2
            for col in -3...3 {
                ctx.textPosition = CGPoint(x: CGFloat(col) * step - width / 2 + shift, y: CGFloat(row) * 76)
                CTLineDraw(line, ctx)
            }
        }
        ctx.restoreGState()
    }

    private static func footer(_ ctx: CGContext, fingerprint: String, page: Int, of total: Int) {
        let y: CGFloat = 34
        ctx.setFillColor(Style.grey(0.85))
        ctx.fill(CGRect(x: Layout.margin, y: y + 14, width: Layout.page.width - 2 * Layout.margin, height: 0.5))
        let left = CTLineCreateWithAttributedString(Style.run("Relais · Confidential", Style.font(7.5), Style.grey(0.45)))
        ctx.textPosition = CGPoint(x: Layout.margin, y: y)
        CTLineDraw(left, ctx)
        let rightText = "Fingerprint \(fingerprint.prefix(16)) · page \(page)/\(total)"
        let right = CTLineCreateWithAttributedString(Style.run(rightText, Style.mono(7.5), Style.grey(0.45)))
        let w = CGFloat(CTLineGetTypographicBounds(right, nil, nil, nil))
        ctx.textPosition = CGPoint(x: Layout.page.width - Layout.margin - w, y: y)
        CTLineDraw(right, ctx)
    }
}

// MARK: Styles

private enum Style {
    // Brand families: Funnel Sans for text, Funnel Display for titles (17 pt and up), Martian Mono for references.
    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let w: CGFloat = weight >= .bold ? 700 : weight >= .semibold ? 600 : weight >= .medium ? 500 : 400
        let family = size >= 17 && weight >= .semibold ? BrandFont.display : BrandFont.sans
        return BrandFont.ctFont(family, size, w).map { $0 as NSFont } ?? NSFont.systemFont(ofSize: size, weight: weight)
    }
    static func italic(_ size: CGFloat) -> NSFont {
        NSFontManager.shared.convert(font(size), toHaveTrait: .italicFontMask)
    }
    static func mono(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let w: CGFloat = weight >= .semibold ? 600 : weight >= .medium ? 500 : 400
        return BrandFont.ctFont(BrandFont.mono, size * 0.92, w, width: 100).map { $0 as NSFont }
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    }

    static func grey(_ white: CGFloat, alpha: CGFloat = 1) -> CGColor { CGColor(gray: white, alpha: alpha) }
    // Relais brand on paper: Gunmetal ink, the orange text tone (#A8360A, AA on white), success green
    static let ink = CGColor(srgbRed: 0x12 / 255, green: 0x14 / 255, blue: 0x17 / 255, alpha: 1)
    static let secondary = CGColor(srgbRed: 0x2A / 255, green: 0x2E / 255, blue: 0x34 / 255, alpha: 1)
    static let tertiary = CGColor(srgbRed: 0x56 / 255, green: 0x5C / 255, blue: 0x65 / 255, alpha: 1)
    static let accent = CGColor(srgbRed: 0xA8 / 255, green: 0x36 / 255, blue: 0x0A / 255, alpha: 1)
    static let good = CGColor(srgbRed: 0x1F / 255, green: 0x9A / 255, blue: 0x6A / 255, alpha: 1)
    static let danger = CGColor(srgbRed: 0.78, green: 0.16, blue: 0.16, alpha: 1)
    static let boxFill = CGColor(srgbRed: 0xF7 / 255, green: 0xF8 / 255, blue: 0xF9 / 255, alpha: 1)
    static let boxLine = CGColor(srgbRed: 0xD9 / 255, green: 0xDC / 255, blue: 0xE1 / 255, alpha: 1)

    static func paragraph(spacing: CGFloat = 0, before: CGFloat = 0, line: CGFloat = 1.25, indent: CGFloat = 0,
                          tab: CGFloat? = nil) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = line
        p.paragraphSpacing = spacing
        p.paragraphSpacingBefore = before
        p.headIndent = indent
        if let tab {
            p.tabStops = [NSTextTab(textAlignment: .left, location: tab)]
            p.defaultTabInterval = tab
        }
        return p
    }

    static func run(_ text: String, _ font: NSFont, _ color: CGColor, _ para: NSParagraphStyle? = nil,
                    tracking: CGFloat = 0) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        if let para { attrs[.paragraphStyle] = para }
        if tracking != 0 { attrs[.kern] = tracking }
        return NSAttributedString(string: text, attributes: attrs)
    }
}

/// Builds an attributed string piece by piece.
private struct Rich {
    let s = NSMutableAttributedString()
    @discardableResult
    func add(_ text: String, _ font: NSFont, _ color: CGColor = Style.ink, _ para: NSParagraphStyle? = nil,
             tracking: CGFloat = 0) -> Rich {
        s.append(Style.run(text, font, color, para, tracking: tracking))
        return self
    }
}

// MARK: Layout: blocks flowed top to bottom over A4 pages

private final class Layout {
    static let page = CGSize(width: 595.28, height: 841.89)
    static let margin: CGFloat = 56
    let top: CGFloat = 60
    let bottom: CGFloat = 70  // room for the footer

    var pages: [[(CGContext) -> Void]] = [[]]
    var y: CGFloat = 60  // from the top of the page
    var width: CGFloat { Self.page.width - 2 * Self.margin }
    private var limit: CGFloat { Self.page.height - bottom }
    var room: CGFloat { limit - y }

    func newPage() { pages.append([]); y = top }
    func draw(_ op: @escaping (CGContext) -> Void) { pages[pages.count - 1].append(op) }
    func space(_ h: CGFloat) { y = min(y + h, limit) }
    /// Starts a new page unless `h` points still fit (keeps a heading with what follows).
    func keep(_ h: CGFloat) { if room < h { newPage() } }

    func height(_ s: NSAttributedString, width w: CGFloat) -> CGFloat {
        let fs = CTFramesetterCreateWithAttributedString(s)
        return ceil(CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRange(), nil,
                                                                 CGSize(width: w, height: .greatestFiniteMagnitude), nil).height)
    }

    /// Flows text over as many pages as it needs. `rule` draws a thin bar on its left, page by page.
    func text(_ s: NSAttributedString, indent: CGFloat = 0, rule: CGColor? = nil) {
        guard s.length > 0 else { return }
        let fs = CTFramesetterCreateWithAttributedString(s)
        let x = Self.margin + indent
        let w = width - indent
        var start = 0
        var fresh = false
        while start < s.length {
            if room < 14 { newPage() }
            let rect = CGRect(x: x, y: Self.page.height - y - room, width: w, height: room)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: start, length: 0), CGPath(rect: rect, transform: nil), nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length == 0 {
                if fresh { return }  // a line taller than a page: give up rather than loop
                newPage(); fresh = true; continue
            }
            fresh = false
            let used = ceil(CTFramesetterSuggestFrameSizeWithConstraints(
                fs, visible, nil, CGSize(width: w, height: .greatestFiniteMagnitude), nil).height)
            draw { ctx in CTFrameDraw(frame, ctx) }
            if let rule {
                let bar = CGRect(x: Self.margin, y: Self.page.height - y - used, width: 1.5, height: used)
                draw { ctx in ctx.setFillColor(rule); ctx.fill(bar) }
            }
            y += used
            start = visible.location + visible.length
            if start < s.length { newPage() }
        }
    }

    /// Text in a rounded, filled box; moves to a new page if it does not fit, flows unboxed if longer than a page.
    func box(_ s: NSAttributedString, padding: CGFloat = 14) {
        let inner = width - 2 * padding
        let h = height(s, width: inner) + 2 * padding
        if h > room { newPage() }
        if h > room { text(s); return }
        let rect = CGRect(x: Self.margin, y: Self.page.height - y - h, width: width, height: h)
        let fs = CTFramesetterCreateWithAttributedString(s)
        let frame = CTFramesetterCreateFrame(fs, CFRange(), CGPath(rect: rect.insetBy(dx: padding, dy: padding), transform: nil), nil)
        draw { ctx in
            let path = CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil)
            ctx.addPath(path); ctx.setFillColor(Style.boxFill); ctx.fillPath()
            ctx.addPath(path); ctx.setStrokeColor(Style.boxLine); ctx.setLineWidth(0.5); ctx.strokePath()
            CTFrameDraw(frame, ctx)
        }
        y += h
    }

    /// Key figures: up to three boxes per row, value over label.
    func figures(_ items: [(value: String, label: String)]) {
        let perRow = min(3, items.count)
        guard perRow > 0 else { return }
        let gap: CGFloat = 8
        let cell = (width - gap * 2) / 3  // a third of the width, even for one figure
        for chunk in stride(from: 0, to: items.count, by: perRow).map({ Array(items[$0..<min($0 + perRow, items.count)]) }) {
            let texts = chunk.map { f in
                Rich().add(f.value + "\n", Style.font(15, .semibold), Style.ink, Style.paragraph(spacing: 2, line: 1.1))
                    .add(f.label, Style.font(8.5), Style.secondary, Style.paragraph(line: 1.2)).s
            }
            let h = (texts.map { height($0, width: cell - 20) }.max() ?? 0) + 20
            keep(h)
            for (i, t) in texts.enumerated() {
                let rect = CGRect(x: Self.margin + CGFloat(i) * (cell + gap), y: Self.page.height - y - h, width: cell, height: h)
                let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(t), CFRange(),
                                                     CGPath(rect: rect.insetBy(dx: 10, dy: 10), transform: nil), nil)
                draw { ctx in
                    let path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
                    ctx.addPath(path); ctx.setStrokeColor(Style.boxLine); ctx.setLineWidth(0.5); ctx.strokePath()
                    CTFrameDraw(frame, ctx)
                }
            }
            y += h + gap
        }
    }

    func rule() {
        let r = CGRect(x: Self.margin, y: Self.page.height - y, width: width, height: 0.5)
        draw { ctx in ctx.setFillColor(Style.boxLine); ctx.fill(r) }
    }
}

// MARK: Content

private struct Body {
    let input: ReportPDF.Input
    let fingerprint: String
    let layout: Layout

    private var index: CitationIndex { CitationIndex(input.answer) }

    func build() {
        header()
        if let brief = input.brief, !brief.parts.isEmpty {
            inShort(brief)
            for part in brief.parts { section(part) }
        } else {
            prose()
        }
        sources()
    }

    private func header() {
        layout.text(Rich().add("RELAIS", Style.font(8, .semibold), Style.accent, tracking: 1.6).s)
        layout.space(4)
        layout.text(Rich().add("Relais — Answer to your question", Style.font(21, .semibold)).s)
        layout.space(12)
        let tab = Style.paragraph(spacing: 3, line: 1.2, indent: 92, tab: 92)
        let meta = Rich()
        func row(_ k: String, _ v: String) {
            meta.add(k + "\t", Style.font(9), Style.tertiary, tab).add(v + "\n", Style.font(9.5, .medium), Style.ink, tab)
        }
        row("Requested by", "\(input.requester), \(input.firm)")
        if let m = input.matter { row("Matter code", m) }
        row("Date", input.date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "en_GB"))))
        if let id = input.askId { row("Reference", id) }
        layout.text(meta.s)
        layout.space(18)
        layout.text(Rich().add("Your question", Style.font(9, .semibold), Style.tertiary).s)
        layout.space(4)
        layout.box(Rich().add(input.question, Style.font(10.5), Style.ink, Style.paragraph(line: 1.3)).s, padding: 12)
        layout.space(20)
    }

    private func inShort(_ brief: Brief) {
        let parts = brief.parts.filter { !($0.summary ?? "").isEmpty }
        guard !parts.isEmpty else { return }
        let tab = Style.paragraph(spacing: 8, line: 1.3, indent: 86, tab: 86)
        let r = Rich().add("In brief\n", Style.font(9, .semibold), Style.tertiary, Style.paragraph(spacing: 8))
        for (i, p) in parts.enumerated() {
            r.add(Format.country(p.country) + "\t", Style.font(9.5, .semibold), Style.accent, tab)
            r.add(p.summary! + (i < parts.count - 1 ? "\n" : ""), Style.font(11.5), Style.ink, tab)
        }
        layout.keep(80)
        layout.box(r.s, padding: 16)
        layout.space(22)
    }

    private func section(_ part: BriefPart) {
        layout.keep(120)
        layout.text(Rich().add(Format.country(part.country).uppercased(), Style.font(8, .semibold), Style.accent, tracking: 1).s)
        layout.space(3)
        let title = (part.title ?? "").isEmpty ? Format.country(part.country) : part.title!
        layout.text(Rich().add(title, Style.font(15, .semibold), Style.ink, Style.paragraph(line: 1.15)).s)
        layout.space(10)
        if let figures = part.figures, !figures.isEmpty {
            layout.figures(figures.map { ($0.value, $0.label) })
            layout.space(4)
        }
        for point in part.points ?? [] {
            let r = Rich()
            let translated = !(point.translation ?? "").isEmpty
            r.add((translated ? point.translation! : "“\(point.quote)”") + "\n", Style.font(10.5), Style.ink,
                  Style.paragraph(spacing: 4, line: 1.3))
            if translated {
                r.add("“\(point.quote)”\n", Style.italic(9), Style.tertiary, Style.paragraph(spacing: 4, line: 1.25))
            }
            let n = index.entries.first { $0.citation.memoId == point.memoId && $0.citation.passageId == point.passageId }?.n
            r.add((n.map { "[\($0)] " } ?? "") + "Memo \(point.memoId) · \(passage(point.passageId))",
                  Style.font(8), Style.accent, Style.paragraph(line: 1.2))
            layout.keep(40)
            layout.text(r.s, indent: 12, rule: Style.boxLine)
            layout.space(10)
        }
        let refs = (part.memos ?? []).compactMap { id in input.memos.first { $0.id == id } }
        if !refs.isEmpty {
            layout.text(Rich().add(refs.map { "Source: memo \($0.id) · \($0.authorName), \(Format.firm($0.firmIso)), \(Format.month($0.date))" }
                .joined(separator: "\n"), Style.font(8), Style.tertiary, Style.paragraph(line: 1.3)).s)
        }
        layout.space(22)
    }

    /// No laid-out answer (older server): the sentences, each with its source numbers, then the quotes.
    private func prose() {
        layout.text(Rich().add("Answer", Style.font(15, .semibold)).s)
        layout.space(8)
        let r = Rich()
        for s in input.answer {
            r.add(s.text.trimmingCharacters(in: .newlines), Style.font(10.5), Style.ink, Style.paragraph(spacing: 6, line: 1.35))
            let ns = Array(Set(s.citations.compactMap(index.number))).sorted()
            if !ns.isEmpty { r.add(" [" + ns.map(String.init).joined(separator: ", ") + "]", Style.font(8, .semibold), Style.accent) }
            r.add(s.text.hasSuffix("\n") ? "\n" : " ", Style.font(10.5))
        }
        layout.text(r.s)
        layout.space(14)
        for e in index.entries {
            let q = Rich()
                .add("[\(e.n)] “\(e.citation.quote)”\n", Style.italic(9), Style.secondary, Style.paragraph(spacing: 2, line: 1.25))
                .add("Memo \(e.citation.memoId) · \(passage(e.citation.passageId))", Style.font(8), Style.accent)
            layout.keep(36)
            layout.text(q.s, indent: 12, rule: Style.boxLine)
            layout.space(8)
        }
        layout.space(14)
    }

    private func sources() {
        layout.keep(180)
        layout.rule()
        layout.space(16)
        layout.text(Rich().add("Sources and authenticity", Style.font(15, .semibold)).s)
        layout.space(10)
        let prints = Dictionary((input.receipt?.memos ?? []).map { ($0.id, $0.sha256) }, uniquingKeysWith: { a, _ in a })
        for m in input.memos {
            let r = Rich()
            r.add(m.id, Style.mono(9, .semibold), Style.ink)
            r.add("  " + [m.authorName, m.authorService, Format.firm(m.firmIso)].compactMap { $0 }.joined(separator: ", ") + "\n",
                  Style.font(9.5), Style.ink, Style.paragraph(spacing: 2, line: 1.25))
            let dates = ["Dated \(Format.day(m.date))", m.validUntil.map { "in force until \(Format.day($0))" }]
                .compactMap { $0 }.joined(separator: " · ")
            r.add(dates + "\n", Style.font(8.5), Style.tertiary, Style.paragraph(spacing: 2, line: 1.25))
            r.add("SHA-256  " + (prints[m.id] ?? "not provided"), Style.mono(7.5), Style.secondary, Style.paragraph(line: 1.2))
            layout.keep(44)
            layout.text(r.s, indent: 12, rule: Style.boxLine)
            layout.space(10)
        }
        layout.space(6)

        let r = Rich()
        let receipt = input.receipt
        r.add("Answer fingerprint (SHA-256)\n", Style.font(9, .semibold), Style.tertiary, Style.paragraph(spacing: 3))
        r.add(fingerprint + "\n", Style.mono(8.5, .medium), Style.ink, Style.paragraph(spacing: 8))
        if let receipt {
            let key = receipt.keyId ?? "unknown"
            let at = receipt.at.flatMap { try? Date($0, strategy: .iso8601) }
                .map { " on " + $0.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Locale(identifier: "en_GB"))) } ?? ""
            r.add("Signed by the Relais engine (key \(key))\(at)\n", Style.font(10), Style.ink, Style.paragraph(spacing: 3))
            if let sig = receipt.signature, !sig.isEmpty {
                r.add("Signature  \(sig.prefix(44))…\n", Style.mono(7.5), Style.tertiary, Style.paragraph(spacing: 8))
            }
            if receipt.verified == true {
                r.add("Signature verified ✓", Style.font(11, .semibold), Style.good)
            } else {
                r.add("⚠ Signature NOT verified: this report cannot be authenticated. Do not rely on it without checking.",
                      Style.font(10.5, .semibold), Style.danger, Style.paragraph(line: 1.25))
            }
        } else {
            r.add("⚠ No signed receipt accompanies this answer: the fingerprint above was computed on this Mac and "
                  + "its authenticity cannot be verified.", Style.font(10.5, .semibold), Style.danger, Style.paragraph(line: 1.25))
        }
        layout.box(r.s, padding: 14)
        layout.space(12)
        layout.text(Rich().add("Each point quotes an exact excerpt from a memo, matched word for word by the engine. "
                               + "Review before signing. Confidential document, prepared for \(input.requester).",
                               Style.font(8), Style.tertiary, Style.paragraph(line: 1.3)).s)
    }

    /// "p3" -> "passage 3"
    private func passage(_ id: String) -> String {
        id.hasPrefix("p") ? "passage " + id.dropFirst() : id
    }
}

// MARK: The in-app viewer

struct ReportDocument: Identifiable {
    let id = UUID()
    let data: Data
    let filename: String
}

struct ReportSheet: View {
    let doc: ReportDocument
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PDF report").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                    Text(doc.filename).font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(QuietButtonStyle(outlined: true))
                    .keyboardShortcut(.cancelAction)
                Button("Save…", action: save)
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut("s", modifiers: .command)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            Hairline()
            PDFKitView(data: doc.data)
        }
        .frame(minWidth: 640, idealWidth: 760, minHeight: 600, idealHeight: 880)
        .background(RelaisColor.sheet)
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = doc.filename
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try doc.data.write(to: url, options: .atomic)
            model.show("Report saved")
        } catch {
            model.show(error.localizedDescription)
        }
    }
}

struct PDFKitView: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = NSColor.underPageBackgroundColor
        view.document = PDFDocument(data: data)
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {}
}
