import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show(controller: AppController, tab: SettingsTab? = nil, displayID: CGDirectDisplayID? = nil) {
        if let tab {
            controller.selectedSettingsTab = tab
        }
        if let displayID {
            controller.selectedDisplayIDForSettings = displayID
        }

        let window = self.window ?? createWindow(controller: controller)
        self.window = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func createWindow(controller: AppController) -> NSWindow {
        let contentView = SettingsView(controller: controller)
        let hosting = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "MacDisplay"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbar = NSToolbar(identifier: "MacDisplaySettingsToolbar")
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.setContentSize(NSSize(width: 800, height: 600))
        window.minSize = NSSize(width: 700, height: 500)
        window.center()
        window.isReleasedWhenClosed = false
        return window
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller?.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdown()
    }
}

@main
struct MacDisplayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var controller = AppController()
    private let settingsWindowController = SettingsWindowController()

    init() {}

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(
                controller: controller,
                openSettings: { tab, displayID in
                    settingsWindowController.show(controller: controller, tab: tab, displayID: displayID)
                }
            )
            .onAppear {
                appDelegate.controller = controller
                controller.start()
            }
        } label: {
            Label("MacDisplay", systemImage: controller.displays.filter { !$0.isVirtual && $0.isEnabled }.count > 1 ? "display.2" : "display")
        }
        .menuBarExtraStyle(.window)
    }
}
