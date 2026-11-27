import AppKit
import ColimaDesktopCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct ColimaDesktopApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup("Colima Desktop", id: "main") {
            MainWindowView(store: store)
                .frame(minWidth: 980, minHeight: 620)
                .onAppear {
                    store.startMonitoring()
                }
        }
        .defaultSize(width: 1240, height: 780)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Machine…") {
                    store.selectedSection = .machines
                    store.showingNewMachineSheet = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Run Container…") {
                    store.selectedSection = .containers
                    store.showingRunCustomContainerSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandGroup(after: .sidebar) {
                Divider()
                Button("Refresh Now") {
                    Task { await store.refreshAll() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()
                Button("Containers") { store.selectedSection = .containers }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Images") { store.selectedSection = .images }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Volumes") { store.selectedSection = .volumes }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Networks") { store.selectedSection = .networks }
                    .keyboardShortcut("4", modifiers: .command)
                Button("Machines") { store.selectedSection = .machines }
                    .keyboardShortcut("5", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarContentView(store: store)
        } label: {
            Image(systemName: store.isActiveProfileRunning ? "shippingbox.circle.fill" : "shippingbox.circle")
        }
        .menuBarExtraStyle(.window)
    }
}
