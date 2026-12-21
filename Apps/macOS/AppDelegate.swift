import AppKit
import AdminPilotKit
import ServiceManagement
import UniformTypeIdentifiers

@main @MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem?
    private lazy var panel = Panel { [weak self] command in self?.handle(command) }
    private let popover = NSPopover()
    private let notice = AccessNotice()
    private let session: Session
    private(set) var actionTask: Task<Void, Never>?
    private var shortcut = false
    private var refreshAfter = Date.distantPast
    private static let updateURL = "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"
    private let presets: [String]
    private var reason: String? {
        AccessAction.quickReason(presets, selected: UserDefaults.standard.string(forKey: "quickReason"))
    }

    init(session: Session, presets: [String]) {
        self.session = session
        self.presets = presets
        super.init()
    }

    static func main() {
        let application = NSApplication.shared
        let session = Session(read: { await Privileges.read() }, change: { await Privileges.change($0) })
        let delegate = AppDelegate(session: session, presets: Privileges.presets)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard NSClassFromString("XCTestCase") == nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item?.button { configureButton(button) }
        popover.behavior = .transient
        popover.contentViewController = panel
        popover.contentSize = Panel.size
        _ = panel.view
        panel.configureReasons(presets, current: reason)
        shortcut = HotKey.register()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(statusChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(statusChanged),
            name: Notification.Name("corp.sap.privileges.PrivilegesDidChange"), object: nil,
            suspensionBehavior: .deliverImmediately)
        Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(tick),
                             userInfo: nil, repeats: true).tolerance = 0.2
        refresh(installing: CommandLine.arguments.contains("--enable-login-item"))
    }

    private func finishInstall() {
        let service = SMAppService.mainApp
        var errorCode = ""
        if service.status == .notRegistered || service.status == .notFound {
            do { try service.register() }
            catch { errorCode = " " + (error as NSError).domain + " " + String((error as NSError).code) }
        }
        let login: String = switch service.status {
        case .enabled: "enabled"
        case .requiresApproval: "approve in System Settings > General > Login Items"
        case .notFound: "not found"
        default: "not registered"
        }
        let result = "AdminPilot shortcut=\(shortcut) statusVerified=\(session.access != .unavailable) login=\(login)\(errorCode)\n"
        FileHandle.standardOutput.write(Data(result.utf8))
    }

    func configureButton(_ button: NSButton) {
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func statusChanged(_ note: Notification) { refresh() }

    @objc private func tick() {
        if Date.now >= refreshAfter {
            refresh()
        } else if case .admin(.until(let end)) = session.access {
            if end <= Date.now { refresh() } else { draw() }
        }
    }

    private func refresh(installing: Bool = false) {
        refreshAfter = .now.addingTimeInterval(session.access == .standard ? 60 : 10)
        Task {
            await session.refresh()
            if installing { finishInstall() }
            draw()
        }
    }

    private func draw() {
        if let button = item?.button { drawStatus(button) }
        panel.display(session.access, busy: session.busy, login: SMAppService.mainApp.status == .enabled,
                      shortcut: shortcut)
    }

    private func statusIcon(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 18, weight: .medium))
    }

    func drawStatus(_ button: NSButton) {
        let icon: String
        var clock = ""
        switch session.access {
        case .unavailable: icon = "exclamationmark.shield"
        case .standard: icon = "lock.shield"
        case .admin(let expiry):
            icon = "lock.open.fill"
            if case .minutes(let minutes) = expiry {
                clock = String(localized: .minutes(minutes))
            } else {
                clock = session.access.clock(at: .now) ?? ""
            }
        }
        button.image = statusIcon(icon)
        button.imagePosition = clock.isEmpty ? .imageOnly : .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.title = clock
        let name = String(localized: .appName)
        let help: String = switch session.access {
        case .standard: reason.map { String(localized: .oneClick($0)) } ?? name
        case .admin(.minutes), .admin(.until): String(localized: .returnHint)
        default: name
        }
        button.toolTip = help
        button.setAccessibilityLabel(help + " " + clock)
    }

    @objc private func clicked() { handleClick(NSApp.currentEvent) }

    func handleClick(_ event: NSEvent?) {
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            if popover.isShown { popover.performClose(nil) } else { showPanel() }
        } else {
            shortcutPressed()
        }
    }

    private func showPanel() {
        guard let button = item?.button else { return }
        draw()
        refresh()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func shortcutPressed() {
        guard actionTask == nil else { return }
        popover.performClose(nil)
        item?.button?.image = statusIcon("hourglass")
        actionTask = Task {
            defer { actionTask = nil }
            let success = await session.toggle(reason: reason)
            draw()
            notice.display(success ? session.access : .unavailable)
            if item != nil { notice.presentBriefly() }
        }
    }

    private func handle(_ command: Panel.Command) {
        switch command {
        case .primary:
            switch session.access {
            case .standard:
                if let reason { perform(.unlock(reason)) } else { openPrivileges() }
            case .admin(.unspecified): openPrivileges()
            case .admin: perform(.revert)
            case .unavailable: refresh()
            }
        case .refresh: refresh()
        case .reason:
            UserDefaults.standard.set(panel.selectedReason, forKey: "quickReason")
            draw()
        case .install: choosePackage()
        case .update: perform(.update)
        case .login: changeLogin()
        case .shell: terminalSetup()
        case .quit: NSApp.terminate(nil)
        }
    }

    private func openPrivileges() {
        popover.performClose(nil)
        guard Privileges.trusted(Privileges.app, identifier: "corp.sap.privileges") else {
            alert(.untrusted)
            return
        }
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Privileges.app, configuration: .init())
            } catch { alert(.openFailed) }
        }
    }

    private func choosePackage() {
        popover.performClose(nil)
        let picker = NSOpenPanel()
        picker.message = String(localized: .installPrompt)
        picker.prompt = String(localized: .installButton)
        picker.allowedContentTypes = [UTType(filenameExtension: "pkg") ?? .package]
        picker.canChooseDirectories = false
        guard picker.runModal() == .OK, let url = picker.url,
              url.pathExtension.lowercased() == "pkg" else { return }
        perform(.install, package: url)
    }

    private func perform(_ action: AccessAction, package: URL? = nil) {
        guard actionTask == nil else { return }
        actionTask = Task {
            defer { actionTask = nil }
            if case .unlock = action {
                popover.performClose(nil)
                item?.button?.image = statusIcon("hourglass")
            }
            panel.display(session.access, busy: true, login: SMAppService.mainApp.status == .enabled, shortcut: shortcut)
            let allowed = await session.perform(action)
            draw()
            guard allowed else { alert(.failed); return }
            if case .unlock = action { return }
            if action == .revert { return }
            popover.performClose(nil)
            if let package {
                let installer = URL(filePath: "/System/Library/CoreServices/Installer.app")
                do {
                    _ = try await NSWorkspace.shared.open([package], withApplicationAt: installer, configuration: .init())
                } catch { alert(.openFailed) }
            } else if let url = URL(string: Self.updateURL),
                      !NSWorkspace.shared.open(url) {
                alert(.openFailed)
            }
        }
    }

    private func changeLogin() {
        Task {
            let service = SMAppService.mainApp
            do {
                switch service.status {
                case .enabled: try await service.unregister()
                case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
                default: try service.register()
                }
                if service.status == .requiresApproval { alert(.loginIssue) }
            } catch { alert(.loginIssue) }
            draw()
        }
    }

    private func terminalSetup() {
        popover.performClose(nil)
        guard let script = Bundle.main.url(forResource: "AdminPilot", withExtension: "zsh") else {
            alert(.openFailed)
            return
        }
        let command = "source '" + script.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let prompt = NSAlert()
        prompt.messageText = String(localized: .copyShell)
        prompt.informativeText = String(localized: .shellInfo) + "\n\n" + command
        prompt.addButton(withTitle: String(localized: .copy))
        prompt.addButton(withTitle: String(localized: .cancel))
        if prompt.runModal() == .alertFirstButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        }
    }

    private func alert(_ message: LocalizedStringResource) {
        NSApp.activate()
        let prompt = NSAlert()
        prompt.messageText = String(localized: .appName)
        prompt.informativeText = String(localized: message)
        prompt.addButton(withTitle: String(localized: .ok))
        prompt.runModal()
    }
}
