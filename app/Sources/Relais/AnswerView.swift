import SwiftUI

/// One number per distinct (memo, passage), in order of first use.
struct CitationIndex {
    struct Entry: Hashable { let n: Int; let citation: Citation }
    let entries: [Entry]

    init(_ answer: [AnswerSentence]) {
        var seen: [String: Int] = [:]
        var list: [Entry] = []
        for c in answer.flatMap(\.citations) {
            let key = c.memoId + "/" + c.passageId
            if seen[key] == nil {
                seen[key] = list.count + 1
                list.append(Entry(n: list.count + 1, citation: c))
            }
        }
        entries = list
    }

    func number(_ c: Citation) -> Int? {
        entries.first { $0.citation.memoId == c.memoId && $0.citation.passageId == c.passageId }?.n
    }
}

/// Who gets the re-invoicing, from the server's lines or, before validation, from the cited memos.
enum Billing {
    static let refundDays = 7

    /// The country reports a requester can take one by one: an answer with two parts or more, each naming its firms.
    static func reports(_ result: AskResult) -> [FoundPart] {
        let parts = (result.parts ?? []).filter { !$0.country.isEmpty && !($0.firms ?? []).isEmpty }
        return parts.count > 1 ? parts : []
    }

    /// What the chosen reports cost, priced as the server does: the offer's price shared by firm, so two reports
    /// from one firm cost one share.
    static func price(_ result: AskResult, taking countries: Set<String>) -> Double {
        let parts = reports(result)
        guard !parts.isEmpty, countries.count < parts.count else { return result.priceEur }
        let every = Set(parts.flatMap { $0.firms ?? [] })
        let some = Set(parts.filter { countries.contains($0.country) }.flatMap { $0.firms ?? [] })
        return every.isEmpty ? result.priceEur : (result.priceEur * Double(some.count) / Double(every.count)).rounded()
    }

    static func firms(_ turn: Turn) -> [String] {
        let payees = turn.payments.map(\.payee).filter { $0.hasPrefix("firm:") }
        let isos = payees.isEmpty ? turn.memos.map(\.firmIso) : payees.map { String($0.dropFirst(5)) }
        var seen = Set<String>()
        return isos.filter { seen.insert($0).inserted }.map(Format.firm)
    }

    /// "500 € refacturés à KPMG Italie sur le dossier 2026-0142."
    static func receipt(_ turn: Turn) -> String {
        let paid = turn.payments.reduce(0) { $0 + $1.amountEur }
        let matter = turn.matter ?? turn.payments.compactMap(\.matter).first
        return "\(Format.euros(paid)) refacturés à \(Format.list(firms(turn)))"
            + (matter.map { " sur le dossier \($0)." } ?? ".")
    }

    static func canRefund(_ turn: Turn) -> Bool {
        guard !turn.payments.isEmpty, !turn.refunded, turn.contest == nil else { return false }
        guard let at = turn.validatedAt else { return true }
        return Date.now.timeIntervalSince(at) < Double(refundDays) * 86_400
    }
}

// MARK: Level 1: preview, then the answer once validated

struct LevelOneTurn: View {
    let turn: Turn
    let result: AskResult
    let showDisclaimer: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    /// Just arrived (the preview or the paid answer): its blocks enter one after another.
    private var fresh: Bool {
        guard let at = turn.validatedAt ?? turn.answeredAt else { return false }
        return Date().timeIntervalSince(at) < 4
    }

    var body: some View {
        Group {
            if turn.refunded {
                RefundedView(turn: turn, result: result)
            } else if let answer = turn.answer {
                LevelOneAnswer(turn: turn, result: result, answer: answer, showDisclaimer: showDisclaimer)
            } else {
                PreviewCard(turn: turn, result: result)
            }
        }
        .environment(\.revealFresh, fresh)
        .transition(.opacity)
        .animation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce), value: turn.answer != nil)
        .animation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce), value: turn.refunded)
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduce ? 0 : 6)
        .onAppear { withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { shown = true } }
    }
}

/// What the requester sees before paying: what was found, in plain words, how sure the engine is, whose memo answers
/// each country, and one question: do you want the full answer. Nothing of the answer itself.
struct PreviewCard: View {
    let turn: Turn
    let result: AskResult
    @Environment(AppModel.self) private var model
    @State private var matter = ""
    @FocusState private var matterFocused: Bool
    /// The country reports taken (all of them at first); nil until the card appears.
    @State private var taken: Set<String>?

    private var memos: [MemoRef] { turn.memos }
    private var found: Found? { result.preview?.found }
    private var ready: Bool { !matter.trimmingCharacters(in: .whitespaces).isEmpty && !nothing }
    /// Several reports offered and none ticked (one report: nothing to tick, it is the answer)
    private var nothing: Bool { !reports.isEmpty && chosen.isEmpty }
    private var busy: Bool { model.busyTurn == turn.id }
    /// The engine is unsure: asking back comes before paying.
    private var unsure: Bool { found?.confidence?.isLow == true }
    private var reports: [FoundPart] { Billing.reports(result) }
    private var chosen: Set<String> { taken ?? Set(reports.map(\.country)) }
    private var partial: Bool { !reports.isEmpty && chosen.count < reports.count }
    private var price: String { Format.euros(Billing.price(result, taking: chosen)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Avant paiement").overline().foregroundStyle(RelaisColor.caption)
                        Text("Ce que j'ai trouvé")
                            .font(RelaisType.head(26, .semibold))
                            .tracking(-0.4)
                            .foregroundStyle(RelaisColor.ink)
                    }
                    .reveal(0)
                    if let found, found.answers != nil || found.confidence != nil {
                        VerdictRow(found: found).reveal(1)
                    }
                    VStack(alignment: .leading, spacing: 18) { countries }
                    if let preview = result.preview, preview.coverage != nil || preview.checks != nil || preview.checked == true {
                        PreviewReport(preview: preview)
                            .padding(.top, 2)
                            .reveal(5)
                    }
                }
                .padding(24)

                Hairline(color: RelaisColor.hairlineSoft)

                decision
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .reveal(6)
            }
            .card()

            if !turn.openParts.isEmpty {
                OpenParts(turn: turn)
            }
            if turn.expert != nil {
                ExpertFollowUp(turn: turn)
            } else {
                EscalateButton(turn: turn, result: result)
            }
            if !turn.related.isEmpty {
                RelatedMemos(turn: turn, result: result, compact: true)
            }
        }
        .onAppear { if matter.isEmpty { matter = model.lastMatter } }
    }

    // MARK: Countries

    @ViewBuilder private var countries: some View {
        if let parts = found?.parts?.filter({ !$0.country.isEmpty }), !parts.isEmpty {
            ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                if i > 0 { Hairline(color: RelaisColor.hairlineSoft) }
                CountryFinding(part: part, memo: memo(for: part))
                    .reveal(2 + i)
                    .opacity(reports.isEmpty || chosen.contains(part.country) ? 1 : 0.45)
                    .animation(.easeOut(duration: 0.2), value: chosen)
            }
        } else if !legacyParts.isEmpty {
            ForEach(legacyParts, id: \.country) { part in
                VStack(alignment: .leading, spacing: 8) {
                    Text(Format.country(part.country))
                        .font(RelaisType.head(20, .semibold)).foregroundStyle(RelaisColor.ink)
                    ForEach(memos.filter { (part.memos ?? []).contains($0.id) }) { MemoSummary(memo: $0) }
                }
            }
        } else {
            ForEach(memos) { MemoSummary(memo: $0) }
        }
    }

    private var legacyParts: [FoundPart] { (result.parts ?? []).filter { !($0.memos ?? []).isEmpty } }

    /// The memo named by the engine, else the one the server lists for that country.
    private func memo(for part: FoundSummary) -> MemoRef? {
        if let id = part.memoId, let m = memos.first(where: { $0.id == id }) { return m }
        if let ids = result.parts?.first(where: { $0.country == part.country })?.memos,
           let m = memos.first(where: { ids.contains($0.id) }) { return m }
        return memos.first { ($0.jurisdictions ?? []).contains(part.country) }
    }

    // MARK: The decision

    @ViewBuilder private var decision: some View {
        if turn.confirmed == nil {
            VStack(alignment: .leading, spacing: 14) {
                if unsure {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "questionmark.bubble").foregroundStyle(RelaisColor.caution)
                        Text("Pour être sûr : " + (found?.clarifyText ?? "la correspondance avec votre cas est incertaine. "
                                                   + "Précisez votre situation avant de payer."))
                            .font(RelaisType.sans(15))
                            .lineSpacing(4)
                            .foregroundStyle(RelaisColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RelaisColor.cautionTint, in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
                } else if let clarify = found?.clarifyText {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "text.badge.plus").foregroundStyle(RelaisColor.caption)
                        Text("Pour être plus précis : " + clarify)
                            .font(RelaisType.small)
                            .foregroundStyle(RelaisColor.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text(reports.isEmpty ? "Voulez-vous la réponse complète ?" : "Quels rapports voulez-vous ?")
                    .font(RelaisType.sans(17, .medium))
                    .foregroundStyle(RelaisColor.ink)
                if !reports.isEmpty {
                    ReportPicker(result: result, reports: reports, chosen: chosen) { country in
                        var next = chosen
                        if next.contains(country) { next.remove(country) } else { next.insert(country) }
                        withAnimation(.snappy(duration: 0.2)) { taken = next }
                    }
                }
                HStack(spacing: 10) {
                    if unsure {
                        Button("Préciser ma question", action: refine).buttonStyle(InkButtonStyle())
                    } else {
                        Button("Préciser ma question", action: refine).buttonStyle(QuietButtonStyle()).padding(.leading, -10)
                    }
                    Spacer(minLength: 8)
                    Button("Non") { model.confirm(turn, false) }.buttonStyle(QuietButtonStyle(outlined: true))
                    if unsure {
                        Button("Oui, je paye — \(price)") { model.confirm(turn, true) }
                            .buttonStyle(QuietButtonStyle(outlined: true))
                            .disabled(nothing)
                    } else {
                        Button("Oui, je paye — \(price)") { model.confirm(turn, true) }
                            .buttonStyle(InkButtonStyle())
                            .disabled(nothing)
                            .contentTransition(.numericText())
                    }
                }
            }
        } else if turn.confirmed == false {
            HStack(spacing: 12) {
                Text("Rien n'est facturé. Un expert peut regarder votre cas gratuitement, ou précisez la question.")
                    .font(RelaisType.body).foregroundStyle(RelaisColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Préciser ma question", action: refine).buttonStyle(QuietButtonStyle(outlined: true))
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text("Dossier").font(RelaisType.label).foregroundStyle(RelaisColor.inkSecondary)
                    FieldBox(focused: matterFocused) {
                        TextField("", text: $matter,
                                  prompt: Text("Code client-dossier").foregroundStyle(RelaisColor.caption))
                            .font(RelaisType.mono)
                            .foregroundStyle(RelaisColor.ink)
                            .focused($matterFocused)
                            .onSubmit(validate)
                    }
                    .frame(width: 190)
                    .accessibilityLabel("Dossier client")
                    Spacer(minLength: 8)
                    Button("Afficher la réponse — \(price)", action: validate)
                        .buttonStyle(InkButtonStyle())
                        .disabled(!ready || busy)
                }
                Text(caption)
                    .font(RelaisType.caption)
                    .foregroundStyle(RelaisColor.inkTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .onAppear { if !ready { matterFocused = true } }
        }
    }

    private var caption: String {
        let taken = reports.filter { chosen.contains($0.country) }.flatMap { $0.firms ?? [] }
        var seen = Set<String>()
        let firms = partial ? taken.filter { seen.insert($0).inserted }.map(Format.firm) : Billing.firms(turn)
        let who = firms.count > 1 ? "\(Format.list(firms)), firmes des auteurs" : "\(firms.first ?? "KPMG"), firme de l'auteur"
        return "\(price) refacturés à \(who), sur ce dossier. Annulable \(Billing.refundDays) jours."
    }

    private func refine() {
        let hint = found?.clarifyText.map { (unsure ? "Pour être sûr : " : "Pour être plus précis : ") + $0 }
            ?? "Précisez votre situation (pays, clients, montants) puis renvoyez. Rien n'est facturé avant paiement."
        model.refine(turn, hint: hint)
    }

    private func validate() {
        guard ready, !busy else { return }
        let countries = partial ? reports.map(\.country).filter { chosen.contains($0) } : nil
        Task { await model.validate(turn, matter: matter, countries: countries) }
    }
}

/// One toggle per country report, with its price: take both, or only the one you need.
struct ReportPicker: View {
    let result: AskResult
    let reports: [FoundPart]
    let chosen: Set<String>
    let toggle: (String) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(reports, id: \.country) { part in
                let on = chosen.contains(part.country)
                Button { toggle(part.country) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 17))
                            .foregroundStyle(on ? RelaisColor.accent : RelaisColor.caption)
                            .contentTransition(.symbolEffect(.replace))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rapport " + Format.country(part.country))
                                .font(RelaisType.sans(14, .semibold))
                                .foregroundStyle(RelaisColor.ink)
                            Text(Format.euros(Billing.price(result, taking: [part.country]))
                                 + " · " + Format.list((part.firms ?? []).map(Format.firm)))
                                .font(RelaisType.caption)
                                .foregroundStyle(RelaisColor.inkTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(on ? RelaisColor.accentTint : Color.clear,
                                in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: RelaisRadius.row, style: .continuous)
                        .strokeBorder(on ? RelaisColor.accent.opacity(0.5) : RelaisColor.hairlineStrong, lineWidth: 1))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rapport \(Format.country(part.country))")
                .accessibilityValue(on ? "pris" : "non pris")
                .accessibilityAddTraits(.isToggle)
            }
        }
    }
}

/// "Répond à toute votre question" and how sure the engine is, with its reasons.
struct VerdictRow: View {
    let found: Found

    /// The aspect labels the coverage chips use ("Délai", "Seuil"…).
    private var notCovered: [String] {
        (found.notCovered ?? []).map { CoveredAspect(aspect: $0, covered: false).label.lowercased() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                if let answers = found.answers {
                    let all = answers == "all"
                    Label(all ? "Répond à toute votre question" : "Répond en partie",
                          systemImage: all ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                        .font(RelaisType.sans(14, .semibold))
                        .foregroundStyle(all ? RelaisColor.accentText : RelaisColor.caution)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(all ? RelaisColor.accentTint : RelaisColor.cautionTint, in: .capsule)
                }
                Spacer(minLength: 8)
                if let c = found.confidence, c.level != nil || c.score != nil {
                    ConfidenceMeter(confidence: c)
                }
            }
            if !notCovered.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(RelaisColor.caution)
                    Text("Non couvert : " + notCovered.joined(separator: ", "))
                        .font(RelaisType.sans(14)).foregroundStyle(RelaisColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let factors = found.confidence?.factors, !factors.isEmpty {
                ScoreBreakdown(factors: factors, score: found.confidence?.score)
            } else if let reasons = found.confidence?.reasons, !reasons.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(reasons, id: \.self) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("·").font(RelaisType.small).foregroundStyle(RelaisColor.caption)
                            Text(r).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// How the confidence score is computed, factor by factor: 100 × each weight. Folded by default.
struct ScoreBreakdown: View {
    let factors: [ScoreFactor]
    let score: Double?
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text("Comment ce score est calculé").font(RelaisType.small)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .foregroundStyle(RelaisColor.inkTertiary)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(factors, id: \.label) { f in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: f.weight >= 1 ? "checkmark" : "minus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(f.weight >= 1 ? RelaisColor.inkTertiary : RelaisColor.caution)
                                .frame(width: 12)
                            Text(f.label).font(RelaisType.small).foregroundStyle(RelaisColor.inkSecondary)
                            Text(f.value).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                            Spacer(minLength: 8)
                            Text("× " + f.weight.formatted(.number.precision(.fractionLength(2)).locale(Format.fr)))
                                .font(RelaisType.mono)
                                .foregroundStyle(f.weight >= 1 ? RelaisColor.caption : RelaisColor.ink)
                        }
                    }
                    if let score {
                        Hairline(color: RelaisColor.hairlineSoft)
                        HStack {
                            Text("100 × facteurs").font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                            Spacer()
                            Text("\(Int(score.rounded())) %").font(RelaisType.num(12, .medium))
                                .foregroundStyle(RelaisColor.ink)
                        }
                    }
                }
                .padding(12)
                .background(RelaisColor.hairlineSoft.opacity(0.35), in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

/// "Confiance élevée 88 %" over a ten-segment bar, tinted by level.
struct ConfidenceMeter: View {
    let confidence: Confidence

    private var level: String {
        if let l = confidence.level { return l }
        let s = confidence.score ?? 0
        return s >= 75 ? "high" : s >= 50 ? "medium" : "low"
    }
    private var label: String {
        switch level { case "high": "Confiance élevée"; case "medium": "Confiance moyenne"; default: "Confiance faible" }
    }
    private var tone: Color {
        switch level { case "high": RelaisColor.accent; case "medium": RelaisColor.caution; default: RelaisColor.danger }
    }
    private var filled: Int {
        if let s = confidence.score { return Int((min(max(s, 0), 100) / 10).rounded()) }
        return level == "high" ? 9 : level == "medium" ? 6 : 3
    }

    @Environment(\.revealFresh) private var fresh
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The gauge fills from zero and the number counts up when the result has just arrived.
    @State private var lit: Int?
    @State private var shownScore: Int?

    var body: some View {
        let on = lit ?? filled
        VStack(alignment: .trailing, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(label).font(RelaisType.sans(13, .medium)).foregroundStyle(RelaisColor.inkTertiary)
                if let s = confidence.score {
                    Text("\(shownScore ?? Int(s.rounded())) %")
                        .font(RelaisType.num(26, .medium)).tracking(-0.5)
                        .foregroundStyle(RelaisColor.ink)
                        .contentTransition(.numericText(value: Double(shownScore ?? Int(s.rounded()))))
                }
            }
            HStack(spacing: 1) {
                ForEach(0..<10, id: \.self) { i in
                    SlantedSegment().fill(i < on ? tone : RelaisColor.hairlineStrong).frame(width: 17, height: 5)
                }
            }
        }
        .onAppear {
            guard fresh, !reduce else { return }
            lit = 0
            shownScore = 0
            let target = Int((confidence.score ?? 0).rounded())
            for i in 1...max(filled, 1) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75).delay(0.35 + Double(i) * 0.07)) {
                    lit = min(i, filled)
                }
            }
            withAnimation(.easeOut(duration: 0.9).delay(0.35)) { shownScore = target }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + (confidence.score.map { ", \(Int($0.rounded())) sur 100" } ?? ""))
    }
}

/// One country of the question: the country, whose memo, what it deals with, what it leaves out.
struct CountryFinding: View {
    let part: FoundSummary
    let memo: MemoRef?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Format.country(part.country))
                    .font(RelaisType.head(20, .semibold))
                    .foregroundStyle(RelaisColor.ink)
                if let tag = matchTag {
                    Text(tag.0)
                        .font(RelaisType.sans(11, .semibold))
                        .foregroundStyle(tag.1)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(tag.1.opacity(0.12), in: .capsule)
                }
                Spacer(minLength: 0)
            }
            if let memo { MemoByline(memo: memo) }
            if let line = text {
                Text(line)
                    .font(RelaisType.sans(16))
                    .lineSpacing(5)
                    .foregroundStyle(RelaisColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            if let missing = part.missing?.trimmingCharacters(in: .whitespacesAndNewlines), !missing.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(RelaisColor.caution)
                    Text("Manque : " + missing)
                        .font(RelaisType.small).foregroundStyle(RelaisColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var text: String? {
        if let s = part.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { return s }
        return memo?.why ?? memo?.question
    }

    private var matchTag: (String, Color)? {
        switch part.match {
        case "exact": ("Même situation que la vôtre", RelaisColor.accentText)
        case "close": ("Situation proche", RelaisColor.inkSecondary)
        case "different": ("Autre situation", RelaisColor.caution)
        default: nil
        }
    }
}

/// What is known before paying: the checks code made, and the aspects of the question the answer covers. Secondary.
struct PreviewReport: View {
    let preview: AnswerPreview

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let cov = preview.coverage {
                HStack(alignment: .center, spacing: 8) {
                    Text("Couvre \(cov.percent) %")
                        .font(RelaisType.sans(12, .semibold)).foregroundStyle(RelaisColor.inkSecondary)
                    FlowLayout(spacing: 5) {
                        ForEach(cov.points, id: \.aspect) { p in
                            Text((p.covered ? "✓ " : "– ") + p.label)
                                .font(RelaisType.caption)
                                .foregroundStyle(p.covered ? RelaisColor.inkSecondary : RelaisColor.caption)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(p.covered ? RelaisColor.accentTint : Color.clear))
                                .overlay(Capsule().stroke(RelaisColor.hairlineSoft))
                        }
                    }
                }
            }
            if !lines.isEmpty {
                Text(lines.joined(separator: "  ·  "))
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var lines: [String] {
        guard let c = preview.checks else {
            return preview.checked == true ? ["Chaque phrase cite un extrait exact, vérifié avant de vous la proposer"] : []
        }
        var out: [String] = []
        if c.wordForWord == true { out.append("Citations exactes du mémo") }
        if c.figuresInMemos == true { out.append("Chiffres présents dans le mémo") }
        if let until = c.inForceUntil { out.append("En vigueur jusqu'au \(Format.day(until))") }
        if let country = c.country, let iso = country.asked, country.covered == true {
            out.append("Couvre \(Format.country(iso))")
        }
        if c.published == true { out.append("Relu et publié par la firme de l'auteur") }
        return out
    }
}

/// The countries of the question that no usable memo answers: the answer covers the others; for these, an expert.
struct OpenParts: View {
    let turn: Turn

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                Text("Aucun mémo utilisable ne répond pour \(turn.openParts.count > 1 ? "ces pays" : "ce pays") : "
                     + "la réponse n'en dit rien et ne le facture pas. Son expert peut vous répondre, le contacter est gratuit.")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(turn.openParts) { part in OpenPartRow(turn: turn, part: part) }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(RelaisColor.canvas, line: RelaisColor.hairline)
    }

    private var title: String {
        let names = turn.openParts.map { Format.country($0.country) }
        return names.count == 1 ? "\(names[0]) : à voir avec un expert" : "À voir avec un expert : " + names.joined(separator: ", ")
    }
}

struct OpenPartRow: View {
    let turn: Turn
    let part: OpenPart
    @Environment(AppModel.self) private var model
    @State private var confirm = false

    private var expert: OpenPart.Expert? { part.experts?.first }
    private var sent: Bool { expert.map { turn.expert?.expertAuthorId == $0.authorId } ?? false }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Format.country(part.country)).font(RelaisType.sans(14, .medium)).foregroundStyle(RelaisColor.ink)
                Text(byline).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let e = expert {
                if sent {
                    Label("Question envoyée", systemImage: "checkmark")
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.success)
                } else {
                    Button("Contacter — gratuit") { confirm = true }
                        .buttonStyle(QuietButtonStyle(outlined: true))
                        .disabled(turn.expert != nil || model.busyTurn == turn.id)
                        .confirmationDialog("Envoyer votre question à \(e.authorName) ?", isPresented: $confirm) {
                            Button("Envoyer la question") { Task { await model.escalate(turn, expert: e.authorId) } }
                        } message: {
                            Text("\(e.authorName) la reçoit dans Relais. Le contacter est gratuit, et rien n'est "
                                 + "refacturé sans votre accord.")
                        }
                }
            }
        }
    }

    private var byline: String {
        guard let e = expert else { return "Pas encore d'expert identifié sur ce point" }
        let who = [e.authorName, e.authorService].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return [who, e.firmIso.map(Format.firm)].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Memos of other firms on the same situation, for a client of another country: not part of the answer, not paid,
/// their authors can be contacted for free.
struct RelatedMemos: View {
    let turn: Turn
    let result: AskResult
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var expanded = false

    var body: some View {
        if compact && !expanded {
            Button {
                withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { expanded = true }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("À voir aussi").font(RelaisType.label).foregroundStyle(RelaisColor.ink)
                    Text(oneLine).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(RelaisColor.inkTertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("À voir aussi").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                    Text("La même situation, traitée par d'autres firmes pour un client d'un autre pays. "
                         + "Ces mémos ne font pas partie de la réponse et ne sont pas facturés.")
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(turn.related) { RelatedRow(turn: turn, memo: $0) }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(RelaisColor.canvas, line: RelaisColor.hairline)
        }
    }

    private var oneLine: String {
        let related = turn.related
        if related.count == 1, let m = related.first {
            return "\(Format.firm(m.firmIso)) a traité ce sujet pour un client présent \(m.country.map(Format.inCountry) ?? "à l'étranger") · hors réponse"
        }
        return "\(related.count) mémos d'autres firmes sur la même situation · hors réponse"
    }
}

struct RelatedRow: View {
    let turn: Turn
    let memo: RelatedMemo
    @Environment(AppModel.self) private var model
    @State private var confirm = false

    private var sent: Bool { turn.expert?.expertAuthorId == memo.authorId }
    private var firm: String { Format.firm(memo.firmIso) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(firm) a traité ce sujet pour un client présent \(memo.country.map(Format.inCountry) ?? "dans un autre pays")")
                    .font(RelaisType.sans(14, .medium)).foregroundStyle(RelaisColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(byline).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
            }
            Spacer(minLength: 8)
            if sent {
                Label("Question envoyée", systemImage: "checkmark")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.success)
            } else {
                Button("Contacter — gratuit") { confirm = true }
                    .buttonStyle(QuietButtonStyle(outlined: true))
                    .disabled(turn.expert != nil || model.busyTurn == turn.id)
            }
        }
        .confirmationDialog("Envoyer votre question à \(memo.authorName) ?", isPresented: $confirm) {
            Button("Envoyer la question") { Task { await model.escalate(turn, expert: memo.authorId) } }
        } message: {
            Text("\(memo.authorName) (\(firm)) la reçoit dans Relais. Son mémo ne fait pas partie de la réponse : "
                 + "le contacter est gratuit, et rien n'est refacturé sans votre accord.")
        }
    }

    private var byline: String {
        let who = [memo.authorName, memo.authorService].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return [who, memo.date.map { Format.month($0).capitalizedFirst }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Author, service and firm, month and year.
struct MemoByline: View {
    let memo: MemoRef

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(memo.authorName).font(RelaisType.sans(14, .medium)).foregroundStyle(RelaisColor.ink)
            Text([memo.authorService, Format.firm(memo.firmIso)].compactMap { $0 }.joined(separator: ", "))
                .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(Format.month(memo.date).capitalizedFirst)
                .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
        }
    }
}

/// Author, firm, month and year, then the one-line reason this memo matches.
struct MemoSummary: View {
    let memo: MemoRef

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            MemoByline(memo: memo)
            if let line = memo.why ?? memo.question {
                Text(line)
                    .font(RelaisType.body)
                    .lineSpacing(4)
                    .foregroundStyle(RelaisColor.inkSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Parler à l'auteur — 2 500 €": the level 2 price minus what this question already re-invoiced.
struct EscalateButton: View {
    let turn: Turn
    let result: AskResult
    var outlined = false
    @Environment(AppModel.self) private var model
    @State private var confirm = false

    private var author: MemoRef? { turn.memos.first }
    private var price: Double { model.escalationPrice(turn) }

    var body: some View {
        Button("Parler à l'auteur — gratuit") { confirm = true }
            .buttonStyle(QuietButtonStyle(outlined: outlined))
            .padding(.leading, outlined ? 0 : -10)
            .disabled(model.busyTurn == turn.id || turn.expert != nil)
            .confirmationDialog("Envoyer votre question à \(author?.authorName ?? "l'auteur") ?",
                                isPresented: $confirm) {
                Button("Envoyer la question") { Task { await model.escalate(turn, expert: author?.authorId) } }
            } message: {
                Text(message)
            }
    }

    private var message: String {
        let who = author?.authorName ?? "L'auteur"
        let firm = author.map { Format.firm($0.firmIso) } ?? "sa firme"
        let paid = turn.paidEur
        let deduction = paid > 0 ? " Les \(Format.euros(paid)) déjà refacturés seront déduits." : ""
        return "\(who) la reçoit dans Relais et vous propose un devis. Rien n'est refacturé à \(firm) avant votre accord.\(deduction)"
    }
}

struct LevelOneAnswer: View {
    let turn: Turn
    let result: AskResult
    let answer: [AnswerSentence]
    let showDisclaimer: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var open: Int?
    @State private var memoList = false
    @State private var refunding = false
    @State private var report: ReportDocument?

    private var index: CitationIndex { CitationIndex(answer) }

    var body: some View {
        VStack(alignment: .leading, spacing: RelaisSpace.inTurn) {
            if let brief = turn.brief, !brief.parts.isEmpty {
                BriefView(brief: brief, memos: turn.memos, index: index, open: $open)
            } else {
            Text(prose)
                .font(RelaisType.body)
                .lineSpacing(RelaisType.bodyLeading)
                .foregroundStyle(RelaisColor.ink)
                .textSelection(.enabled)
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == "relais", let n = Int(url.lastPathComponent) else { return .discarded }
                    withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { open = open == n ? nil : n }
                    return .handled
                })
                .fixedSize(horizontal: false, vertical: true)
            }

            if let n = open, let entry = index.entries.first(where: { $0.n == n }) {
                QuotePanel(entry: entry, memo: memo(entry.citation.memoId), askId: result.askId,
                           count: index.entries.count, open: $open)
                    .transition(.opacity.combined(with: .offset(y: reduce ? 0 : -4)))
            }

            Button { memoList = true } label: { Text(memosLine) }
                .buttonStyle(LinkButtonStyle(font: RelaisType.small))
                .popover(isPresented: $memoList, arrowEdge: .bottom) { MemoListPopover(result: result, memos: turn.memos) }

            if turn.expert != nil {
                ExpertFollowUp(turn: turn)
            } else {
                HStack(spacing: 8) {
                    EscalateButton(turn: turn, result: result, outlined: true)
                    if let first = turn.memos.first {
                        Button(turn.memos.count > 1 ? "Ouvrir les mémos" : "Ouvrir le mémo") {
                            if turn.memos.count > 1 { memoList = true } else {
                                model.memoTarget = MemoTarget(memoId: first.id, askId: result.askId)
                            }
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                }
            }

            if !turn.openParts.isEmpty {
                OpenParts(turn: turn)
            }
            if !turn.related.isEmpty {
                RelatedMemos(turn: turn, result: result)
            }

            VStack(alignment: .leading, spacing: 10) {
                if let r = turn.receipt, !turn.payments.isEmpty {
                    ReceiptCard(turn: turn, receipt: r)
                }
                HStack(alignment: .center, spacing: 16) {
                    if !turn.payments.isEmpty {
                        if turn.receipt == nil {
                            Text(Billing.receipt(turn))
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                        }
                        if Billing.canRefund(turn) && !refunding {
                            Button("Contester (\(Billing.refundDays) jours)") {
                                withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { refunding = true }
                            }
                            .buttonStyle(LinkButtonStyle(font: RelaisType.caption, tone: RelaisColor.inkSecondary))
                        }
                    }
                    Spacer(minLength: 8)
                    Button(action: openReport) {
                        Label("Rapport PDF", systemImage: "doc.richtext")
                    }
                    .buttonStyle(QuietButtonStyle(outlined: true, compact: true))
                    .help("Le rapport signé de cette réponse, à enregistrer ou joindre au dossier")
                }
                if let r = turn.receipt, turn.payments.isEmpty {
                    SignatureLine(receipt: r)
                }
                if let c = turn.contest {
                    Text(c).font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
                    ContestFollowUp(turn: turn)
                }
                if refunding {
                    RefundForm(turn: turn) {
                        withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { refunding = false }
                    }
                    .transition(.opacity.combined(with: .offset(y: reduce ? 0 : -4)))
                }
            }

            if showDisclaimer {
                Text(answer.allSatisfy { !$0.citations.isEmpty }
                     ? "Chaque phrase reprend un extrait exact d'un mémo. Relisez avant de signer."
                     : "Les phrases numérotées citent le mémo mot pour mot ; les autres le résument. Relisez avant de signer.")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.caption)
            }
        }
        .onAppear {
            if let n = model.launchCitation { open = n; model.launchCitation = nil }
            if let target = model.launchReport {
                model.launchReport = nil
                openReport()
                if target != "open", let data = report?.data { try? data.write(to: URL(filePath: target)) }
            }
        }
        .sheet(item: $report) { ReportSheet(doc: $0) }
    }

    private func openReport() {
        let input = ReportPDF.input(turn, requester: model.authorName, firmIso: model.firmIso)
        report = ReportDocument(data: ReportPDF.make(input), filename: ReportPDF.filename(input))
    }

    /// Sentences as one paragraph; each is followed by its markers, links handled above.
    private var prose: AttributedString {
        var out = AttributedString()
        for (i, s) in answer.enumerated() {
            let paragraphEnd = s.text.hasSuffix("\n")  // the answer's own paragraph and list breaks
            var sentence = AttributedString(paragraphEnd ? String(s.text.dropLast()) : s.text)
            let numbers = s.citations.compactMap(index.number)
            if let open, numbers.contains(open) {
                sentence.backgroundColor = RelaisColor.accentTint
            }
            out += sentence
            for n in Array(Set(numbers)).sorted() {
                var marker = AttributedString("\u{2009}\(n)")
                marker.font = RelaisType.marker
                marker.baselineOffset = 5
                marker.foregroundColor = RelaisColor.accentText
                marker.link = URL(string: "relais://cite/\(n)")
                out += marker
            }
            if i < answer.count - 1 { out += AttributedString(paragraphEnd ? "\n" : " ") }
        }
        return out
    }

    /// Who the answer comes from: a named colleague is the trust signal.
    private var memosLine: String {
        let memos = turn.memos
        let names = memos.map { "\($0.authorName), \(Format.firm($0.firmIso))" }
        guard let first = memos.first else { return "" }
        if names.count == 1 { return "D'après le mémo de \(names[0]), \(Format.month(first.date))" }
        return "D'après \(names.count) mémos de " + Format.list(memos.map(\.authorName))
    }

    private func memo(_ id: String) -> MemoRef? { turn.memos.first { $0.id == id } }
}

/// A contest: a fixed ground and one sentence. Code decides what it can check; otherwise the author's firm.
struct RefundForm: View {
    let turn: Turn
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @State private var reason = ""
    @State private var ground: ContestGround = .offTopic
    @FocusState private var focused: Bool

    private var ready: Bool { reason.trimmingCharacters(in: .whitespaces).count >= 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pour quel motif contestez-vous ?")
                    .font(RelaisType.sans(14, .medium)).foregroundStyle(RelaisColor.ink)
                Picker("Motif", selection: $ground) {
                    ForEach(ContestGround.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                Text("Relais vérifie lui-même ce qui peut l'être. Si la contestation est acceptée, la refacturation est annulée.")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
            }
            HStack(spacing: 8) {
                FieldBox(focused: focused) {
                    TextField("", text: $reason,
                              prompt: Text("Le mémo traite des dividendes, ma question porte sur les intérêts")
                                .foregroundStyle(RelaisColor.caption))
                        .font(RelaisType.small)
                        .foregroundStyle(RelaisColor.ink)
                        .focused($focused)
                        .onSubmit(submit)
                }
                Button("Envoyer la contestation", action: submit)
                    .buttonStyle(InkButtonStyle())
                    .disabled(!ready || model.busyTurn == turn.id)
                Button("Garder", action: close)
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .card()
        .onAppear { focused = true }
    }

    private func submit() {
        guard ready else { return }
        Task { if await model.refund(turn, reason: reason, ground: ground) { close() } }
    }
}

/// The signed receipt (brand component): which memos were paid for, how much, to whom, on which matter, and the
/// engine's ed25519 signature as checked on this Mac. "Payé" in success green; a failed check says so in red.
struct ReceiptCard: View {
    let turn: Turn
    let receipt: Receipt

    private var ok: Bool { receipt.verified == true }
    private var paid: Double { turn.payments.reduce(0) { $0 + $1.amountEur } }
    private var matter: String? { turn.matter ?? turn.payments.compactMap(\.matter).first }
    private var memos: String {
        let ids = (receipt.memos ?? []).map(\.id)
        return (ids.isEmpty ? turn.memos.map(\.id) : ids).map { $0.uppercased() }.joined(separator: ", ")
    }
    private var signature: String {
        guard let s = receipt.signature ?? receipt.sha256, s.count > 10 else { return "—" }
        return "\(s.prefix(4))…\(s.suffix(4))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Reçu signé").font(RelaisType.head(16, .semibold)).foregroundStyle(RelaisColor.ink)
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(turn.refunded ? RelaisColor.caution : RelaisColor.success).frame(width: 6, height: 6)
                    Text(turn.refunded ? "Remboursé" : "Payé").font(RelaisType.sans(12, .medium))
                }
                .foregroundStyle(turn.refunded ? RelaisColor.caution : RelaisColor.success)
            }
            VStack(alignment: .leading, spacing: 5) {
                row("Mémo", memos + " · " + Format.list(Billing.firms(turn)))
                row("Montant", Format.euros(paid) + " · refacturé en interne" + (matter.map { " · dossier \($0)" } ?? ""))
                HStack(spacing: 0) {
                    label("Signature")
                    Text("ed25519 · ").foregroundStyle(RelaisColor.inkSecondary)
                    Text(signature).foregroundStyle(ok ? RelaisColor.accentText : RelaisColor.danger)
                    Text(ok ? " · vérifiée sur ce Mac" : " · NON vérifiée").foregroundStyle(ok ? RelaisColor.inkTertiary : RelaisColor.danger)
                }
            }
            .font(RelaisType.num(11.5))
            .textSelection(.enabled)
            if !ok {
                Text("Ne vous fiez pas à cette réponse sans contrôle.").font(RelaisType.caption).foregroundStyle(RelaisColor.danger)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            label(name)
            Text(value).foregroundStyle(RelaisColor.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func label(_ name: String) -> some View {
        Text(name).foregroundStyle(RelaisColor.caption).frame(width: 92, alignment: .leading)
    }
}

/// "Réponse signée par le moteur Relais · signature vérifiée ✓ · empreinte 3f2a9c…", or a warning.
struct SignatureLine: View {
    let receipt: Receipt

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: receipt.verified == true ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(receipt.verified == true ? RelaisColor.success : RelaisColor.danger)
            Text(text)
                .font(RelaisType.caption)
                .foregroundStyle(receipt.verified == true ? RelaisColor.inkTertiary : RelaisColor.danger)
                .textSelection(.enabled)
        }
        .font(RelaisType.caption)
    }

    private var text: String {
        let print = receipt.sha256.map { " · empreinte \($0.prefix(12))…" } ?? ""
        return receipt.verified == true
            ? "Réponse signée par le moteur Relais, signature vérifiée sur ce Mac\(print)"
            : "Signature du moteur non vérifiée : ne vous fiez pas à cette réponse sans contrôle\(print)"
    }
}

/// After a refund: what was reversed, why, and that the answer is gone. Talking to the author is still possible.
struct RefundedView: View {
    let turn: Turn
    let result: AskResult

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(headline)
                .font(RelaisType.body)
                .lineSpacing(RelaisType.bodyLeading)
                .foregroundStyle(RelaisColor.ink)
            Text("La réponse est retirée de cette conversation. Votre motif est inscrit au journal d'audit.")
                .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
            if let reason = turn.refundReason {
                Text(reason)
                    .font(RelaisType.small)
                    .foregroundStyle(RelaisColor.inkSecondary)
                    .padding(.leading, 14)
                    .overlay(alignment: .leading) { Rectangle().fill(RelaisColor.caption).frame(width: 2) }
            }
            if turn.expert != nil {
                ExpertFollowUp(turn: turn)
            } else {
                EscalateButton(turn: turn, result: result, outlined: true).padding(.top, 4)
            }
        }
    }

    private var headline: String {
        let amount = -(turn.refunds ?? []).reduce(0) { $0 + $1.amountEur }
        let matter = turn.matter ?? turn.payments.compactMap(\.matter).first
        return "Refacturation de \(Format.euros(amount)) annulée" + (matter.map { " sur le dossier \($0)." } ?? ".")
    }
}

struct QuotePanel: View {
    let entry: CitationIndex.Entry
    let memo: MemoRef?
    let askId: String
    let count: Int
    @Binding var open: Int?
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(count > 1 ? "Extrait original, source \(entry.n) sur \(count)" : "Extrait original")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                Spacer()
                Text("\(entry.citation.memoId) \(entry.citation.passageId)")
                    .font(RelaisType.mono).foregroundStyle(RelaisColor.caption)
            }
            Text(entry.citation.quote)
                .font(RelaisType.body)
                .lineSpacing(RelaisType.bodyLeading)
                .foregroundStyle(RelaisColor.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 14)
                .overlay(alignment: .leading) { Rectangle().fill(RelaisColor.accent).frame(width: 2) }
            Text(attribution).font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
            HStack(spacing: 2) {
                Button("Ouvrir le mémo") {
                    model.memoTarget = MemoTarget(memoId: entry.citation.memoId, askId: askId)
                }
                Button("Copier la citation") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("« \(entry.citation.quote) » (\(attribution))", forType: .string)
                    model.show("Citation copiée")
                }
            }
            .buttonStyle(QuietButtonStyle(compact: true))
            .padding(.leading, -8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.escape) { open = nil; return .handled }
        .onKeyPress(.leftArrow) { open = max(1, entry.n - 1); return .handled }
        .onKeyPress(.rightArrow) { open = min(count, entry.n + 1); return .handled }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Source \(entry.n)")
    }

    private var attribution: String {
        let passage = entry.citation.passageId.replacingOccurrences(of: "p", with: "passage ")
        guard let memo else { return "\(entry.citation.memoId), \(passage)" }
        return "\(memo.authorName), \(Format.firm(memo.firmIso)), \(Format.day(memo.date)), \(passage)"
    }
}

struct MemoListPopover: View {
    let result: AskResult
    let memos: [MemoRef]
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(memos) { m in
                Button {
                    model.memoTarget = MemoTarget(memoId: m.id, askId: result.askId)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.question ?? m.id).font(RelaisType.label).foregroundStyle(RelaisColor.ink)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        Text("\(m.authorName), \(Format.firm(m.firmIso)), \(Format.day(m.date))")
                            .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .contentShape(.rect)
                }
                .buttonStyle(RowStyle(selected: false))
            }
        }
        .padding(8)
        .frame(width: 360)
        .background(RelaisColor.raised)
    }
}

// MARK: Level 2: one sentence, then the experts

struct LevelTwoAnswer: View {
    let turn: Turn
    let result: AskResult
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    /// One card per author, at most three, best match first.
    private var experts: [MemoRef] {
        var seen = Set<String>()
        return result.memos.filter { seen.insert($0.authorId).inserted }.prefix(3).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(humanReason(result.escalationReasons.first ?? ""))
                .font(RelaisType.body)
                .lineSpacing(RelaisType.bodyLeading)
                .foregroundStyle(RelaisColor.ink)
                .padding(.bottom, 4)
            if experts.isEmpty {
                ExpertCard(turn: turn, result: result, memo: nil, primary: true)
            } else {
                ForEach(Array(experts.enumerated()), id: \.element.id) { i, m in
                    ExpertCard(turn: turn, result: result, memo: m, primary: i == 0)
                }
            }
        }
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduce ? 0 : 6)
        .onAppear { withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { shown = true } }
    }
}

struct ExpertCard: View {
    let turn: Turn
    let result: AskResult
    let memo: MemoRef?
    let primary: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var confirm = false

    private var name: String { memo?.authorName ?? "un expert" }
    private var sentHere: Bool { turn.expert != nil && turn.expert?.expertAuthorId == memo?.authorId }
    private var firm: String { memo.map { Format.firm($0.firmIso) } ?? "la firme du pays concerné" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if turn.expert != nil, sentHere || memo == nil {
                ExpertFollowUp(turn: turn)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(memo?.authorName ?? "Un expert de la firme concernée")
                        .font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                    Spacer()
                    if let memo {
                        Text(Format.month(memo.date).capitalizedFirst)
                            .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                    }
                }
                Text(memo.map { [$0.authorService, Format.firm($0.firmIso)].compactMap { $0 }.joined(separator: ", ") }
                     ?? "Relais transmet la question à la firme du pays concerné.")
                    .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                if let memo {
                    Text(memo.question ?? "A traité ce sujet dans un mémo. Son contenu reste dans sa firme.")
                        .font(RelaisType.body)
                        .lineSpacing(4)
                        .foregroundStyle(RelaisColor.inkSecondary)
                        .lineLimit(2)
                        .padding(.top, 6)
                }
                Group {
                    if primary {
                        Button(label) { confirm = true }.buttonStyle(InkButtonStyle())
                    } else {
                        Button(label) { confirm = true }.buttonStyle(QuietButtonStyle(outlined: true))
                    }
                }
                .disabled(turn.expert != nil || model.busyTurn == turn.id)
                .padding(.top, 10)
            }
            if let email = memo?.authorEmail, let url = mailto(email, subject: "Relais : \(turn.question)") {
                Link("Écrire à \(email)", destination: url)
                    .font(RelaisType.small)
                    .padding(.top, 2)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .animation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce), value: turn.expert)
        .confirmationDialog("Envoyer votre question à \(name) ?", isPresented: $confirm) {
            Button("Envoyer la question") { Task { await model.escalate(turn, expert: memo?.authorId) } }
        } message: {
            Text("\(memo?.authorName ?? "L'expert") la reçoit dans Relais et vous propose un devis. "
                 + "Rien n'est facturé tant que vous ne l'avez pas accepté. Le cas échéant, refacturé à \(firm).")
        }
    }

    private var label: String { "Contacter \(memo?.authorName ?? "un expert") — gratuit" }
}

extension String {
    /// "février 2026" -> "Février 2026"
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: The paid answer, laid out: the short answer first, then one section per country

struct BriefView: View {
    let brief: Brief
    let memos: [MemoRef]
    let index: CitationIndex
    @Binding var open: Int?
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if brief.parts.contains(where: { !($0.summary ?? "").isEmpty }) {
                inShort.reveal(0)
            }
            ForEach(Array(brief.parts.enumerated()), id: \.element.id) { i, part in
                section(part).reveal(2 + i)
            }
        }
    }

    /// The answer in a few lines, one per country.
    private var inShort: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("En bref").overline().foregroundStyle(RelaisColor.inkTertiary)
            ForEach(brief.parts) { part in
                if let summary = part.summary, !summary.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text(Format.country(part.country))
                            .font(RelaisType.sans(13, .semibold))
                            .foregroundStyle(RelaisColor.inkTertiary)
                            .frame(width: 92, alignment: .leading)
                        Text(summary)
                            .font(RelaisType.sans(17))
                            .lineSpacing(5)
                            .foregroundStyle(RelaisColor.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func section(_ part: BriefPart) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Format.country(part.country))
                    .overline()
                    .foregroundStyle(RelaisColor.caption)
                Text(title(part))
                    .font(RelaisType.head(22, .semibold))
                    .foregroundStyle(RelaisColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let figures = part.figures, !figures.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(figures, id: \.self) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.value)
                                .font(RelaisType.num(24, .medium))
                                .foregroundStyle(RelaisColor.ink)
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Text(f.label)
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 14)
                        .frame(minWidth: 140, alignment: .leading)
                        .card()
                    }
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array((part.points ?? []).enumerated()), id: \.offset) { _, point in
                    pointRow(point)
                }
            }
            if let line = source(part) {
                Text(line).font(RelaisType.caption).foregroundStyle(RelaisColor.caption)
            }
        }
    }

    /// A point of the memo: the translation to read, the original underneath, its source number.
    private func pointRow(_ point: BriefPoint) -> some View {
        let n = index.entries.first { $0.citation.memoId == point.memoId && $0.citation.passageId == point.passageId }?.n
        let translated = !(point.translation ?? "").isEmpty
        return HStack(alignment: .top, spacing: 12) {
            Rectangle().fill(open != nil && open == n ? RelaisColor.accent : RelaisColor.hairlineStrong).frame(width: 2)
            VStack(alignment: .leading, spacing: 6) {
                Text(translated ? point.translation! : "« \(point.quote) »")
                    .font(RelaisType.sans(15))
                    .lineSpacing(5)
                    .foregroundStyle(RelaisColor.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if translated {
                    Text("« \(point.quote) »")
                        .font(RelaisType.sans(12)).italic()
                        .lineSpacing(3)
                        .foregroundStyle(RelaisColor.inkTertiary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let n {
                Button {
                    withAnimation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce)) { open = open == n ? nil : n }
                } label: {
                    Text("\(n)").font(RelaisType.marker).foregroundStyle(RelaisColor.accentText)
                        .frame(width: 22, height: 22)
                        .background(RelaisColor.accentTint, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Source \(n)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func title(_ part: BriefPart) -> String {
        if let t = part.title, !t.isEmpty { return t }
        return Format.country(part.country)
    }

    /// "Mémo de-2026-001 · Katrin Hoffmann, KPMG Allemagne, février 2026"
    private func source(_ part: BriefPart) -> String? {
        let refs = (part.memos ?? []).compactMap { id in memos.first { $0.id == id } }
        guard !refs.isEmpty else { return nil }
        return refs.map { "Mémo \($0.id) · \($0.authorName), \(Format.firm($0.firmIso)), \(Format.month($0.date))" }
            .joined(separator: "\n")
    }
}
