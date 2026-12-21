import AgentXcodeRenderTesting
import AppKit
import SystemConfiguration
import Testing
import AdminPilotKit
@testable import AdminPilotMac

private let pictures = URL.temporaryDirectory.appending(
    path: "render/\(ProcessInfo.processInfo.globallyUniqueString)", directoryHint: .isDirectory)

@MainActor
@Suite(.serialized)
struct PanelRenderTests {
    @Test(arguments: languages, ["light", "dark"])
    func panel(_ language: String, _ theme: String) async {
        let size = Panel.size
        for (state, access, heading, primary) in [
            ("standard", Access.standard, LocalizedStringResource.standard, LocalizedStringResource.request),
            ("timed", .admin(.minutes(4)), .admin, .revert),
            ("permanent", .admin(.unspecified), .admin, .openPrivileges),
            ("unavailable", .unavailable, .unavailable, .retry)
        ] {
            let label = word(primary, in: language)
            var clicked: Panel.Command?
            let rendered = await render(
                "access-\(state)-\(theme)-\(language)", size: size,
                style: theme == "dark" ? .dark : .light, into: pictures,
                shows: Shows(screen: "access", state: state, variants: ["language": language]),
                interact: { screen in screen.activate(label) },
                of: {
                    let panel = Panel(locale: Locale(identifier: language)) { clicked = $0 }
                    _ = panel.view
                    panel.configureReasons(["Running Application ", "Install Software"], current: "Running Application ")
                    #expect(panel.selectedReason == "Running Application ")
                    panel.display(access, busy: false, login: true, shortcut: true)
                    return panel
                })
            #expect(rendered.says(word(heading, in: language)))
            #expect(clicked != nil)
            #expect(rendered.identifiers.contains("access.primary"))
            #expect(rendered.identifiers.contains("access.login"))
            expectLaidOut(rendered, in: size, controls: [label, word(.install, in: language),
                word(.update, in: language), word(.quit, in: language)], minimumControl: nil)
        }
    }
}

/// A read-only smoke test on Macs with a supported SAP installation.
@Test func signedInstallationReportsConsoleAccount() async {
    #expect(Privileges.trusted(Bundle.main.bundleURL, identifier: "corp.sap.privileges") == false)
    guard FileManager.default.fileExists(atPath: Privileges.app.path),
          SCDynamicStoreCopyConsoleUser(nil, nil, nil) as String? == NSUserName() else { return }
    #expect(Privileges.trusted(Privileges.app, identifier: "corp.sap.privileges"))
    let actual = await Privileges.read()
    #expect(actual != .unavailable)
}

@MainActor
@Test func menuBarShieldFitsTheStatusBar() async throws {
    let session = Session(read: { .standard }, change: { _ in false })
    await session.refresh()
    let delegate = AppDelegate(session: session, presets: [])
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    defer { NSStatusBar.system.removeStatusItem(item) }
    let button = try #require(item.button)
    delegate.configureButton(button)
    delegate.drawStatus(button)
    button.layoutSubtreeIfNeeded()
    let bitmap = try #require(button.bitmapImageRepForCachingDisplay(in: button.bounds))
    button.cacheDisplay(in: button.bounds, to: bitmap)
    // AppKit can ignore the button's symbol configuration. Measure the painted pixels.
    var ink = CGRect.null
    for x in 0..<bitmap.pixelsWide {
        for y in 0..<bitmap.pixelsHigh where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.4 {
            ink = ink.union(CGRect(x: x, y: y, width: 1, height: 1))
        }
    }
    let scale = CGFloat(bitmap.pixelsWide) / button.bounds.width
    #expect((14...17).contains(ink.width / scale))
    #expect((16...19).contains(ink.height / scale))
}

@MainActor
@Test(arguments: ["click", "shortcut"])
func bothGesturesToggleWithTheConfiguredReason(_ gesture: String) async throws {
    var changes: [AccessAction.Plan] = []
    let session = Session(read: { changes.count.isMultiple(of: 2) ? .standard : .admin(.minutes(5)) }, change: {
        changes.append($0)
        return true
    })
    let delegate = AppDelegate(session: session, presets: ["Running Application "])
    let button = NSButton()
    delegate.configureButton(button)
    await session.refresh()
    let rightClick = try #require(NSEvent.mouseEvent(with: .rightMouseUp, location: .zero,
        modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 0))
    delegate.handleClick(rightClick)
    #expect(delegate.actionTask == nil)
    #expect(changes.isEmpty)
    if gesture == "click" { button.performClick(nil) } else { delegate.shortcutPressed() }
    await delegate.actionTask?.value
    #expect(changes == [.request(.unlock("Running Application "))])
    #expect(session.access == .admin(.minutes(5)))
    delegate.handleClick(rightClick)
    #expect(delegate.actionTask == nil)
    if gesture == "click" { button.performClick(nil) } else { delegate.shortcutPressed() }
    await delegate.actionTask?.value
    #expect(changes == [.request(.unlock("Running Application ")), .revert])
    #expect(session.access == .standard)
}

extension PanelRenderTests {
    @Test(arguments: languages, ["light", "dark"])
    func notice(_ language: String, _ theme: String) async {
        for (state, access, message) in [
            ("granted", Access.admin(.minutes(5)), LocalizedStringResource.switchedAdmin),
            ("returned", .standard, .switchedStandard),
            ("failed", .unavailable, .noSwitch)
        ] {
            let rendered = await render(
                "notice-\(state)-\(theme)-\(language)", size: AccessNotice.size,
                style: theme == "dark" ? .dark : .light, into: pictures,
                shows: Shows(screen: "notice", state: state, variants: ["language": language]),
                of: {
                    let notice = AccessNotice()
                    notice.display(access, locale: Locale(identifier: language))
                    return notice
                })
            #expect(rendered.says(word(message, in: language)))
            expectLaidOut(rendered, in: AccessNotice.size, controls: [], minimumControl: nil)
        }
    }
}
