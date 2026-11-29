import SwiftUI

@main
struct RelaisApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Relais") {
            RootView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 620)
                .tint(RelaisColor.accent)
                .preferredColorScheme(model.colorScheme)
                .task { await model.refreshHealth() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nouvelle question") { model.newConversation() }.keyboardShortcut("n")
                Button("Proposer un mémo…") { model.pickMemoFile() }.keyboardShortcut("o")
            }
            CommandGroup(before: .sidebar) {
                Button(model.sidebarVisible ? "Masquer la barre latérale" : "Afficher la barre latérale") {
                    model.toggleSidebar()
                }
                .keyboardShortcut("s", modifiers: [.command, .control])
            }
        }

        Window("Mes mémos", id: "dashboard") {
            DashboardView()
                .environment(model)
                .tint(RelaisColor.accent)
                .preferredColorScheme(model.colorScheme)
        }
        .defaultSize(width: 560, height: 640)
        .keyboardShortcut("m", modifiers: [.command, .shift])

        Settings {
            SettingsView()
                .environment(model)
                .tint(RelaisColor.accent)
                .preferredColorScheme(model.colorScheme)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var dropping = false

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            if model.sidebarVisible {
                Sidebar()
                    .transition(.move(edge: .leading).combined(with: .opacity))
                Hairline(vertical: true)
            }
            DetailView()
        }
        .background(RelaisColor.canvas)
        .ignoresSafeArea()
        .overlay { if dropping { DropOverlay() } }
        .overlay(alignment: .top) { ToastView() }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.dropped(url)
            return true
        } isTargeted: { on in
            withAnimation(RelaisMotion.pick(on ? RelaisMotion.standard : RelaisMotion.fast, reduce: reduce)) {
                dropping = on
            }
        }
        .sheet(item: $model.memoTarget) { MemoSheet(target: $0) }
        .sheet(item: Binding(get: { model.auditAskId.map(AuditTarget.init) },
                             set: { model.auditAskId = $0?.id })) { AuditSheet(askId: $0.id) }
        .sheet(item: $model.draft) { ContributeSheet(draft: $0) }
        .sheet(isPresented: $model.showWelcome) { WelcomeSheet() }
        .sensoryFeedback(.levelChange, trigger: model.draft?.id)
        .background(WindowConfigurator())
    }
}

private struct AuditTarget: Identifiable { let id: String }

/// Black window background behind everything (no grey flash on resize), title hidden.
private struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.backgroundColor = NSColor(RelaisColor.canvas)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = false
            // An empty unified toolbar makes the title bar 52 pt tall, so the traffic lights sit centred in
            // the same strip as the sidebar toggle. It has no items and draws nothing.
            if window.toolbar == nil {
                let toolbar = NSToolbar(identifier: "relais.chrome")
                toolbar.allowsUserCustomization = false
                window.toolbar = toolbar
            }
            window.toolbarStyle = .unified
            // `defaults write com.relais.mac captureSize 1440x900`: a fixed window size for screen captures.
            if let size = UserDefaults.standard.string(forKey: "captureSize")?.split(separator: "x").compactMap({ Double($0) }),
               size.count == 2 {
                // Right under the menu bar; the window may run behind the Dock (setFrame is not clamped).
                let top = window.screen?.visibleFrame.maxY ?? 900
                let mid = window.screen?.frame.midX ?? 720
                let frame = NSRect(x: mid - size[0] / 2, y: top - size[1], width: size[0], height: size[1])
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { window.setFrame(frame, display: true) }
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
