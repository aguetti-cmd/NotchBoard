import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var notch: NotchController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var pinItem: NSMenuItem?
    private var backdropWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        notch = NotchController(model: model)
        model.openSettings = { [weak self] in self?.openSettings() }
        setUpStatusItem()
        // A snapshot run is a second, short-lived instance: it must not ask
        // for Calendar, Reminders or Music access.
        // `--no-prompts` gives a live panel the same guarantee, and `--demo`
        // swaps Music and Agenda for sample data.
        let args = CommandLine.arguments
        model.start(interactive: !args.contains("--snapshot") && !args.contains("--no-prompts"),
                    demo: args.contains("--demo"), sparse: args.contains("--sparse"))

        // Debug and screenshot aid: start expanded and pinned.
        if CommandLine.arguments.contains("--pinned") {
            model.isPinned = true
            notch?.expand()
        }
        if CommandLine.arguments.contains("--settings") { openSettings() }
        // Debug aid for live captures: `--backdrop-window light|dark|busy|white`
        // puts a known desktop under the panel, so real glass can be judged and
        // measured against the same background every time.
        if !args.contains("--snapshot"), let i = args.firstIndex(of: "--backdrop-window"), i + 1 < args.count {
            showBackdropWindow(args[i + 1])
        }
        // Verification aid: `--snapshot <path.png>` renders the open panel
        // offscreen once data has loaded, then quits. Needs no screen recording.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[i + 1]
            Task {
                try? await Task.sleep(for: .seconds(6))
                self.writeSnapshot(to: URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
        }
    }

    private func writeSnapshot(to url: URL) {
        let layout = NotchLayout()
        layout.notchSize = CGSize(width: 185, height: 32)  // MacBook Pro 14" notch
        layout.hasNotch = true
        // `--collapsed` photographs the closed notch instead of the open panel.
        model.isExpanded = !CommandLine.arguments.contains("--collapsed")
        // An offscreen render has no real glass. `--backdrop light|dark|busy`
        // draws a stand-in desktop and fakes the glass from it, which is
        // enough to judge tint and contrast, not the real material.
        var backdrop: NSImage?
        if let i = CommandLine.arguments.firstIndex(of: "--backdrop"), i + 1 < CommandLine.arguments.count {
            backdrop = DemoData.backdrop(CommandLine.arguments[i + 1], size: NotchLayout.windowSize)
        }
        let view = NotchRootView(model: model, layout: layout)
            .frame(width: NotchLayout.windowSize.width, height: NotchLayout.windowSize.height)
            .environment(\.fakeGlassBackdrop, backdrop)
            .background {
                if let backdrop { Image(nsImage: backdrop) } else { Color(white: 0.85) }
            }
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let image = renderer.nsImage,
           let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }

    private func showBackdropWindow(_ kind: String) {
        guard let screen = notch?.screen else { return }
        let height: CGFloat = 460
        let frame = CGRect(x: screen.frame.minX, y: screen.frame.maxY - height, width: screen.frame.width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = .normal
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        let image = NSImageView(frame: CGRect(origin: .zero, size: frame.size))
        image.image = DemoData.backdrop(kind, size: frame.size)
        image.imageScaling = .scaleAxesIndependently
        window.contentView = image
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        backdropWindow = window
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                     accessibilityDescription: "NotchBoard")
        let menu = NSMenu()
        let pin = NSMenuItem(title: "Keep Open", action: #selector(togglePin), keyEquivalent: "")
        pin.target = self
        menu.addItem(pin)
        pinItem = pin
        let refresh = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r")
        refresh.target = self
        menu.addItem(refresh)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit NotchBoard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    @objc private func togglePin() {
        model.isPinned.toggle()
        if model.isPinned { notch?.expand() } else { notch?.collapseIfMouseOutside() }
    }

    @objc private func refresh() {
        model.refreshAll()
    }

    @objc func openSettings() {
        // Settings must sit below the open panel, which floats above all windows.
        let gap: CGFloat = 12
        let screen = notch?.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let panelBottom = notch?.panelFrame.minY ?? visible.maxY
        let top = min(visible.maxY, panelBottom) - gap
        let titleBar: CGFloat = 32
        let height = max(min(680, top - visible.minY - gap - titleBar), 300)

        let root = SettingsView(model: model, height: height)
        if let window = settingsWindow, let host = window.contentViewController as? NSHostingController<SettingsView> {
            host.rootView = root
        } else {
            let host = NSHostingController(rootView: root)
            host.sizingOptions = []  // size is set below, before positioning
            let window = NSWindow(contentViewController: host)
            window.title = "NotchBoard Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            settingsWindow = window
        }
        if let window = settingsWindow {
            window.setContentSize(CGSize(width: 420, height: height))
            let size = window.frame.size
            let x = (screen?.frame.midX ?? visible.midX) - size.width / 2
            window.setFrameTopLeftPoint(CGPoint(x: x, y: top))
        }
        notch?.beginPreview()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

extension AppDelegate: NSWindowDelegate {
    // The panel is held open for the live preview only while Settings is the
    // window in use. A Settings window left open behind other windows used to
    // keep the panel stuck open with nothing on screen to explain why.
    func windowDidBecomeKey(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            notch?.beginPreview()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            notch?.endPreview()
        }
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            notch?.endPreview()
        }
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        pinItem?.state = model.isPinned ? .on : .off
    }
}
