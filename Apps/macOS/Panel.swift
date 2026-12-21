import AppKit
import AdminPilotKit

final class Panel: NSViewController {
    enum Command: Int {
        case primary, install, update, login, shell, quit, refresh, reason
    }

    nonisolated static let size = CGSize(width: 338, height: 356)
    private let locale: Locale
    private let send: (Command) -> Void
    private let symbol = NSImageView()
    private let heading = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")
    private lazy var primary = button(.request, .primary)
    private lazy var install = button(.install, .install, "shippingbox")
    private lazy var update = button(.update, .update, "arrow.triangle.2.circlepath")
    private lazy var login = button(.login, .login)
    private let reasons = NSPopUpButton()
    var selectedReason: String? { reasons.titleOfSelectedItem }

    init(locale: Locale = .current, send: @escaping (Command) -> Void) {
        self.locale = locale
        self.send = send
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override func loadView() {
        view = NSView(frame: CGRect(origin: .zero, size: Self.size))
        let title = label(.appName, style: .headline)
        hint.font = .preferredFont(forTextStyle: .callout)
        hint.textColor = .secondaryLabelColor
        let refresh = button(.refresh, .refresh, "arrow.clockwise")
        refresh.imagePosition = .imageOnly
        refresh.toolTip = refresh.title
        let top = row([title, NSView(), hint, refresh])
        symbol.symbolConfiguration = .init(pointSize: 30, weight: .medium)
        symbol.imageScaling = .scaleProportionallyUpOrDown
        heading.font = .preferredFont(forTextStyle: .title2)
        heading.setAccessibilityIdentifier("access.state")
        detail.font = .preferredFont(forTextStyle: .body)
        detail.textColor = .secondaryLabelColor
        detail.setAccessibilityIdentifier("access.detail")
        let status = row([symbol, column([heading, detail], gap: 3), NSView()])
        primary.alignment = .center
        primary.showsBorderOnlyWhileMouseInside = false
        primary.isBordered = true
        primary.controlSize = .large
        let note = label(.quickNote, style: .caption1)
        note.textColor = .secondaryLabelColor
        let quick = column([install, update, note], gap: 6)
        login.setButtonType(.switch)
        let bottom = row([button(.copyShell, .shell, "terminal"), NSView(), button(.quit, .quit)])
        let upper = separator()
        let lower = separator()
        reasons.target = self
        reasons.action = #selector(pressed)
        reasons.tag = Command.reason.rawValue
        reasons.setAccessibilityLabel(word(.reasonLabel))
        let choice = row([label(.reasonLabel, style: .callout), reasons])
        let stack = column([top, status, choice, primary, upper, quick, lower, login, bottom], gap: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            symbol.widthAnchor.constraint(equalToConstant: 42),
            symbol.heightAnchor.constraint(equalToConstant: 46),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -10),
        ] + [top, status, choice, primary, upper, lower, bottom].map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
    }

    func configureReasons(_ presets: [String], current: String?) {
        reasons.removeAllItems()
        reasons.addItems(withTitles: presets.isEmpty ? [current].compactMap { $0 } : presets)
        if let current { reasons.selectItem(withTitle: current) } else { reasons.selectItem(at: -1) }
        reasons.isEnabled = reasons.numberOfItems > 1 || current == nil
    }

    func display(_ access: Access, busy: Bool, login enabled: Bool, shortcut: Bool) {
        let title: LocalizedStringResource
        let caption: LocalizedStringResource
        let action: LocalizedStringResource
        let icon: String
        switch access {
        case .standard:
            (title, caption, action, icon) = (.standard, .onDemand, .request, "lock.shield.fill")
            symbol.contentTintColor = .systemTeal
        case .admin(let expiry):
            title = .admin
            icon = "lock.open.fill"
            symbol.contentTintColor = .systemOrange
            action = expiry == .unspecified ? .openPrivileges : .revert
            switch expiry {
            case .minutes(let minutes): caption = .timeLeft(word(.minutes(minutes)))
            case .until: caption = access.clock(at: .now).map { .timeLeft($0) } ?? .check
            case .unspecified: caption = .noExpiry
            }
        case .unavailable:
            (title, caption, action, icon) = (.unavailable, .notFound, .retry, "exclamationmark.shield.fill")
            symbol.contentTintColor = .secondaryLabelColor
        }
        symbol.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        heading.stringValue = word(title)
        detail.stringValue = word(busy ? .check : caption)
        primary.title = word(action)
        primary.setAccessibilityLabel(primary.title)
        primary.isEnabled = !busy
        primary.bezelColor = access == .standard ? .controlAccentColor : nil
        hint.stringValue = word(shortcut ? .shortcut : .hotkeyMissing)
        install.isEnabled = !busy && access != .unavailable
        update.isEnabled = install.isEnabled
        login.state = enabled ? .on : .off
    }

    @objc private func pressed(_ sender: NSButton) {
        if let command = Command(rawValue: sender.tag) { send(command) }
    }

    private func word(_ key: LocalizedStringResource) -> String {
        var key = key
        key.locale = locale
        return String(localized: key)
    }

    private func label(_ key: LocalizedStringResource, style: NSFont.TextStyle) -> NSTextField {
        let field = NSTextField(labelWithString: word(key))
        field.font = .preferredFont(forTextStyle: style)
        return field
    }

    private func button(_ key: LocalizedStringResource, _ command: Command, _ icon: String? = nil) -> NSButton {
        let button = NSButton(title: word(key), target: self, action: #selector(pressed))
        button.tag = command.rawValue
        button.bezelStyle = .rounded
        button.showsBorderOnlyWhileMouseInside = true
        button.alignment = .left
        if let icon {
            button.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
        }
        button.setAccessibilityLabel(button.title)
        button.setAccessibilityIdentifier("access.\(command)")
        return button
    }

    private func separator() -> NSBox {
        let line = NSBox()
        line.boxType = .separator
        return line
    }

    private func column(_ views: [NSView], gap: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = gap
        return stack
    }

    private func row(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.alignment = .centerY
        stack.spacing = 10
        return stack
    }
}
