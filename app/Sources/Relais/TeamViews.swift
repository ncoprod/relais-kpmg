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
                LabeledContent("Place", value: inv.seatLabel)
                LabeledContent("Réseau", value: URL(string: inv.url)?.host() ?? inv.url)
                LabeledContent("État") {
                    Text(model.health != nil ? "Connecté" : (model.serverDown ? "Injoignable" : "Vérification"))
                        .foregroundStyle(model.health != nil ? RelaisColor.success : RelaisColor.inkTertiary)
                }
                Button("Quitter le réseau de test", role: .destructive) { model.join(nil) }
            } else {
                TextField("Code d'invitation", text: $code, prompt: Text("relais1.…"))
                    .font(RelaisType.mono)
                    .onSubmit(join)
                if wrong {
                    Text("Ce code n'est pas valide. Collez la ligne reçue en entier.")
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.danger)
                }
                Button("Rejoindre", action: join).disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Réseau de test KPMG")
        } footer: {
            Text("Le code donne l'adresse de votre place sur le réseau de test et sa clé d'accès. La clé reste dans le "
                + "trousseau de ce Mac.")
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
            Picker("Abonnement", selection: $model.subscription) {
                ForEach(ModelSubscription.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            switch model.subscription {
            case .claude:
                if model.hasClaudeToken {
                    LabeledContent("Jeton Claude") {
                        Text("Enregistré dans le trousseau").foregroundStyle(RelaisColor.success)
                    }
                    Button("Supprimer le jeton", role: .destructive) { model.setClaudeToken(nil) }
                } else {
                    SecureField("Jeton Claude", text: $token, prompt: Text("sk-ant-oat01-…"))
                        .onSubmit(saveToken)
                    Button("Enregistrer", action: saveToken)
                        .disabled(!token.trimmingCharacters(in: .whitespaces).hasPrefix("sk-ant-"))
                    Text("Dans le Terminal : « claude setup-token » (Claude Code installé, compte Claude Pro ou Max), "
                        + "puis collez le jeton affiché.")
                        .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                }
            case .codex:
                LabeledContent("Connexion Codex") {
                    Text(codexState).foregroundStyle(codexState == "Prête" ? RelaisColor.success : RelaisColor.caution)
                }
                Text("Relais utilise la connexion de Codex sur ce Mac (« codex login » avec votre compte ChatGPT). "
                    + "Seul le jeton d'accès est envoyé, jamais le jeton de renouvellement.")
                    .font(RelaisType.caption).foregroundStyle(RelaisColor.inkTertiary)
                Button("Vérifier") { checkCodex() }
            }
        } header: {
            Text("Modèle : votre abonnement")
        } footer: {
            Text("Vos questions tournent uniquement sur votre abonnement, jamais sur celui de quelqu'un d'autre. Il est "
                + "scellé sur ce Mac pour le seul fournisseur de modèle du réseau : ni le serveur, ni le routeur, ni le "
                + "moteur ne peuvent le lire. Sans abonnement, aucune question n'est lancée.")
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
            codexState = "Prête"
        } catch {
            codexState = FileManager.default.fileExists(atPath: ModelSubscription.codexFile.path) ? "Expirée" : "Absente"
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
                Text("Bienvenue sur Relais").font(RelaisType.head(26, .semibold)).tracking(-0.4)
                Text("Pour tester sur le réseau KPMG de démonstration : collez votre code d'invitation, puis "
                    + "connectez votre propre abonnement Claude ou ChatGPT.")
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
                Button(ready ? "Commencer" : "Plus tard") { dismiss() }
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
