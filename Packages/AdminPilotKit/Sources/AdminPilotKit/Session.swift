/// A refresh in flight when an action starts must never overwrite the verified result.
@MainActor
public final class Session {
    public private(set) var access = Access.unavailable
    public private(set) var busy = false
    private var revision = 0
    private var refreshing = false
    private let read: () async -> Access
    private let change: (AccessAction.Plan) async -> Bool

    public init(read: @escaping () async -> Access, change: @escaping (AccessAction.Plan) async -> Bool) {
        self.read = read
        self.change = change
    }

    public func refresh() async {
        guard !busy, !refreshing else { return }
        refreshing = true
        let version = revision
        let value = await read()
        if version == revision { access = value }
        refreshing = false
    }

    /// Pick the direction from the signed status read inside the same serialized operation.
    public func toggle(reason: String?) async -> Bool {
        await perform { access in
            access == .standard ? reason.map(AccessAction.unlock) : .revert
        }
    }

    public func perform(_ action: AccessAction) async -> Bool {
        await perform { _ in action }
    }

    private func perform(_ choose: (Access) -> AccessAction?) async -> Bool {
        guard !busy else { return false }
        busy = true
        revision += 1
        defer { busy = false }
        access = await read()
        guard let action = choose(access) else { return false }
        let plan = action.plan(for: access)
        switch plan {
        case .stop: return false
        case .proceed: return true
        case .revert, .request:
            let accepted = await change(plan)
            access = await read()
            return accepted && action.completed(after: access)
        }
    }
}
