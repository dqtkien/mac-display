import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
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

        for other in NSApp.windows where other !== window && other.isVisible && other.className.contains("MenuBarExtra") {
            other.orderOut(nil)
        }

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        closing.contentViewController = nil
        closing.delegate = nil
        window = nil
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
        window.delegate = self
        return window
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }
}

@main
struct MacDisplayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let settingsWindowController = SettingsWindowController()

    init() {}

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(
                controller: appDelegate.controller,
                openSettings: { tab, displayID in
                    settingsWindowController.show(controller: appDelegate.controller, tab: tab, displayID: displayID)
                }
            )
        } label: {
            Label(
                "MacDisplay",
                systemImage: appDelegate.controller.activePhysicalDisplayCount > 1 ? "display.2" : "display"
            )
        }
        .menuBarExtraStyle(.window)
    }
}
