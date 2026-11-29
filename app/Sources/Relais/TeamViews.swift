import SwiftUI

// Joining the KPMG test network and connecting one's own model subscription (TeamAccess.swift), in Settings and in
// the welcome sheet a teammate sees at first launch.

/// The invitation: paste the code received, or leave the network.
struct InvitationSection: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var wrong = false

    var body: some View {
        Section {
            if let inv = model.invitation {
                LabeledContent("Seat", value: inv.seatLabel)
                LabeledContent("Network", value: URL(string: inv.url)?.host() ?? inv.url)
                LabeledContent("Status") {
                    Text(model.health != nil ? "Connected" : (model.serverDown ? "Unreachable" : "Checking…"))
                        .foregroundStyle(model.health != nil ? RelaisColor.success : RelaisColor.inkTertiary)
                }
                Button("Leave the test network", role: .destructive) { model.join(nil) }
            } else {
                TextField("Invitation code", text: $code, prompt: Text("relais1.…"))
                    .font(RelaisType.mono)
                    .onSubmit(join)
                if wrong {
                    Text("This code is not valid. Paste the full line you received.")
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.danger)
                }
                Button("Join", action: join).disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("KPMG test network")
        } footer: {
            Text("The code holds the address of your seat on the test network and its access key. The key stays in this "
                + "Mac's Keychain.")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
        }
    }

    private func join() {
        wrong = !model.join(code)
        if !wrong { code = "" }
    }
}

/// The teammate's own subscription: Claude (a long-lived token) or ChatGPT/Codex (the Codex app's sign-in).
struct SubscriptionSection: View {
    @Environment(AppModel.self) private var model
    @State private var token = ""
    @State private var codexState = ""

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("Subscription", selection: $model.subscription) {
                ForEach(ModelSubscription.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            switch model.subscription {
            case .claude:
                if model.hasClaudeToken {
                    LabeledContent("Claude token") {
                        Text("Saved in the Keychain").foregroundStyle(RelaisColor.success)
                    }
                    Button("Remove token", role: .destructive) { model.setClaudeToken(nil) }
                } else {
                    SecureField("Claude token", text: $token, prompt: Text("sk-ant-oat01-…"))
                        .onSubmit(saveToken)
                    Button("Save", action: saveToken)
                        .disabled(!token.trimmingCharacters(in: .whitespaces).hasPrefix("sk-ant-"))
                    Text("In Terminal, run “claude setup-token” (requires Claude Code and a Claude Pro or Max account), "
                        + "then paste the token it shows.")
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                }
            case .codex:
                LabeledContent("Codex sign-in") {
                    Text(codexState).foregroundStyle(codexState == "Ready" ? RelaisColor.success : RelaisColor.caution)
                }
                Text("Relais uses the Codex sign-in on this Mac (“codex login” with your ChatGPT account). "
                    + "Only the access token is sent, never the refresh token.")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                Button("Check") { checkCodex() }
            }
        } header: {
            Text("Model: your subscription")
        } footer: {
            Text("Your questions run only on your own subscription, never on anyone else's. It is sealed on this Mac for "
                + "the network's model provider alone: neither the server, the router nor the engine can read it. "
                + "Without a subscription, no question is run.")
                .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
        }
        .onAppear(perform: checkCodex)
        .onChange(of: model.subscription) { checkCodex() }
    }

    private func saveToken() {
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("sk-ant-") else { return }
        model.setClaudeToken(t)
        token = ""
    }

    private func checkCodex() {
        do {
            _ = try ModelSubscription.codexAccess()
            codexState = "Ready"
        } catch {
            codexState = FileManager.default.fileExists(atPath: ModelSubscription.codexFile.path) ? "Expired" : "Not found"
        }
    }
}

/// First launch of a teammate: no local server and no invitation yet.
struct WelcomeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                RelaisMark(size: 34)
                Text("Welcome to Relais").font(RelaisType.head(26, .semibold)).tracking(-0.4)
                Text("To try Relais on the KPMG demo network, paste your invitation code, then "
                    + "connect your own Claude or ChatGPT subscription.")
                    .font(RelaisType.body).foregroundStyle(RelaisColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding([.horizontal, .top], 28)
            .padding(.bottom, 8)
            Form {
                InvitationSection()
                SubscriptionSection()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            HStack {
                Spacer()
                Button(ready ? "Get started" : "Later") { dismiss() }
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 24)
        }
        .frame(width: 520, height: 640)
        .background(RelaisColor.sheet)
    }

    private var ready: Bool {
        model.invitation != nil && (model.subscription == .codex || model.hasClaudeToken)
    }
}
