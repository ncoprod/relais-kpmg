import SwiftUI

// MARK: Sidebar (conversations only)

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""
    @State private var renaming: Conversation.ID?
    @State private var newTitle = ""
    @State private var confirmDelete: Conversation.ID?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button { model.toggleSidebar() } label: { Image(systemName: "sidebar.left") }
                    .buttonStyle(IconButtonStyle())
                    .help("Masquer la barre latérale (⌃⌘S)")
                    .accessibilityLabel("Masquer la barre latérale")
            }
            .padding(.horizontal, 12)
            .frame(height: RelaisSpace.strip)
            .contentShape(.rect)
            .gesture(WindowDragGesture())

            HStack { RelaisLockup(height: 21); Spacer() }
                .padding(.horizontal, 22)
                .padding(.top, 2)
                .padding(.bottom, 16)

            VStack(spacing: 8) {
                NewQuestionButton()
                TextField("", text: $query, prompt: Text("Rechercher").foregroundStyle(RelaisColor.caption))
                    .textFieldStyle(.plain)
                    .font(RelaisType.row)
                    .foregroundStyle(RelaisColor.ink)
                    .focused($searchFocused)
                    .onExitCommand { query = ""; searchFocused = false }
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .hairline(RoundedRectangle(cornerRadius: RelaisRadius.row, style: .continuous),
                              searchFocused ? RelaisColor.accent : RelaisColor.hairline)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(groups, id: \.title) { group in
                        Text(group.title)
                            .overline()
                            .foregroundStyle(RelaisColor.caption)
                            .padding(.horizontal, 12)
                            .padding(.top, 14)
                            .padding(.bottom, 6)
                        ForEach(group.items) { c in row(c) }
                    }
                    if groups.isEmpty && !query.isEmpty {
                        Text("Aucune conversation").font(RelaisType.small).foregroundStyle(RelaisColor.caption)
                            .padding(12)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)

            Hairline(color: RelaisColor.hairlineSoft)
            Button { openWindow(id: "dashboard") } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.authorName).font(RelaisType.label).foregroundStyle(RelaisColor.ink)
                    Text(model.serverDown ? "Serveur injoignable" : Format.firm(model.firmIso))
                        .font(RelaisType.caption)
                        .foregroundStyle(model.serverDown ? RelaisColor.danger : RelaisColor.inkTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .frame(height: 48)
                .contentShape(.rect)
            }
            .buttonStyle(RowStyle(selected: false))
            .help("Mes mémos (⇧⌘M)")
            .padding(8)
        }
        .frame(width: RelaisSpace.sidebar)
        .background(RelaisColor.sidebar)
        .confirmationDialog("Supprimer cette conversation ?", isPresented: Binding(
            get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            Button("Supprimer", role: .destructive) { if let id = confirmDelete { model.delete(id) } }
        } message: {
            Text("Elle disparaît de ce Mac. Le journal d'audit du serveur la garde.")
        }
    }

    @ViewBuilder private func row(_ c: Conversation) -> some View {
        if renaming == c.id {
            RenameField(title: $newTitle) { commit in
                if commit { model.rename(c.id, newTitle) }
                renaming = nil
            }
        } else {
            Button { model.selectedId = c.id } label: {
                Text(c.title)
                    .font(RelaisType.row)
                    .lineLimit(1)
                    .foregroundStyle(model.selectedId == c.id ? RelaisColor.ink : RelaisColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .contentShape(.rect)
            }
            .buttonStyle(RowStyle(selected: model.selectedId == c.id))
            .contextMenu {
                Button("Renommer") { newTitle = c.title; renaming = c.id }
                Button("Supprimer", role: .destructive) { confirmDelete = c.id }
            }
            .accessibilityAddTraits(model.selectedId == c.id ? .isSelected : [])
        }
    }

    private var groups: [(title: String, items: [Conversation])] {
        let list = query.isEmpty ? model.conversations : model.conversations.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.turns.contains { $0.question.localizedCaseInsensitiveContains(query) }
        }
        let cal = Calendar.current
        let week = cal.date(byAdding: .day, value: -7, to: .now) ?? .now
        let today = list.filter { cal.isDateInToday($0.createdAt) }
        let recent = list.filter { !cal.isDateInToday($0.createdAt) && $0.createdAt >= week }
        let older = list.filter { $0.createdAt < week }
        return [("Aujourd'hui", today), ("7 derniers jours", recent), ("Plus ancien", older)].filter { !$0.1.isEmpty }
    }
}

/// Sidebar row: grey fill on hover, a slightly stronger grey when selected, never the accent.
struct RowStyle: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View { RowBody(configuration: configuration, selected: selected) }

    private struct RowBody: View {
        let configuration: Configuration
        let selected: Bool
        @State private var hovering = false
        var body: some View {
            configuration.label
                .background(configuration.isPressed ? RelaisColor.pressed
                            : selected ? RelaisColor.selected : hovering ? RelaisColor.hover : .clear,
                            in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
                .onHover { hovering = $0 }
                .animation(RelaisMotion.fast, value: hovering)
        }
    }
}

private struct RenameField: View {
    @Binding var title: String
    let done: (Bool) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $title)
            .textFieldStyle(.plain)
            .font(RelaisType.row)
            .foregroundStyle(RelaisColor.ink)
            .focused($focused)
            .onSubmit { done(true) }
            .onExitCommand { done(false) }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(RelaisColor.field, in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
            .hairline(RoundedRectangle(cornerRadius: RelaisRadius.row, style: .continuous), RelaisColor.accent)
            .onAppear { focused = true }
            .onChange(of: focused) { if !focused { done(true) } }
    }
}

struct NewQuestionButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.newConversation() } label: {
            HStack {
                Text("Nouvelle question").font(RelaisType.sans(14, .medium)).foregroundStyle(RelaisColor.ink)
                Spacer()
                Text("⌘N").font(RelaisType.caption).foregroundStyle(RelaisColor.caption)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .contentShape(.rect)
        }
        .buttonStyle(RowStyle(selected: true))
        .hairline(RoundedRectangle(cornerRadius: RelaisRadius.row, style: .continuous), RelaisColor.hairline)
    }
}

// MARK: Detail: chrome strip, thread, composer

struct DetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if !model.sidebarVisible {
                    Button { model.toggleSidebar() } label: { Image(systemName: "sidebar.left") }
                        .buttonStyle(IconButtonStyle())
                        .help("Afficher la barre latérale (⌃⌘S)")
                        .accessibilityLabel("Afficher la barre latérale")
                    Button { model.newConversation() } label: { Image(systemName: "square.and.pencil") }
                        .buttonStyle(IconButtonStyle())
                        .help("Nouvelle question (⌘N)")
                        .accessibilityLabel("Nouvelle question")
                        .padding(.trailing, 8)
                }
                Text(model.selected?.title ?? "")
                    .font(RelaisType.label)
                    .foregroundStyle(RelaisColor.inkSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: 420, alignment: .leading)
                Spacer(minLength: 12)
                Menu {
                    Button("Journal d'audit") { model.auditAskId = model.selected?.turns.last?.result?.askId }
                        .disabled(model.selected?.turns.last?.result == nil)
                    Button("Mes mémos") { openWindow(id: "dashboard") }
                    Button("Proposer un mémo") { model.pickMemoFile() }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.button)
                .buttonStyle(IconButtonStyle())
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Plus")
            }
            .padding(.leading, model.sidebarVisible ? 20 : 84)
            .padding(.trailing, 16)
            .frame(height: RelaisSpace.strip)
            .contentShape(.rect)
            .gesture(WindowDragGesture())

            ThreadView().id(model.selectedId)
        }
        .background(RelaisColor.canvas)
    }
}

struct ThreadView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var space

    var body: some View {
        let turns = model.selected?.turns ?? []
        GeometryReader { geo in
            let column = RelaisSpace.column(geo.size.width)
            Group {
                if turns.isEmpty {
                    VStack(spacing: 28) {
                        Spacer()
                        VStack(spacing: 18) {
                            RelaisMark(size: 40)
                            Text("Que voulez-vous savoir ?")
                                .font(RelaisType.display)
                                .tracking(-0.6)
                                .foregroundStyle(RelaisColor.ink)
                        }
                        Composer(width: column, hero: true).matchedGeometryEffect(id: "composer", in: space)
                        Spacer()
                        Spacer()
                    }
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: RelaisSpace.betweenTurns) {  // not lazy: a lazy stack re-estimates a long turn when it changes height and jumps to the top
                                ForEach(turns) { turn in
                                    TurnView(turn: turn, first: turn.id == turns.first?.id)
                                        .id(turn.id)
                                        .transition(.opacity.combined(with: .offset(y: reduce ? 0 : 6)))
                                }
                            }
                            .frame(width: column)
                            .padding(.top, 8)
                            .padding(.bottom, 48)
                            .frame(maxWidth: .infinity)
                        }
                        .scrollEdgeEffectHidden(true, for: .all)
                        .onAppear { proxy.scrollTo(turns.last?.id, anchor: .bottom) }
                        .onChange(of: turns.last?.id) {
                            withAnimation(RelaisMotion.pick(RelaisMotion.slow, reduce: reduce)) {
                                proxy.scrollTo(turns.last?.id, anchor: .bottom)
                            }
                        }
                        .onChange(of: turns.last?.waiting) { proxy.scrollTo(turns.last?.id, anchor: .top) }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 0) {
                            // Fade band: the transcript dissolves into the canvas above the composer.
                            LinearGradient(colors: [RelaisColor.canvas.opacity(0), RelaisColor.canvas],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 36)
                                .allowsHitTesting(false)
                            Composer(width: column, hero: false)
                                .matchedGeometryEffect(id: "composer", in: space)
                                .padding(.bottom, 20)
                                .frame(maxWidth: .infinity)
                                .background(RelaisColor.canvas)
                        }
                    }
                }
            }
        }
        .animation(RelaisMotion.pick(RelaisMotion.slow, reduce: reduce), value: turns.isEmpty)
        .animation(RelaisMotion.pick(RelaisMotion.standard, reduce: reduce), value: turns.count)
    }
}

struct TurnView: View {
    let turn: Turn
    let first: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: RelaisSpace.inTurn) {
            HStack {
                Spacer(minLength: 120)
                Text(turn.question)
                    .font(RelaisType.body)
                    .lineSpacing(RelaisType.bubbleLeading)
                    .foregroundStyle(RelaisColor.ink)
                    .textSelection(.enabled)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 16)
                    .background(RelaisColor.bubble, in: .rect(cornerRadius: RelaisRadius.bubble, style: .continuous))
            }
            if turn.result != nil, !(turn.steps ?? []).isEmpty {
                EngineSteps(turn: turn)
            }
            if let r = turn.result {
                if r.isLevel1 {
                    LevelOneTurn(turn: turn, result: r, showDisclaimer: first)
                } else {
                    LevelTwoAnswer(turn: turn, result: r)
                }
            } else if let failure = turn.failure {
                if turn.needsSubscription == true {
                    // the subscription is set in Settings (« Modèle : votre abonnement »)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(failure).font(RelaisType.body).foregroundStyle(RelaisColor.danger)
                        HStack(spacing: 8) {
                            Button("Reconnecter mon abonnement") { openSettings() }
                                .buttonStyle(InkButtonStyle(compact: true))
                            Button("Réessayer") { model.retry(turn) }.buttonStyle(QuietButtonStyle())
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Text(failure).font(RelaisType.body).foregroundStyle(RelaisColor.danger)
                        Button("Réessayer") { model.retry(turn) }.buttonStyle(QuietButtonStyle())
                    }
                }
            } else {
                EngineSteps(turn: turn)
            }
        }
    }
}

/// The engine's work, step by step, live: what it is doing now (with a sweep and the time spent), what is done (with
/// what it found). Once the result is in, it folds into one line, "Analyse faite en 31 s", that opens again.
struct EngineSteps: View {
    let turn: Turn
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    private struct Line: Hashable, Identifiable {
        let id: String
        let text: String
        let done: Bool
    }

    private var finished: Bool { turn.result != nil || turn.failure != nil }
    private var level2: Bool { turn.result.map { !$0.isLevel1 } ?? false }

    private var lines: [Line] {
        let steps = turn.steps ?? []
        func has(_ s: String) -> Bool { steps.contains { $0.step == s } }
        guard let scope = steps.first(where: { $0.step == "scope" }) else {
            return [Line(id: "scope", text: "Lecture de la question et des pays concernés", done: finished)]
        }
        let names = (scope.countries ?? []).map(Format.country)
        var out = [Line(id: "scope", text: names.isEmpty ? "Aucun pays reconnu dans la question"
                                                         : "Pays concernés : \(Format.list(names))", done: true)]
        guard let rel = steps.first(where: { $0.step == "release" }) else {
            return out + [Line(id: "release", text: "Interrogation des cabinets du réseau", done: finished)]
        }
        let firms = (rel.firms ?? []).map(Format.firm)
        let n = rel.memos ?? 0
        let who = firms.count <= 3 ? Format.list(firms)
                                   : "\(firms.prefix(2).joined(separator: ", ")) et \(firms.count - 2) autres cabinets"
        let asked = rel.asked.map { "\($0) cabinets interrogés · " } ?? ""
        let aside = max(0, n - (rel.usable ?? n))
        out.append(Line(id: "release", text: firms.isEmpty ? "\(asked)aucun n'a de mémo sur ces pays"
                        : "\(asked)\(who) \(firms.count > 1 ? "ont" : "a") ouvert \(n) mémo\(n > 1 ? "s" : "")"
                          + (aside > 0 ? " · \(aside) périmé\(aside > 1 ? "s" : "") ou réservé\(aside > 1 ? "s" : "") écarté\(aside > 1 ? "s" : "")" : ""),
                        done: true))
        if firms.isEmpty { return out }
        let ans = steps.first(where: { $0.step == "answer" })
        let wrote = ans != nil || has("check") || finished
        let read = n - aside
        if !wrote {
            out.append(Line(id: "read", text: "Lecture de \(read) mémo\(read > 1 ? "s" : "") et rédaction"
                            + (names.count > 1 ? ", pays par pays" : ""),
                            done: false))
            return out
        }
        let passes = ans?.passes ?? 0
        out.append(Line(id: "read", text: "\(read) mémo\(read > 1 ? "s" : "") lu\(read > 1 ? "s" : "")"
                        + (passes > 0 ? " en \(passes) passe\(passes > 1 ? "s" : "")" : ""), done: true))
        if level2 {
            out.append(Line(id: "expert", text: "Aucun mémo ne répond de façon sûre : un expert est proposé", done: true))
            return out
        }
        if let c = ans?.cited, c > 0 {
            let multi = (ans?.parts ?? []).count > 1
            out.append(Line(id: "draft", text: "Réponse rédigée\(multi ? " pays par pays" : "") à partir de \(c) mémo\(c > 1 ? "s" : "")",
                            done: true))
        }
        // the checks on quotes and figures are code and take milliseconds: done as soon as the step is reported
        let ck = steps.first(where: { $0.step == "check" })
        let checked = has("report") || finished
        if ck == nil && !checked { return out }
        if !checked {
            out.append(Line(id: "check", text: "Vérification des citations, des chiffres et des dates", done: false))
            return out
        }
        var found: [String] = []
        if let q = ck?.quotes { found.append(q ? "citations mot pour mot" : "une phrase n'est pas citée mot pour mot") }
        if let f = ck?.figures { found.append(f ? "chiffres retrouvés dans les mémos" : "un chiffre absent des mémos") }
        if let u = ck?.until { found.append("en vigueur jusqu'au \(Format.day(u))") }
        out.append(Line(id: "check", text: found.isEmpty ? "Citations et chiffres vérifiés"
                                                         : "Vérifié : \(Format.list(found))", done: true))
        let rep = steps.first(where: { $0.step == "report" })
        let cov = (ck?.aspects ?? 0) > 0 ? "\(ck!.covered ?? 0) aspect\((ck!.covered ?? 0) > 1 ? "s" : "") sur \(ck!.aspects!) traité\((ck!.covered ?? 0) > 1 ? "s" : "") · " : ""
        let done = "\(cov)situation comparée à la vôtre" + (rep?.score.map { " · confiance \($0) %" } ?? "")
        out.append(Line(id: "report", text: finished
                        ? done.prefix(1).uppercased() + done.dropFirst()
                        : "Comparaison avec votre situation et calcul de la confiance", done: finished))
        return out
    }

    private var duration: String? {
        guard let end = turn.answeredAt else { return nil }
        let s = Int(end.timeIntervalSince(turn.askedAt).rounded())
        return s < 60 ? "\(s) s" : "\(s / 60) min \(s % 60) s"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if !finished || open {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(lines) { line in
                        StepLine(text: line.text, done: line.done)
                            .transition(reduce ? .opacity : .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity))
                    }
                }
                .padding(.leading, 4)
                .transition(.opacity)
            }
        }
        .animation(RelaisMotion.pick(.spring(response: 0.42, dampingFraction: 0.85), reduce: reduce), value: lines)
        .animation(RelaisMotion.pick(RelaisMotion.slow, reduce: reduce), value: open)
        .animation(RelaisMotion.pick(RelaisMotion.slow, reduce: reduce), value: finished)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var header: some View {
        if finished {
            Button { open.toggle() } label: {
                HStack(spacing: 6) {
                    RelaisMark(size: 12)
                    Text(duration.map { "Analyse faite en \($0)" } ?? "Analyse faite")
                    Text("· \(lines.count) étapes").foregroundStyle(RelaisColor.caption)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .font(RelaisType.small)
                .foregroundStyle(RelaisColor.inkTertiary)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(open ? "Masquer les étapes" : "Afficher les étapes")
        } else {
            HStack(spacing: 8) {
                ThinkingMark()
                Text("Relais analyse votre question").font(RelaisType.sans(14, .medium))
                    .foregroundStyle(RelaisColor.inkSecondary)
                TimelineView(.periodic(from: turn.askedAt, by: 1)) { ctx in
                    Text("\(max(0, Int(ctx.date.timeIntervalSince(turn.askedAt)))) s")
                        .font(RelaisType.small).monospacedDigit()
                        .foregroundStyle(RelaisColor.caption)
                        .contentTransition(.numericText())
                }
            }
        }
    }
}

/// One step: a check that pops in once done, else a small spinner and the text with a sweep.
struct StepLine: View {
    let text: String
    let done: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            ZStack {
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(RelaisColor.caption)
                        .transition(reduce ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                } else {
                    ProgressView().controlSize(.mini).transition(.opacity)
                }
            }
            .frame(width: 14, height: 14)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            if done {
                Text(text).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                    .transition(.opacity)
            } else {
                SweepText(text: text, small: true)
            }
        }
        .animation(RelaisMotion.pick(.spring(response: 0.35, dampingFraction: 0.7), reduce: reduce), value: done)
    }
}

/// A slow breathing glyph while the engine works.
struct ThinkingMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        RelaisMark(size: 14, passing: true)
    }
}

/// The one loader: a line of text with a light sweep every 1.5 s, static under Reduce Motion.
struct SweepText: View {
    let text: String
    var small = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let label = Text(text).font(small ? RelaisType.small : RelaisType.body)
            .foregroundStyle(small ? RelaisColor.inkSecondary : RelaisColor.inkTertiary)
        if reduce {
            label
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8)
                let phase = max(0, t - 0.3) / 1.5
                label.overlay {
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, (scheme == .dark ? Color.white : .black).opacity(0.5), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.4)
                            .offset(x: (g.size.width * 1.4) * phase - g.size.width * 0.4)
                    }
                    .mask(label)
                }
            }
        }
    }
}

// MARK: Composer

struct Composer: View {
    let width: CGFloat
    let hero: Bool
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    private var text: String { model.composerDraft }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            if let hint = model.composerHint {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "text.badge.checkmark").foregroundStyle(RelaisColor.accent)
                    Text(hint)
                        .font(RelaisType.small)
                        .foregroundStyle(RelaisColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button { model.composerHint = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(IconButtonStyle(size: 22))
                        .accessibilityLabel("Masquer l'indication")
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }
            TextField("", text: $model.composerDraft,
                      prompt: Text("Posez une question fiscale ou juridique").foregroundStyle(RelaisColor.caption),
                      axis: .vertical)
                .font(RelaisType.body)
                .lineSpacing(4)
                .textFieldStyle(.plain)
                .foregroundStyle(RelaisColor.ink)
                .lineLimit(hero ? 2...14 : 1...14)
                .focused($focused)
                .onSubmit(send)
                .padding(.leading, 14)
                .padding(.trailing, 8)
                .padding(.top, 6)
            HStack(spacing: 8) {
                Button { model.pickMemoFile() } label: {
                    Image(systemName: "plus").font(.system(size: 14, weight: .regular))
                }
                .buttonStyle(RoundStyle(fill: RelaisColor.selector, ink: RelaisColor.inkSecondary))
                .help("Proposer un mémo (PDF, Word, Markdown ou texte)")
                .accessibilityLabel("Proposer un mémo")

                Menu {
                    Picker("Pays", selection: $model.jurisdiction) {
                        Text("Tous pays").tag(String?.none)
                        Divider()
                        ForEach(model.countries) { Text($0.label).tag(Optional($0.iso)) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: 5) {
                        Text(model.jurisdiction.map(Format.country) ?? "Tous pays")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                }
                .menuStyle(.button)
                .buttonStyle(QuietButtonStyle(compact: true))
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Droit applicable")

                Spacer()
                sendButton
            }
        }
        .padding(.top, 8)
        .padding([.horizontal, .bottom], 8)
        .frame(width: width)
        .background(RelaisColor.field, in: .rect(cornerRadius: RelaisRadius.panel, style: .continuous))
        .hairline(RoundedRectangle(cornerRadius: RelaisRadius.panel, style: .continuous))
        .shadow(color: .black.opacity(0.04), radius: 12, y: 4)
        .onAppear { focused = true }
        .onChange(of: model.composerFocus) { focused = true }
    }

    private var sendButton: some View {
        let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button {
            model.isAsking ? model.stop() : send()
        } label: {
            Image(systemName: model.isAsking ? "stop.fill" : "arrow.up")
                .font(.system(size: model.isAsking ? 10 : 14, weight: .semibold))
                .contentTransition(.opacity)
        }
        .buttonStyle(RoundStyle(fill: RelaisColor.accent, ink: RelaisColor.onAccent))
        .disabled(empty && !model.isAsking)
        .accessibilityLabel(model.isAsking ? "Arrêter" : "Envoyer")
        .keyboardShortcut(.return, modifiers: .command)
    }

    private func send() {
        guard !model.isAsking else { return }
        let q = text
        model.composerDraft = ""
        model.composerHint = nil
        model.send(q)
    }
}

/// 32 pt circle: "+" on the left of the composer, send on the right.
struct RoundStyle: ButtonStyle {
    let fill: Color
    let ink: Color
    func makeBody(configuration: Configuration) -> some View { RoundBody(configuration: configuration, fill: fill, ink: ink) }

    private struct RoundBody: View {
        let configuration: Configuration
        let fill: Color
        let ink: Color
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false
        var body: some View {
            configuration.label
                .foregroundStyle(ink)
                .frame(width: 32, height: 32)
                .background(fill, in: .rect(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RelaisColor.hover)
                    .opacity(hovering && enabled ? 1 : 0))
                .opacity(!enabled ? 0.35 : configuration.isPressed ? 0.75 : 1)
                .contentShape(.rect(cornerRadius: 10))
                .onHover { hovering = $0 }
                .animation(RelaisMotion.fast, value: hovering)
                .animation(RelaisMotion.fast, value: enabled)
        }
    }
}

// MARK: Toast and drop overlay

struct ToastView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovering = false

    var body: some View {
        ZStack {
            if let message = model.toast {
                Text(message)
                    .font(RelaisType.label)
                    .foregroundStyle(RelaisColor.onToast)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(RelaisColor.toast, in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
                    .hairline(RoundedRectangle(cornerRadius: RelaisRadius.row, style: .continuous), RelaisColor.hairline)
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                    .onHover { hovering = $0 }
                    .onTapGesture { dismiss() }
                    .transition(.opacity.combined(with: .offset(y: reduce ? 0 : -6)))
                    .task(id: message) {
                        repeat { try? await Task.sleep(for: .seconds(4)) } while hovering
                        dismiss()
                    }
            }
        }
        .padding(.top, 14)
        .animation(RelaisMotion.pick(RelaisMotion.toast, reduce: reduce), value: model.toast)
    }

    private func dismiss() { model.toast = nil }
}

struct DropOverlay: View {
    var body: some View {
        ZStack {
            RelaisColor.scrim.ignoresSafeArea()
            VStack(spacing: 6) {
                Text("Déposer pour proposer ce mémo").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                Text("PDF, Word, Markdown ou texte. Seul le texte part au serveur.")
                    .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
            }
            .padding(32)
            .frame(width: 440)
            .background(RelaisColor.sheet, in: .rect(cornerRadius: RelaisRadius.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: RelaisRadius.panel, style: .continuous)
                .strokeBorder(RelaisColor.accent, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}
