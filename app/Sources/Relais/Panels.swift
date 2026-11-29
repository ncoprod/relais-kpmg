import SwiftUI

// MARK: Memo sheet

struct MemoSheet: View {
    let target: MemoTarget
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var memo: Memo?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let memo {
                        content(memo)
                    } else if let failure {
                        Text(failure).font(RelaisType.body).foregroundStyle(RelaisColor.danger)
                    } else {
                        SweepText(text: "Opening memo")
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hairline(color: RelaisColor.hairlineSoft)
            HStack {
                Spacer()
                Button("Close") { dismiss() }.buttonStyle(InkButtonStyle(compact: true)).keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 600, height: 620)
        .background(RelaisColor.sheet)
        .task {
            if let kept = model.paidMemo(target.memoId, askId: target.askId) { memo = kept; return }
            do { memo = try await model.api.memo(target.memoId, askId: target.askId) } catch {
                failure = error.localizedDescription
            }
        }
    }

    @ViewBuilder private func content(_ m: Memo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(m.id).font(RelaisType.mono).foregroundStyle(RelaisColor.caption).padding(.bottom, 4)
            Text(m.question ?? "Memo \(m.id)").font(RelaisType.head(18, .semibold))
                .foregroundStyle(RelaisColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 6)
            Text("\(m.author.name), \(m.author.service.map { "\($0), " } ?? "")\(m.firm.name)")
                .font(RelaisType.small).foregroundStyle(RelaisColor.inkSecondary)
            Text("Written \(Format.day(m.date)), valid until \(Format.day(m.validUntil))")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
            Text("Applicable law: \(m.jurisdictions.map(Format.country).joined(separator: ", "))")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
        }
        if let passages = m.passages, !passages.isEmpty {
            if let s = m.solution {
                Text(s).font(RelaisType.body).lineSpacing(RelaisType.bodyLeading).foregroundStyle(RelaisColor.ink)
                    .textSelection(.enabled)
            }
            Hairline()
            ForEach(passages) { p in
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.id.replacingOccurrences(of: "p", with: "Passage "))
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                    Text(p.text).font(RelaisType.body).lineSpacing(RelaisType.bodyLeading).foregroundStyle(RelaisColor.ink)
                        .textSelection(.enabled)
                }
            }
        } else if m.mode != "auto" {
            Text("The author has made this memo contact only. Its content never leaves their firm.")
                .font(RelaisType.body).foregroundStyle(RelaisColor.ink)
        } else {
            Text("The full memo opens once the answer is shown. Its cited passages then appear in the answer.")
                .font(RelaisType.body).foregroundStyle(RelaisColor.ink)
        }
    }
}

// MARK: Audit sheet

struct AuditSheet: View {
    let askId: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var events: [AuditEvent] = []
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Audit log").font(RelaisType.title).foregroundStyle(RelaisColor.ink).padding([.horizontal, .top], 24)
            Text("Each entry carries the hash of the previous one. Altering any entry breaks the rest of the chain.")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(events) { e in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(label(e.kind)).font(RelaisType.label).foregroundStyle(RelaisColor.ink)
                                Spacer()
                                Text(time(e.at)).font(RelaisType.caption).monospacedDigit()
                                    .foregroundStyle(RelaisColor.inkTertiary)
                            }
                            Text(e.data.summary).font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
                                .lineLimit(3).textSelection(.enabled)
                            if let h = e.hash {
                                Text(h.prefix(16)).font(RelaisType.num(10.5))
                                    .foregroundStyle(RelaisColor.caption)
                            }
                        }
                        .padding(.vertical, 12)
                        Hairline(color: RelaisColor.hairlineSoft)
                    }
                }
                .padding(.horizontal, 24)
            }
            .overlay { if let failure { Text(failure).foregroundStyle(RelaisColor.danger) } }
            Hairline(color: RelaisColor.hairlineSoft)
            HStack {
                Spacer()
                Button("Close") { dismiss() }.buttonStyle(InkButtonStyle(compact: true)).keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 620, height: 560)
        .background(RelaisColor.sheet)
        .task {
            do { events = try await model.api.audit(askId) } catch { failure = error.localizedDescription }
        }
    }

    private func label(_ kind: String) -> String {
        [
            "ask": "Question received", "rewrite": "Keywords", "search": "Search", "agent_step": "Agent step",
            "gates": "Citation check", "offer_n1": "Answer offered", "route_n2": "Referred to an expert",
            "validated": "Answer validated", "payment": "Internal recharge", "n2_request": "Expert request",
            "memo_contributed": "Memo submitted", "answer_withheld": "Answer held until validation",
            "refund": "Recharge refunded", "notify_author": "Author notified", "model_call": "Model call",
        ][kind] ?? kind
    }

    private func time(_ iso: String) -> String {
        (try? Date(iso, strategy: .iso8601))?.formatted(date: .omitted, time: .standard) ?? iso
    }
}

// MARK: Contribute (after a file drop)

struct ContributeSheet: View {
    let draft: Draft
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var mode = "auto"
    @State private var validUntil = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var service = ""
    @State private var sending = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Submit a memo").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                Text("\(draft.filename), \(draft.text.count.formatted(.number.locale(Locale(identifier: "en_GB")))) characters")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
            }
            Form {
                Picker("Use", selection: $mode) {
                    Text("Automatic answer").tag("auto")
                    Text("Contact only").tag("contact_only")
                }
                .pickerStyle(.radioGroup)
                DatePicker("Valid until", selection: $validUntil, in: Date.now..., displayedComponents: .date)
                TextField("Your department", text: $service, prompt: Text("Indirect tax"))
                LabeledContent("Author", value: "\(model.authorName), \(Format.firm(model.firmIso))")
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            Text(mode == "auto"
                 ? "Relais extracts the passages verbatim. An answer can cite only these passages, and your firm receives an internal recharge for each use."
                 : "The content stays with you. Relais only shows that you have handled the topic and puts people in touch with you.")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
            if let failure {
                Text(failure).font(RelaisType.caption).foregroundStyle(RelaisColor.danger).lineLimit(4)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.draft = nil; dismiss() }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(sending ? "Publishing…" : "Publish memo") {
                    Task {
                        sending = true
                        failure = await model.publish(draft, mode: mode, validUntil: validUntil, service: service)
                        sending = false
                    }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(sending)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 520)
        .background(RelaisColor.sheet)
    }
}

// MARK: My memos (author dashboard window)

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @State private var data: AuthorDashboard?
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let d = data {
                    VStack(alignment: .leading, spacing: 4) {
                        if d.memos.isEmpty {
                            Text("You have not published any memos yet.")
                                .font(RelaisType.head(22, .semibold)).foregroundStyle(RelaisColor.ink)
                        } else if d.paidAtEngine == true && d.earningsEur == 0 {
                            // the network's engine sells automatic answers: this node does not know what they paid
                            Text(Self.count(d.memos.count, "published memo", "published memos"))
                                .font(RelaisType.head(22, .semibold)).foregroundStyle(RelaisColor.ink)
                        } else {
                            Text("\(Format.euros(d.earningsEur)) paid to your firm")
                                .font(RelaisType.head(22, .semibold)).foregroundStyle(RelaisColor.ink)
                        }
                        if !d.memos.isEmpty {
                            Text(summary(d)).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                        }
                        if model.invitation != nil {
                            Text("Signed in as \(d.authorId)")
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.caption)
                        }
                    }
                    ExpertInboxSection()
                    Hairline()
                    ForEach(d.memos) { m in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.question ?? m.id).font(RelaisType.label).foregroundStyle(RelaisColor.ink)
                            Text("\(Format.day(m.date)), \(m.isContactOnly ? "contact only" : "automatic answer")")
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                } else if let failure {
                    Text(failure).foregroundStyle(RelaisColor.danger)
                } else {
                    SweepText(text: "Loading")
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(RelaisColor.canvas)
        .navigationTitle("My memos")
        .task(id: model.authorId) {
            do {
                data = try await model.api.dashboard(model.authorId)
                failure = nil
            } catch { failure = error.localizedDescription }
        }
    }

    /// On the network the author is the signed-in user (the bridge ignores the id); with the network's engine, the
    /// author's firm's node counts the questions it released their memos for, not the answers paid at the engine.
    private func summary(_ d: AuthorDashboard) -> String {
        var parts = [Self.count(d.memos.count, "published memo", "published memos")]
        if d.paidAtEngine == true {
            parts.append("read by the engine for \(Self.count(d.released ?? 0, "question", "questions"))")
        } else {
            parts.append("cited in \(Self.count(d.uses, "answer", "answers"))")
        }
        parts.append(Self.count(d.expertRequests, "expert request", "expert requests"))
        var out = parts.joined(separator: ", ")
        if d.paidAtEngine == true {
            out += ". Payments for automatic answers are recorded by the network's engine, not by your firm's node."
        }
        return out
    }

    /// English plural: "1 memo", "0 memos", "3 memos".
    private static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        "\(n.formatted(.number.locale(Locale(identifier: "en_GB")))) \(n == 1 ? singular : plural)"
    }
}

// MARK: Settings

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $model.appearance) {
                    Text("Dark").tag("dark")
                    Text("Light").tag("light")
                    Text("System").tag("system")
                }
                .pickerStyle(.segmented)
            }
            InvitationSection()
            if model.invitation != nil { SubscriptionSection() }
            Section(model.invitation == nil ? "Server" : "Local server (outside the test network)") {
                TextField("Address", text: $model.serverURL)
                LabeledContent("Status") {
                    if let h = model.health {
                        Text("Connected, \(h.memos.formatted(.number.locale(Locale(identifier: "en_GB")))) memos")
                    } else {
                        Text(model.serverDown ? "Unreachable" : "Checking…")
                    }
                }
                Button("Check") { Task { await model.refreshHealth() } }
            }
            Section("You") {
                TextField("User ID", text: $model.requesterId)
                TextField("Name", text: $model.authorName)
                TextField("Author ID", text: $model.authorId)
                Picker("Firm", selection: $model.firmIso) {
                    ForEach(model.countries) { Text($0.label).tag($0.iso) }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(RelaisColor.sheet)
        .frame(width: 480)
        .padding(.vertical, 8)
    }
}
