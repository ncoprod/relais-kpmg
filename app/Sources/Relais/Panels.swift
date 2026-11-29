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
                        SweepText(text: "Ouverture du mémo")
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hairline(color: RelaisColor.hairlineSoft)
            HStack {
                Spacer()
                Button("Fermer") { dismiss() }.buttonStyle(InkButtonStyle(compact: true)).keyboardShortcut(.cancelAction)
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
            Text(m.question ?? "Mémo \(m.id)").font(RelaisType.head(18, .semibold))
                .foregroundStyle(RelaisColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 6)
            Text("\(m.author.name), \(m.author.service.map { "\($0), " } ?? "")\(m.firm.name)")
                .font(RelaisType.small).foregroundStyle(RelaisColor.inkSecondary)
            Text("Rédigé le \(Format.day(m.date)), valable jusqu'au \(Format.day(m.validUntil))")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
            Text("Droit de \(m.jurisdictions.map(Format.country).joined(separator: ", "))")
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
            Text("L'auteur réserve ce mémo à la mise en relation. Son contenu ne quitte pas sa firme.")
                .font(RelaisType.body).foregroundStyle(RelaisColor.ink)
        } else {
            Text("Le mémo complet s'ouvre une fois la réponse affichée. Ses extraits cités sont alors visibles dans la réponse.")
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
            Text("Journal d'audit").font(RelaisType.title).foregroundStyle(RelaisColor.ink).padding([.horizontal, .top], 24)
            Text("Chaque ligne porte l'empreinte de la précédente. Une ligne modifiée casse toute la suite.")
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
                Button("Fermer") { dismiss() }.buttonStyle(InkButtonStyle(compact: true)).keyboardShortcut(.cancelAction)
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
            "ask": "Question reçue", "rewrite": "Mots-clés", "search": "Recherche", "agent_step": "Étape de l'agent",
            "gates": "Contrôle des citations", "offer_n1": "Réponse proposée", "route_n2": "Orientation vers un expert",
            "validated": "Réponse validée", "payment": "Refacturation", "n2_request": "Demande d'expert",
            "memo_contributed": "Mémo proposé", "answer_withheld": "Réponse gardée jusqu'à validation",
            "refund": "Refacturation annulée", "notify_author": "Auteur informé", "model_call": "Appel au modèle",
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
                Text("Proposer un mémo").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                Text("\(draft.filename), \(draft.text.count.formatted(.number.locale(Format.fr))) caractères")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
            }
            Form {
                Picker("Usage", selection: $mode) {
                    Text("Réponse automatique").tag("auto")
                    Text("Mise en relation seule").tag("contact_only")
                }
                .pickerStyle(.radioGroup)
                DatePicker("Valable jusqu'au", selection: $validUntil, in: Date.now..., displayedComponents: .date)
                TextField("Votre service", text: $service, prompt: Text("Fiscalité indirecte"))
                LabeledContent("Auteur", value: "\(model.authorName), \(Format.firm(model.firmIso))")
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            Text(mode == "auto"
                 ? "Relais extrait les passages mot pour mot. Une réponse ne pourra citer que ces passages, et chaque usage est refacturé à votre firme."
                 : "Le contenu reste chez vous. Relais montre seulement que vous avez traité le sujet et vous met en relation.")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
            if let failure {
                Text(failure).font(RelaisType.caption).foregroundStyle(RelaisColor.danger).lineLimit(4)
            }
            HStack {
                Spacer()
                Button("Annuler") { model.draft = nil; dismiss() }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(sending ? "Publication" : "Publier le mémo") {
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
                            Text("Vous n'avez pas encore de mémo publié.")
                                .font(RelaisType.head(22, .semibold)).foregroundStyle(RelaisColor.ink)
                        } else if d.paidAtEngine == true && d.earningsEur == 0 {
                            // the network's engine sells automatic answers: this node does not know what they paid
                            Text(Format.count(d.memos.count, "mémo publié", "mémos publiés"))
                                .font(RelaisType.head(22, .semibold)).foregroundStyle(RelaisColor.ink)
                        } else {
                            Text("\(Format.euros(d.earningsEur)) reversés à votre firme")
                                .font(RelaisType.head(22, .semibold)).foregroundStyle(RelaisColor.ink)
                        }
                        if !d.memos.isEmpty {
                            Text(summary(d)).font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
                        }
                        if model.invitation != nil {
                            Text("Connecté en tant que \(d.authorId)")
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.caption)
                        }
                    }
                    ExpertInboxSection()
                    Hairline()
                    ForEach(d.memos) { m in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.question ?? m.id).font(RelaisType.label).foregroundStyle(RelaisColor.ink)
                            Text("\(Format.day(m.date)), \(m.isContactOnly ? "mise en relation seule" : "réponse automatique")")
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                } else if let failure {
                    Text(failure).foregroundStyle(RelaisColor.danger)
                } else {
                    SweepText(text: "Chargement")
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(RelaisColor.canvas)
        .navigationTitle("Mes mémos")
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
        var parts = [Format.count(d.memos.count, "mémo publié", "mémos publiés")]
        if d.paidAtEngine == true {
            parts.append("\(d.memos.count > 1 ? "lus" : "lu") par le moteur pour \(Format.count(d.released ?? 0, "question"))")
        } else {
            parts.append(Format.count(d.uses, "réponse les a cités", "réponses les ont cités"))
        }
        parts.append(Format.count(d.expertRequests, "demande d'expert", "demandes d'expert"))
        var out = parts.joined(separator: ", ")
        if d.paidAtEngine == true {
            out += ". Les paiements des réponses automatiques sont tenus par le moteur du réseau, pas par le nœud de votre firme."
        }
        return out
    }
}

// MARK: Settings

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Apparence") {
                Picker("Thème", selection: $model.appearance) {
                    Text("Sombre").tag("dark")
                    Text("Clair").tag("light")
                    Text("Système").tag("system")
                }
                .pickerStyle(.segmented)
            }
            InvitationSection()
            if model.invitation != nil { SubscriptionSection() }
            Section(model.invitation == nil ? "Serveur" : "Serveur local (hors réseau de test)") {
                TextField("Adresse", text: $model.serverURL)
                LabeledContent("État") {
                    if let h = model.health {
                        Text("Connecté, \(h.memos.formatted(.number.locale(Format.fr))) mémos")
                    } else {
                        Text(model.serverDown ? "Injoignable" : "Vérification")
                    }
                }
                Button("Vérifier") { Task { await model.refreshHealth() } }
            }
            Section("Vous") {
                TextField("Identifiant", text: $model.requesterId)
                TextField("Nom", text: $model.authorName)
                TextField("Identifiant d'auteur", text: $model.authorId)
                Picker("Firme", selection: $model.firmIso) {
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
