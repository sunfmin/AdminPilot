import Foundation

/// Only a positive response for the console account can authorize a continuation.
public enum Access: Equatable, Sendable {
    public enum Expiry: Equatable, Sendable {
        case unspecified
        case minutes(Int)
        case until(Date)
    }
    case unavailable, standard, admin(Expiry)

    public init(_ output: String, user: String, expiration: Date?, now: Date) {
        let lines = output.split(whereSeparator: \.isNewline)
        let header = "User \(user) has "
        self = .unavailable
        if lines == [Substring(header + "standard user privileges")] {
            self = .standard
            return
        }
        guard lines.first == header + "administrator privileges" else { return }
        if lines.count == 1 {
            self = .admin(.unspecified)
            return
        }
        guard lines.count == 2, let remaining = lines[1].wholeMatch(
            of: /Administrator privileges expire in (?:(\d{1,5}) hours?,? )?(\d{1,5}) minutes?/
        ), let minutes = Int(remaining.2) else { return }
        let total = (remaining.1.flatMap { Int($0) } ?? 0) * 60 + minutes
        guard total > 0 else { return }
        // TimerExpires is an optional precision hint. Never infer group membership from it.
        if let expiration, ceil(expiration.timeIntervalSince(now) / 60) == Double(total) {
            self = .admin(.until(expiration))
        } else {
            self = .admin(.minutes(total))
        }
    }

    public func clock(at now: Date) -> String? {
        guard case let .admin(.until(end)) = self, end > now else { return nil }
        let seconds = Int(ceil(end.timeIntervalSince(now)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

public enum AccessAction: Equatable, Sendable {
    case unlock(String), install, update, revert

    public enum Plan: Equatable, Sendable {
        case stop, proceed, request(AccessAction), revert
    }

    public static func quickReason(_ presets: [String], selected: String?) -> String? {
        if let selected, presets.contains(selected) { return selected }
        let running = "Running Application"
        if presets.isEmpty { return running }
        return presets.first { $0.trimmingCharacters(in: .whitespacesAndNewlines) == running }
    }

    public var reason: String? {
        switch self {
        case .unlock(let reason): reason
        case .install: "Install Software"
        case .update: "Update System"
        case .revert: nil
        }
    }

    public func plan(for current: Access) -> Plan {
        switch (self, current) {
        case (.revert, .admin(.until)), (.revert, .admin(.minutes)): .revert
        case (.revert, _), (_, .unavailable): .stop
        case (_, .standard): .request(self)
        case (_, .admin): .proceed
        }
    }

    public func completed(after verified: Access) -> Bool {
        self == .revert ? verified == .standard : plan(for: verified) == .proceed
    }
}
