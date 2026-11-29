import SwiftUI

@main
struct SayItFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
        } label: {
            MenuBarIconLabel()
        }
        .menuBarExtraStyle(.window)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    DashboardWindowController.shared.present(section: .dictation)
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

private struct MenuBarIconLabel: View {
    var body: some View {
        Image(nsImage: MenuBarIconRenderer.templateIcon)
            .frame(width: 18, height: 18)
            .accessibilityLabel("SayItFlow")
    }
}

