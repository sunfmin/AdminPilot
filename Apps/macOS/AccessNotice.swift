import AdminPilotKit
import AppKit

/// A transient result on the active display. No activation or notification permission.
final class AccessNotice: NSViewController {
    nonisolated static let size = CGSize(width: 320, height: 54)
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var dismissal: Task<Void, Never>?
    private lazy var banner: NSPanel = {
        let window = NSPanel(contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.contentView = view
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.hidesOnDeactivate = false
        return window
    }()

    override func loadView() {
        let background = NSVisualEffectView(frame: CGRect(origin: .zero, size: Self.size))
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 17
        background.layer?.masksToBounds = true
        icon.symbolConfiguration = .init(pointSize: 20, weight: .semibold)
        label.font = .preferredFont(forTextStyle: .headline)
        let row = NSStackView(views: [icon, label])
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: background.centerYAnchor)
        ])
        view = background
    }

    func display(_ access: Access, locale: Locale = .current) {
        _ = view
        var message: LocalizedStringResource
        let symbol: String
        switch access {
        case .standard:
            (message, symbol, icon.contentTintColor) = (.switchedStandard, "lock.shield.fill", .systemTeal)
        case .admin:
            (message, symbol, icon.contentTintColor) = (.switchedAdmin, "lock.open.fill", .systemOrange)
        case .unavailable:
            (message, symbol, icon.contentTintColor) = (.noSwitch, "exclamationmark.triangle.fill", .systemYellow)
        }
        message.locale = locale
        label.stringValue = String(localized: message)
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    func presentBriefly() {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.screens.first else { return }
        let frame = screen.visibleFrame
        banner.setFrameOrigin(NSPoint(x: frame.midX - Self.size.width / 2, y: frame.maxY - Self.size.height - 14))
        banner.orderFrontRegardless()
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.banner.orderOut(nil) }
        }
    }
}
