import Observation

/// A refresh in flight when an action starts must never overwrite the verified result.
@MainActor @Observable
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

    /// The result gates the continuation, including when authentication was cancelled.
    public func perform(_ action: AccessAction) async -> Bool {
        guard !busy else { return false }
        busy = true
        revision += 1
        defer { busy = false }
        access = await read()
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
