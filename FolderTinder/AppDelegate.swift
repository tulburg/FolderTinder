import AppKit
import SwiftUI

/// Launches straight into a folder picker (S-1). No window exists until a folder is chosen.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var folder: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(openFolder: #selector(openFolder(_:)), startOver: #selector(startOver(_:)))
        NSApp.activate(ignoringOtherApps: true)
        #if DEBUG
        // Test hook: `-FTOpenFolder /path` skips the panel, so checks can run without clicking it.
        if let path = UserDefaults.standard.string(forKey: "FTOpenFolder") {
            show(folder: URL(fileURLWithPath: path))
            return
        }
        #endif
        openFolder(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    @objc func openFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = "Open"
        panel.message = "Choose a folder to sort"

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else {
            // Cancel with no folder open quits; with one open, keep it.
            if window == nil { NSApp.terminate(nil) }
            return
        }
        show(folder: url)
    }

    /// Sorts the open folder from the first item again and clears its history line (req 17).
    @objc func startOver(_ sender: Any?) {
        guard let folder else { return }
        History.set(nil, for: folder)
        show(folder: folder)
    }

    private func show(folder url: URL) {
        folder = url
        let content = NSHostingView(rootView: SortingView(folder: url))
        if let window {
            window.undoManager?.removeAllActions()
            NSApp.mainMenu?.update()
            setGlassContent(content, in: window)
            window.title = url.lastPathComponent
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = url.lastPathComponent
        window.titlebarAppearsTransparent = true
        // The folder name is drawn centred by SortingView; the title stays for the Window menu.
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 520, height: 440)
        window.isReleasedWhenClosed = false
        setGlassContent(content, in: window)
        window.center()
        window.setFrameAutosaveName("SortingWindow")
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    /// The whole window is glass (S-2 req 12): Liquid Glass on macOS 26 and later,
    /// the window material behind the window before.
    private func setGlassContent(_ content: NSView, in window: NSWindow) {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 26
            glass.contentView = content
            window.contentView = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .hudWindow
            effect.blendingMode = .behindWindow
            effect.state = .followsWindowActiveState
            content.translatesAutoresizingMaskIntoConstraints = false
            effect.addSubview(content)
            NSLayoutConstraint.activate([
                content.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
                content.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
                content.topAnchor.constraint(equalTo: effect.topAnchor),
                content.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
            ])
            window.contentView = effect
        }
    }
}
