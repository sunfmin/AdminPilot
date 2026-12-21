import AdminPilotKit
import Foundation
import Security
import SystemConfiguration

/// Only the signed SAP tools in the standard installation are supported.
/// Each launch is validated independently, including after an in-place update.
enum Privileges {
    static let app = URL(filePath: "/Applications/Privileges.app")
    private static let cli = app.appending(path: "Contents/MacOS/PrivilegesCLI")

    private static func preferences(at file: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    static var presets: [String] {
        let managed = URL(filePath: "/Library/Managed Preferences")
        for directory in [managed.appending(path: NSUserName()), managed] {
            let file = directory.appending(path: "corp.sap.privileges.plist")
            if let items = preferences(at: file)?["ReasonPresetList"] as? [[String: Any]] {
                return items.compactMap { $0["default"] as? String }
                    .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            }
        }
        return []
    }

    static func trusted(_ url: URL, identifier: String) -> Bool {
        let rule = "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"7R5ZEU67FQ\""
        let flags = SecCSFlags()
        var requirement: SecRequirement?
        var code: SecStaticCode?
        guard SecRequirementCreateWithString(rule as CFString, flags, &requirement) == errSecSuccess,
              SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess,
              let code, let requirement else { return false }
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    static func read() async -> Access {
        guard let result = await run(["--status"], timeout: 5) else { return .unavailable }
        let file = URL.homeDirectory.appending(path: "Library/Preferences/corp.sap.privileges.agent.plist")
        let expiry = preferences(at: file)?["TimerExpires"] as? Date
        return Access(result, user: NSUserName(), expiration: expiry, now: .now)
    }

    static func change(_ plan: AccessAction.Plan) async -> Bool {
        switch plan {
        case .request(let action):
            guard let reason = action.reason else { return false }
            return await run(["--add", "--reason", reason], timeout: 90) != nil
        case .revert:
            return await run(["--remove"], timeout: 90) != nil
        case .proceed, .stop:
            return false
        }
    }

    @concurrent
    private static func run(_ arguments: [String], timeout: Int) async -> String? {
        guard SCDynamicStoreCopyConsoleUser(nil, nil, nil) as String? == NSUserName(),
              trusted(cli, identifier: "corp.sap.privileges.cli") else { return nil }
        let process = Process()
        let pipe = Pipe()
        process.executableURL = cli
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = pipe
        process.standardOutput = pipe
        do {
            try process.run()
            let deadline = Task {
                try await Task.sleep(for: .seconds(timeout))
                if process.isRunning { process.terminate() }
            }
            defer { deadline.cancel() }
            // SAP writes status to stderr. Drain both streams while the child is alive.
            var bytes = Data()
            for try await byte in pipe.fileHandleForReading.bytes {
                guard bytes.count < 8192 else {
                    if process.isRunning { process.terminate() }
                    return nil
                }
                bytes.append(byte)
            }
            while process.isRunning { try await Task.sleep(for: .milliseconds(10)) }
            guard process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
            return String(data: bytes, encoding: .utf8)
        } catch {
            if process.isRunning { process.terminate() }
            return nil
        }
    }
}
