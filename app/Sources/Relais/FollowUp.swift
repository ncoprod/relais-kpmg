import SwiftUI

// MARK: After a request to an expert: the quote, then accepting it

/// What happens once the question was sent to an expert: waiting for the quote, the quote and its message, accepting
/// it on a matter code (the expert's firm is re-invoiced then, not before), or the expert declining.
struct ExpertFollowUp: View {
    let turn: Turn
    @Environment(AppModel.self) private var model
    @State private var matter = ""
    @State private var confirm = false

    private var name: String {
        turn.memos.first { $0.authorId == turn.expert?.expertAuthorId }?.authorName
            ?? turn.related.first { $0.authorId == turn.expert?.expertAuthorId }?.authorName ?? "L'expert"
    }
    private var email: String? { turn.memos.first { $0.authorId == turn.expert?.expertAuthorId }?.authorEmail }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let engaged = turn.engaged, let line = engaged.first {
                Text("Devis accepté : \(Format.euros(line.amountEur)) refacturés à \(Format.firm(String(line.payee.dropFirst(5)))), sur le dossier \(turn.matter ?? "").")
                    .font(RelaisType.body).foregroundStyle(RelaisColor.ink)
                Text("\(name) vous recontacte. Relais garde la trace de l'engagement.")
                    .font(RelaisType.small).foregroundStyle(RelaisColor.inkTertiary)
            } else if let q = turn.quote, q.accepted == true, let price = q.priceEur {
                Text("\(name) propose \(Format.euros(price)).")
                    .font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                if let m = q.message, !m.isEmpty {
                    Text("« \(m) »").font(RelaisType.body).foregroundStyle(RelaisColor.inkSecondary)
                }
                HStack(spacing: 8) {
                    TextField("Dossier", text: $matter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                        .onAppear { if matter.isEmpty { matter = model.lastMatter } }
                    Button("Accepter le devis — \(Format.euros(price))") { confirm = true }
                        .buttonStyle(InkButtonStyle())
                        .disabled(matter.trimmingCharacters(in: .whitespaces).isEmpty || model.busyTurn == turn.id)
                }
                .confirmationDialog("Accepter le devis de \(name) ?", isPresented: $confirm) {
                    Button("Accepter — \(Format.euros(price))") { Task { await model.engage(turn, matter: matter) } }
                } message: {
                    Text("\(Format.euros(price)) refacturés à sa firme sur le dossier \(matter).")
                }
            } else if let q = turn.quote, q.accepted == false {
                Text("\(name) ne peut pas prendre cette question." + ((q.message ?? "").isEmpty ? "" : " « \(q.message!) »"))
                    .font(RelaisType.body).foregroundStyle(RelaisColor.inkSecondary)
            } else {
                Text("Question envoyée à \(name). En attente de son devis ; rien n'est facturé avant votre accord.")
                    .font(RelaisType.small).foregroundStyle(RelaisColor.inkSecondary)
            }
            if let email, turn.engaged == nil, let url = mailto(email, subject: "Relais : \(turn.question)") {
                Link("Écrire à \(email)", destination: url).font(RelaisType.small)
            }
        }
        .task(id: turn.expert?.requestId) {
            // asks again every few seconds until the expert answered (the expert replies from their author space)
            while !Task.isCancelled && turn.quote == nil {
                await model.refreshStatus(turn)
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

// MARK: After a contest: the decision, and one appeal

struct ContestFollowUp: View {
    let turn: Turn
    @Environment(AppModel.self) private var model
    @State private var appealing = false
    @State private var detail = ""

    private var refused: Bool {
        (turn.status ?? []).contains { $0.kind == "contest" && $0.accepted == false } && turn.decision == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let d = turn.decision {
                Text(d.accepted == true
                     ? "Remboursé par \(d.reviewerName ?? "la firme de l'auteur")." : "Maintenu par \(d.reviewerName ?? "la firme de l'auteur").")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.ink)
                if let n = d.note, !n.isEmpty {
                    Text("« \(n) »").font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
                }
            } else if refused && turn.appealed != true {
                if appealing {
                    TextField("Pourquoi la décision vous semble à revoir", text: $detail, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(2...4)
                    HStack {
                        Button("Envoyer l'appel") { Task { await model.appeal(turn, detail: detail) } }
                            .buttonStyle(InkButtonStyle(compact: true))
                            .disabled(model.busyTurn == turn.id)
                        Button("Annuler") { appealing = false }.buttonStyle(QuietButtonStyle(compact: true))
                    }
                } else {
                    Button("Faire appel auprès de la firme de l'auteur") { appealing = true }
                        .buttonStyle(LinkButtonStyle(font: RelaisType.caption, tone: RelaisColor.inkSecondary))
                }
            }
        }
        .task(id: turn.contest) {
            while !Task.isCancelled && turn.contest != nil && turn.decision == nil {
                await model.refreshStatus(turn)
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

// MARK: Author space: questions sent to me, contests my firm decides

struct ExpertInboxSection: View {
    @Environment(AppModel.self) private var model
    @State private var items: [ExpertInboxItem] = []
    @State private var contests: [ContestToDecide] = []
    @State private var prices: [String: String] = [:]
    @State private var notes: [String: String] = [:]
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !items.isEmpty {
                Text("Questions reçues").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.question).font(RelaisType.body).foregroundStyle(RelaisColor.ink)
                        Text("Un collègue de \(Format.firm(item.requesterFirm)). Prix indicatif : \(Format.euros(item.suggestedPriceEur)).")
                            .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                        TextField("Votre message (créneau, délai…)", text: note(item.askId))
                            .textFieldStyle(.roundedBorder)
                        HStack(spacing: 8) {
                            TextField("Devis en €", text: price(item.askId))
                                .textFieldStyle(.roundedBorder).frame(width: 110)
                            Button("Proposer ce devis") { Task { await reply(item, accept: true) } }
                                .buttonStyle(InkButtonStyle(compact: true))
                            Button("Décliner") { Task { await reply(item, accept: false) } }
                                .buttonStyle(QuietButtonStyle(compact: true))
                        }
                    }
                    .padding(14).card()
                }
            }
            if !contests.isEmpty {
                Text("Contestations à trancher").font(RelaisType.title).foregroundStyle(RelaisColor.ink)
                ForEach(contests) { c in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(c.question).font(RelaisType.body).foregroundStyle(RelaisColor.ink)
                        ForEach(Array((c.contests ?? []).enumerated()), id: \.offset) { _, line in
                            Text("Motif : \(ContestGround(rawValue: line.ground ?? "other")?.label ?? "autre")" + ((line.detail ?? "").isEmpty ? "" : ". « \(line.detail!) »"))
                                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary)
                        }
                        if let a = c.appeal { Text("Appel : « \(a) »").font(RelaisType.caption).foregroundStyle(RelaisColor.inkSecondary) }
                        TextField("Note pour le demandeur", text: note(c.askId)).textFieldStyle(.roundedBorder)
                        HStack(spacing: 8) {
                            Button("Rembourser \(Format.euros(c.paidEur ?? 0))") { Task { await decide(c, accept: true) } }
                                .buttonStyle(InkButtonStyle(compact: true))
                            Button("Maintenir") { Task { await decide(c, accept: false) } }
                                .buttonStyle(QuietButtonStyle(compact: true))
                        }
                    }
                    .padding(14).card()
                }
            }
            if let failure { Text(failure).font(RelaisType.caption).foregroundStyle(RelaisColor.danger) }
        }
        .task(id: model.authorId) {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func price(_ key: String) -> Binding<String> {
        Binding(get: { prices[key] ?? "" }, set: { prices[key] = $0 })
    }
    private func note(_ key: String) -> Binding<String> {
        Binding(get: { notes[key] ?? "" }, set: { notes[key] = $0 })
    }

    private func load() async {
        items = (try? await model.api.inbox(as: model.authorId)) ?? []
        contests = ((try? await model.api.contests(as: model.authorId)) ?? []).filter { c in
            !(c.contests ?? []).isEmpty
        }
    }

    private func reply(_ item: ExpertInboxItem, accept: Bool) async {
        let price = Double((prices[item.askId] ?? "").replacingOccurrences(of: ",", with: ".").filter { "0123456789.".contains($0) })
        do {
            _ = try await model.api.reply(item.askId, as: model.authorId, accept: accept,
                                          priceEur: accept ? (price ?? item.suggestedPriceEur) : nil,
                                          message: notes[item.askId] ?? "")
            failure = nil
            model.show(accept ? "Devis envoyé" : "Question déclinée")
        } catch { failure = AppModel.french(error) }
        await load()
    }

    private func decide(_ c: ContestToDecide, accept: Bool) async {
        do {
            _ = try await model.api.decide(c.askId, as: model.authorId, accept: accept, note: notes[c.askId] ?? "")
            failure = nil
            model.show(accept ? "Remboursement décidé" : "Décision envoyée")
        } catch { failure = AppModel.french(error) }
        await load()
    }
}

/// A new e-mail to one plain work address. The address comes from a memo, so anything that is not a single
/// address (a second recipient, headers such as `?body=` or `&cc=`, encoded characters) gives no link at all.
func mailto(_ email: String, subject: String? = nil) -> URL? {
    guard email.range(of: #"^[A-Za-z0-9._+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    else { return nil }
    var c = URLComponents()
    c.scheme = "mailto"
    c.path = email
    if let subject { c.queryItems = [URLQueryItem(name: "subject", value: subject)] }
    return c.url
}
