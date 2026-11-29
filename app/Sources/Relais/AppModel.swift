import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers
import SwiftUI

struct Country: Codable, Hashable, Identifiable {
    let iso: String
    let name: String
    var id: String { iso }
    /// Country name in French ("Allemagne"), from the system, no table to maintain.
    var label: String { Format.country(iso) }
}

/// What the memo sheet shows: a memo, opened from a given question (the server decides what is unlocked).
extension AppModel {
    /// A memo paid for on this Mac: kept with the answer that released it, so it opens without asking the network.
    func paidMemo(_ id: String, askId: String?) -> Memo? {
        guard let askId else { return nil }  // only for the question that paid for it
        return conversations.lazy.flatMap(\.turns).filter { $0.result?.askId == askId }
            .compactMap { $0.validation?.documents?.first { $0.id == id } }.first
    }
}

struct MemoTarget: Identifiable, Hashable {
    let memoId: String
    let askId: String?
    var id: String { memoId + (askId ?? "") }
}

/// A file dropped on the window, waiting for its author to fill in the contribution sheet.
struct Draft: Identifiable {
    let id = UUID()
    let filename: String
    let text: String
}

/// UI state. It calls the server and remembers what this Mac asked; it decides nothing.
@MainActor
@Observable
final class AppModel {
    var serverURL: String { didSet { save("serverURL", serverURL) } }
    /// The KPMG test network (TeamAccess.swift): where this teammate's bridge is; its access key is in the Keychain.
    var invitation: Invitation?
    /// The teammate's own model subscription, sealed into each question.
    var subscription: ModelSubscription { didSet { save("modelSubscription", subscription.rawValue) } }
    /// Whether a Claude token is in the Keychain (the token itself is never kept in memory here).
    var hasClaudeToken = false
    private var serverOverride = false
    /// The welcome sheet: a teammate's first launch (no local server, no invitation yet), once per launch.
    var showWelcome = false
    private var welcomed = false
    var requesterId: String { didSet { save("requesterId", requesterId) } }
    var firmIso: String { didSet { save("firmIso", firmIso) } }
    var authorId: String { didSet { save("authorId", authorId) } }
    var authorName: String { didSet { save("authorName", authorName) } }
    /// "dark" (default, the reference), "light" or "system".
    var appearance: String { didSet { save("appearance", appearance) } }
    /// Client-matter code the last answer was re-invoiced to, offered again next time.
    var lastMatter: String { didSet { save("lastMatter", lastMatter) } }
    var sidebarVisible = true

    var conversations: [Conversation] = [] { didSet { persist() } }
    var selectedId: Conversation.ID?
    var jurisdiction: String?  // nil = the server finds the country
    var health: Health?
    var serverDown = false
    var toast: String?
    var memoTarget: MemoTarget?
    var auditAskId: String?
    var draft: Draft?
    var busyTurn: Turn.ID?  // a validation or expert request in flight
    /// The composer's text, kept here so a preview can put its question back to be refined.
    var composerDraft = ""
    /// Shown above the composer while a question is being refined: what the engine needs to be sure.
    var composerHint: String?
    /// Bumped to move the keyboard focus to the composer.
    var composerFocus = 0
    private var asking: Task<Void, Never>?
    let countries: [Country]
    var launchCitation: Int?
    /// `--report open` opens the PDF report of the first answer shown; `--report /path.pdf` also writes it there.
    var launchReport: String?
    private var demo = Demo()
    private let storeURL: URL

    /// Switches read at launch, for demos and screenshots (see README).
    private struct Demo {
        var validate = false
        var refund: String?
    }

    init() {
        let d = UserDefaults.standard
        let env = ProcessInfo.processInfo.environment
        // `--server URL` or RELAIS_SERVER points this run elsewhere without changing the saved address.
        serverURL = Self.arg("--server") ?? env["RELAIS_SERVER"] ?? d.string(forKey: "serverURL") ?? "http://127.0.0.1:8000"
        serverOverride = Self.arg("--server") != nil || env["RELAIS_SERVER"] != nil
        if let raw = d.data(forKey: "invitation"), var inv = try? JSONDecoder().decode(Invitation.self, from: raw),
           let key = Keychain.get("access-key") {
            inv.key = key
            invitation = inv
        }
        subscription = ModelSubscription(rawValue: d.string(forKey: "modelSubscription") ?? "") ?? .claude
        hasClaudeToken = Keychain.get("claude-token") != nil
        requesterId = d.string(forKey: "requesterId") ?? "u-fr-demo"
        firmIso = d.string(forKey: "firmIso") ?? "FR"
        authorId = d.string(forKey: "authorId") ?? "a-fr-01"
        authorName = d.string(forKey: "authorName") ?? "Camille Martin"
        appearance = Self.arg("--theme") ?? d.string(forKey: "appearance") ?? "dark"
        lastMatter = Self.arg("--validate") ?? Self.arg("--matter") ?? d.string(forKey: "lastMatter") ?? ""
        // `--store file.json` or RELAIS_STORE keeps a demo's conversations apart from the real ones.
        storeURL = (Self.arg("--store") ?? env["RELAIS_STORE"]).map { URL(filePath: $0) } ?? Self.defaultStoreURL
        countries = Self.loadCountries()
        conversations = (try? JSONDecoder().decode([Conversation].self, from: Data(contentsOf: storeURL))) ?? []
        // Clear turns that were still waiting when the app quit.
        for c in conversations.indices {
            for t in conversations[c].turns.indices where conversations[c].turns[t].waiting {
                conversations[c].turns[t].failure = "Question interrompue."
            }
        }
        launchArguments()
    }

    var api: RelaisAPI {
        if let inv = invitation, !serverOverride, let url = URL(string: inv.url) {
            return RelaisAPI(baseURL: url, headers: ["X-Relais-Access": inv.key])
        }
        return RelaisAPI(baseURL: URL(string: serverURL) ?? URL(string: "http://127.0.0.1:8000")!)
    }

    /// The test network: joins with an invitation code (nil: leaves it, back to the local server).
    @discardableResult
    func join(_ code: String?) -> Bool {
        guard let code else {
            invitation = nil
            Keychain.set("access-key", nil)
            UserDefaults.standard.removeObject(forKey: "invitation")
            Task { await refreshHealth() }
            return true
        }
        guard let inv = Invitation.parse(code) else { return false }
        Keychain.set("access-key", inv.key)
        var stored = inv
        stored.key = ""
        UserDefaults.standard.set(try? JSONEncoder().encode(stored), forKey: "invitation")
        invitation = inv
        Task { await refreshHealth() }
        return true
    }

    func setClaudeToken(_ token: String?) {
        let t = token?.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.set("claude-token", t)
        hasClaudeToken = !(t ?? "").isEmpty
    }

    /// The sealed subscription for one question on the test network (nil on a local server).
    private func modelCredential() throws -> String? {
        guard let inv = invitation, !serverOverride else { return nil }
        return try subscription.sealed(for: inv)
    }
    var selected: Conversation? { conversations.first { $0.id == selectedId } }
    var isAsking: Bool { asking != nil }

    var colorScheme: ColorScheme? {
        switch appearance { case "light": .light; case "system": nil; default: .dark }
    }

    /// Level 2 list price, as last quoted by the server on a level 2 answer (3 000 € until one is seen).
    var n2Price: Double {
        let results = conversations.lazy.flatMap(\.turns).compactMap(\.result)
        return results.compactMap(\.n2PriceEur).first ?? results.first { !$0.isLevel1 }?.priceEur ?? 3000
    }

    /// What talking to the author costs now: the level 2 price minus what this question already re-invoiced.
    func escalationPrice(_ turn: Turn) -> Double { max(n2Price - turn.paidEur, 0) }

    // MARK: Conversation

    func send(_ question: String) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, asking == nil else { return }
        if selected == nil {
            let c = Conversation(title: question, createdAt: .now, turns: [])
            conversations.insert(c, at: 0)
            selectedId = c.id
        }
        let turn = Turn(question: question, askedAt: .now)
        guard let cid = selectedId else { return }
        update(cid) { $0.turns.append(turn) }
        let progressId = UUID().uuidString
        let body = AskRequest(question: question, jurisdiction: jurisdiction,
                              requester: .init(id: requesterId, firmIso: firmIso), progressId: progressId)
        let api = self.api
        let credential: String?
        do { credential = try modelCredential() } catch {
            updateTurn(cid, turn.id) {
                $0.failure = error.localizedDescription
                $0.needsSubscription = error is ModelSubscription.Missing
            }
            return
        }
        // while a question runs, App Nap must not slow the progress polling (the window may sit behind another one)
        let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical],
                                                             reason: "Relais question")
        asking = Task {
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let poll = Task {  // the engine's steps, while it works
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(600))
                    if let steps = try? await api.progress(progressId), !steps.isEmpty {
                        updateTurn(cid, turn.id) { $0.steps = steps }
                    }
                }
            }
            defer { poll.cancel() }
            do {
                let r = try await api.ask(body, model: credential)
                poll.cancel()
                let steps = try? await api.progress(progressId)
                updateTurn(cid, turn.id) {
                    if let steps, !steps.isEmpty { $0.steps = steps }
                    $0.result = r
                    $0.answeredAt = .now
                }
                serverDown = false
                AccessibilityNotification.Announcement(
                    r.isLevel1 ? "Un mémo répond à votre question. \(Format.euros(r.priceEur)) pour afficher la réponse."
                               : "Aucune réponse automatique, un expert est proposé").post()
                if r.isLevel1, demo.validate, !lastMatter.isEmpty, let t = turnNow(cid, turn.id) {
                    demo.validate = false
                    await validate(t, matter: lastMatter)
                    if let reason = demo.refund, let t = turnNow(cid, turn.id) {
                        demo.refund = nil
                        _ = await refund(t, reason: reason)
                    }
                }
            } catch is CancellationError {
                updateTurn(cid, turn.id) { $0.failure = "Question arrêtée." }
            } catch let e as URLError where e.code == .cancelled {
                updateTurn(cid, turn.id) { $0.failure = "Question arrêtée." }
            } catch let e as URLError {
                serverDown = true
                updateTurn(cid, turn.id) { $0.failure = "Le serveur Relais ne répond pas." }
            } catch let e as RelaisAPI.ServerError where e.status == 424 || e.status == 428 {
                // 424: the provider refused the requester's subscription; 428: none was sent
                updateTurn(cid, turn.id) {
                    $0.failure = e.localizedDescription
                    $0.needsSubscription = true
                }
            } catch {
                updateTurn(cid, turn.id) { $0.failure = error.localizedDescription }
            }
            asking = nil
        }
    }

    func stop() { asking?.cancel() }

    func retry(_ turn: Turn) {
        guard let cid = selectedId else { return }
        update(cid) { $0.turns.removeAll { $0.id == turn.id } }
        send(turn.question)
    }

    /// The requester says whether the memos found fit their situation, before anything is paid.
    func confirm(_ turn: Turn, _ yes: Bool) {
        guard let cid = selectedId else { return }
        updateTurn(cid, turn.id) { $0.confirmed = yes }
    }

    /// "Préciser ma question": the question goes back to the composer, editable, with what would make the match sure.
    /// A new question costs nothing until it is paid.
    func refine(_ turn: Turn, hint: String?) {
        composerDraft = turn.question
        composerHint = hint
        composerFocus += 1
    }

    /// Releases the answer: the server re-invoices the author's firm on `matter` and returns the text.
    func validate(_ turn: Turn, matter: String, countries: [String]? = nil) async {
        let matter = matter.trimmingCharacters(in: .whitespaces)
        guard let cid = selectedId, let askId = turn.result?.askId, !matter.isEmpty else { return }
        await busy(turn) {
            let v = try await api.validate(askId, matter: matter, countries: countries)
            lastMatter = matter
            updateTurn(cid, turn.id) {
                $0.validation = v
                $0.matter = matter
                $0.validatedAt = .now
            }
            AccessibilityNotification.Announcement("Réponse affichée").post()
        }
    }

    /// Contests a paid answer on a fixed ground (within 7 days). Returns true once the server decided or queued it.
    func refund(_ turn: Turn, reason: String, ground: ContestGround = .other) async -> Bool {
        guard let cid = selectedId, let askId = turn.result?.askId else { return false }
        var done = false
        await busy(turn) {
            let r = try await api.refund(askId, reason: reason, ground: ground.rawValue)
            let outcome = r.accepted == true ? "Contestation acceptée : refacturation annulée."
                : r.pending == true ? "Contestation transmise : la firme de l'auteur décide."
                : "Contestation refusée" + (r.why.map { " (\($0))." } ?? ".")
            updateTurn(cid, turn.id) {
                $0.refunds = r.refunds
                $0.refundReason = reason
                $0.contest = r.refunds.isEmpty ? outcome : nil
            }
            done = true
            AccessibilityNotification.Announcement(outcome).post()
        }
        return done
    }

    func escalate(_ turn: Turn, expert: String?) async {
        guard let cid = selectedId, let askId = turn.result?.askId else { return }
        await busy(turn) {
            let req = try await api.escalate(askId, expertAuthorId: expert)
            updateTurn(cid, turn.id) { $0.expert = req }
        }
    }

    /// The expert's reply and the author's firm's decision, asked again while something is pending.
    func refreshStatus(_ turn: Turn) async {
        guard let cid = selectedId, let askId = turn.result?.askId else { return }
        guard let events = try? await api.status(askId) else { return }
        if events != turn.status { updateTurn(cid, turn.id) { $0.status = events } }
    }

    /// Accepts the expert's quote: the expert's firm is re-invoiced on `matter`.
    func engage(_ turn: Turn, matter: String) async {
        let matter = matter.trimmingCharacters(in: .whitespaces)
        guard let cid = selectedId, let askId = turn.result?.askId, !matter.isEmpty else { return }
        await busy(turn) {
            let r = try await api.engage(askId, matter: matter)
            lastMatter = matter
            updateTurn(cid, turn.id) { $0.engaged = r.payments; $0.matter = matter }
            AccessibilityNotification.Announcement("Devis accepté").post()
        }
    }

    /// Asks a reviewer of the author's firm to look again at a refused contest (once).
    func appeal(_ turn: Turn, detail: String) async {
        guard let cid = selectedId, let askId = turn.result?.askId else { return }
        await busy(turn) {
            _ = try await api.appeal(askId, detail: detail)
            updateTurn(cid, turn.id) { $0.appealed = true; $0.contest = "Appel transmis : un relecteur de la firme de l'auteur décide." }
        }
    }

    func newConversation() { selectedId = nil }

    func toggleSidebar() {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(RelaisMotion.pick(RelaisMotion.slow, reduce: reduce)) { sidebarVisible.toggle() }
    }

    /// A file chosen with the composer's "+" button: same path as a drop.
    func pickMemoFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .plainText, .rtf, .init(filenameExtension: "docx"),
                                     .init(filenameExtension: "md")].compactMap { $0 }
        panel.prompt = "Proposer ce mémo"
        if panel.runModal() == .OK, let url = panel.url { dropped(url) }
    }

    func rename(_ id: Conversation.ID, _ title: String) {
        let t = title.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { update(id) { $0.title = t } }
    }

    func delete(_ id: Conversation.ID) {
        conversations.removeAll { $0.id == id }
        if selectedId == id { selectedId = nil }
    }

    // MARK: Contribution (drag and drop)

    func dropped(_ url: URL) {
        do {
            draft = Draft(filename: url.lastPathComponent, text: try TextExtract.text(of: url))
        } catch {
            show(error.localizedDescription)
        }
    }

    /// Returns an error to show in the sheet, or nil once the memo is published.
    func publish(_ draft: Draft, mode: String, validUntil: Date, service: String) async -> String? {
        let body = Contribution(
            text: draft.text, filename: draft.filename, firmIso: firmIso,
            author: .init(id: authorId, name: authorName, service: service.isEmpty ? nil : service),
            mode: mode, validUntil: validUntil.formatted(.iso8601.year().month().day()))
        do {
            _ = try await api.contribute(body)
            self.draft = nil
            show("Mémo publié")
            await refreshHealth()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: Server state

    func refreshHealth() async {
        let wasDown = serverDown
        do {
            health = try await api.health()
            serverDown = false
            if wasDown { show("Serveur de nouveau joignable") }
        } catch {
            health = nil
            serverDown = true
            if invitation == nil, !serverOverride, !welcomed, !demoLaunch {
                showWelcome = true  // nothing to talk to yet: a teammate's first launch
            }
        }
        welcomed = true
    }

    /// Launched for a demo or a capture (`--server`, `--validate`, `--report`…): no welcome sheet.
    private var demoLaunch: Bool { CommandLine.arguments.count > 1 }

    func show(_ message: String) {
        toast = message
        AccessibilityNotification.Announcement(message).post()
    }

    // MARK: Private

    private func busy(_ turn: Turn, _ work: () async throws -> Void) async {
        busyTurn = turn.id
        defer { busyTurn = nil }
        do { try await work() } catch { show(Self.french(error)) }
    }

    private func update(_ id: Conversation.ID, _ change: (inout Conversation) -> Void) {
        guard let i = conversations.firstIndex(where: { $0.id == id }) else { return }
        change(&conversations[i])
    }

    private func updateTurn(_ cid: Conversation.ID, _ tid: Turn.ID, _ change: (inout Turn) -> Void) {
        update(cid) { c in
            if let j = c.turns.firstIndex(where: { $0.id == tid }) { change(&c.turns[j]) }
        }
    }

    private func turnNow(_ cid: Conversation.ID, _ tid: Turn.ID) -> Turn? {
        conversations.first { $0.id == cid }?.turns.first { $0.id == tid }
    }

    /// The server words its refusals in English; the known ones are said in French here.
    static func french(_ error: Error) -> String {
        let text = error.localizedDescription
        if text.contains("days after payment") { return "L'annulation n'est possible que 7 jours après l'affichage." }
        if text.contains("already refunded") { return "Cette refacturation est déjà annulée." }
        if text.contains("already validated") { return "Cette réponse est déjà affichée." }
        if text.contains("nothing was paid") { return "Rien n'a été refacturé pour cette question." }
        if error is URLError { return "Le serveur Relais ne répond pas." }
        return text
    }

    private static var defaultStoreURL: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "Relais", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "conversations.json")
    }

    private func persist() { try? JSONEncoder().encode(conversations).write(to: storeURL, options: .atomic) }
    private func save(_ key: String, _ value: String) { UserDefaults.standard.set(value, forKey: key) }

    private static func arg(_ flag: String) -> String? {
        let args = CommandLine.arguments
        return args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }

    /// Demo and screenshot switches: `--ask "question"`, `--open last`, `--cite 1`, `--drop file.md`,
    /// `--validate CODE` (show the answer, re-invoiced on that matter), `--refund "reason"` (then cancel it),
    /// `--report open|file.pdf` (open the answer's PDF report, and write it to that file).
    /// Every switch takes a value: a bare word would be read by AppKit as a file to open.
    private func launchArguments() {
        let value = Self.arg
        demo.validate = value("--validate") != nil
        demo.refund = value("--refund")
        if value("--open") == "last" { selectedId = conversations.first?.id }
        if let n = value("--cite").flatMap(Int.init) { launchCitation = n }
        launchReport = value("--report")
        if let q = value("--ask") { Task { @MainActor in self.newConversation(); self.send(q) } }
        if let f = value("--drop") { Task { @MainActor in self.dropped(URL(filePath: f)) } }
    }

    /// Resources/countries.json, copied into the app bundle by scripts/bundle.sh.
    private static func loadCountries() -> [Country] {
        struct File: Decodable { let countries: [Country] }
        var candidates = [Bundle.main.url(forResource: "countries", withExtension: "json")]
        #if DEBUG  // `swift run` from the package, without a bundle
        candidates.append(URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../Resources/countries.json").standardized)
        #endif
        for case let url? in candidates {
            if let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(File.self, from: data) {
                return file.countries.sorted { $0.label.localizedCompare($1.label) == .orderedAscending }
            }
        }
        return [Country(iso: "FR", name: "France"), Country(iso: "DE", name: "Germany")]
    }
}

/// Server reasons for a level 2 answer, in plain French. The server decides; this only words it.
func humanReason(_ r: String) -> String {
    if r.contains("contact only") || r.contains("contact_only") {
        return "L'auteur du mémo le plus proche a choisi la mise en relation seule."
    }
    if r.contains("expired") { return "Le mémo le plus proche a expiré. Son auteur doit le confirmer." }
    return "Aucun mémo ne répond à cette question par une citation exacte."
}
