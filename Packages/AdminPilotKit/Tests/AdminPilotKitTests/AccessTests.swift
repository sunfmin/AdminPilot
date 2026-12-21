import Foundation
import Testing
@testable import AdminPilotKit

private let now = Date(timeIntervalSince1970: 1000)
private let standard = "User alex has standard user privileges\n"
private let granted = "User alex has administrator privileges"
private let timed = granted + "\nAdministrator privileges expire in 4 minutes\n"

@Test func readsOnlyAnUnambiguousStatusForThisAccount() {
    for (output, expected) in [
        (standard, Access.standard), (granted, .admin(.unspecified)), (timed, .admin(.minutes(4))),
        (granted + "\nAdministrator privileges expire in 1 minute", .admin(.minutes(1))),
        (granted + "\nAdministrator privileges expire in 1 hour, 4 minutes", .admin(.minutes(64))),
        ("User other has administrator privileges", .unavailable), ("", .unavailable),
        (standard + granted, .unavailable), (granted + "\nerror", .unavailable),
        (granted + "\nAdministrator privileges expire in -1 minute", .unavailable)
    ] {
        #expect(Access(output, user: "alex", expiration: nil, now: now) == expected)
    }
}

@Test func usesAnExactClockOnlyWhenTheAgentAndCLIAgree() {
    let end = now.addingTimeInterval(217)
    let current = Access(timed, user: "alex", expiration: end, now: now)
    #expect(current == .admin(.until(end)))
    #expect(current.clock(at: now) == "3:37")
    #expect(current.clock(at: end) == nil)
    #expect(Access(timed, user: "alex", expiration: now, now: now) == .admin(.minutes(4)))
    #expect(Access(timed, user: "alex", expiration: now.addingTimeInterval(300), now: now) == .admin(.minutes(4)))
    #expect(Access.standard.clock(at: now) == nil)
}

@Test func plansRespectTheExistingSessionAndRecheckEveryChange() {
    let temporary = Access.admin(.minutes(1))
    let permanent = Access.admin(.unspecified)
    for job in [AccessAction.install, .update] {
        #expect(job.plan(for: .standard) == .request(job))
        #expect(job.plan(for: temporary) == .proceed)
        #expect(job.plan(for: permanent) == .proceed)
        #expect(job.plan(for: .unavailable) == .stop)
        #expect(job.completed(after: temporary))
        #expect(job.completed(after: .standard) == false)
        #expect(job.completed(after: .unavailable) == false)
    }
    #expect(AccessAction.revert.plan(for: temporary) == .revert)
    #expect(AccessAction.revert.plan(for: permanent) == .stop)
    #expect(AccessAction.revert.plan(for: .standard) == .stop)
    #expect(AccessAction.revert.completed(after: .standard))
    #expect(AccessAction.revert.completed(after: temporary) == false)
    #expect(AccessAction.install.reason == "Install Software")
    #expect(AccessAction.update.reason == "Update System")
    #expect(AccessAction.revert.reason == nil)
}

@MainActor
@Test func actionsProceedOnlyOnSuccessAndVerifiedAccess() async {
    let temporary = Access.admin(.minutes(4))
    for (before, accepted, after, expected) in [
        (Access.standard, true, temporary, true),
        (.standard, true, .standard, false),
        (.standard, false, temporary, false),
        (.unavailable, true, temporary, false),
        (temporary, false, .standard, true)
    ] {
        var checks = 0
        var requests = 0
        let session = Session(read: {
            checks += 1
            return checks == 1 ? before : after
        }, change: { plan in
            requests += 1
            #expect(plan == .request(.install))
            return accepted
        })
        let ok = await session.perform(.install)
        #expect(ok == expected)
        #expect(requests == (before == .standard ? 1 : 0))
        #expect(session.busy == false)
        #expect(session.access == (requests > 0 ? after : before))
    }
}

@MainActor
@Test func returningAccessIsExplicitAndSerialized() async {
    var status = Access.admin(.minutes(1))
    let session = Session(read: { status }, change: { plan in
        #expect(plan == .revert)
        status = .standard
        return true
    })
    await session.refresh()
    #expect(session.access == status)
    #expect(await session.perform(.revert))
    #expect(session.access == .standard)
    #expect(await session.perform(.revert) == false)
}

@MainActor
@Test(.timeLimit(.minutes(1))) func aCompetingRequestAndStaleRefreshCannotOverrideAnAction() async {
    var pendingRead: CheckedContinuation<Access, Never>?
    var pendingChange: CheckedContinuation<Bool, Never>?
    var reads = 0
    let session = Session(read: {
        reads += 1
        if reads == 1 { return await withCheckedContinuation { pendingRead = $0 } }
        return reads == 2 ? .standard : .admin(.minutes(1))
    }, change: { _ in await withCheckedContinuation { pendingChange = $0 } })
    let refresh = Task { await session.refresh() }
    while pendingRead == nil { await Task.yield() }
    await session.refresh()
    let action = Task { await session.perform(.install) }
    while pendingChange == nil { await Task.yield() }
    #expect(await session.perform(.update) == false)
    pendingChange?.resume(returning: true)
    #expect(await action.value)
    pendingRead?.resume(returning: .standard)
    await refresh.value
    #expect(session.access == .admin(.minutes(1)))
}

@Test func quickRequestUsesAnAvailableReasonAndRejectsStalePreferences() {
    let options = ["Install Software", "Running Application ", "Update System"]
    #expect(AccessAction.quickReason(options, selected: nil) == "Running Application ")
    #expect(AccessAction.quickReason(options, selected: "Update System") == "Update System")
    #expect(AccessAction.quickReason(["Update Software"], selected: "Update System") == nil)
    #expect(AccessAction.quickReason([], selected: nil) == "Running Application")
    #expect(AccessAction.unlock("Update Software").reason == "Update Software")
}

@MainActor
@Test func aSingleGestureRequestsOnceAndNeverRenewsOrRevokes() async {
    var requests = 0
    var current = Access.standard
    let session = Session(read: { current }, change: { plan in
        #expect(plan == .request(.unlock("Running Application")))
        requests += 1
        current = .admin(.minutes(5))
        return true
    })
    #expect(await session.perform(.unlock("Running Application")))
    #expect(await session.perform(.unlock("Running Application")))
    current = .admin(.unspecified)
    #expect(await session.perform(.unlock("Running Application")))
    current = .unavailable
    #expect(await session.perform(.unlock("Running Application")) == false)
    #expect(requests == 1)
}

@MainActor
@Test func toggleChoosesFromFreshAccessAndChecksBothDirections() async {
    var current = Access.standard
    var changes: [AccessAction.Plan] = []
    let session = Session(read: { current }, change: { plan in
        changes.append(plan)
        current = plan == .revert ? .standard : .admin(.minutes(5))
        return true
    })
    #expect(await session.toggle(reason: nil) == false)
    #expect(await session.toggle(reason: "Running Application"))
    #expect(session.access == .admin(.minutes(5)))
    #expect(await session.toggle(reason: nil))
    #expect(session.access == .standard)
    current = .admin(.until(now.addingTimeInterval(45)))
    #expect(await session.toggle(reason: "Running Application"))
    current = .admin(.unspecified)
    #expect(await session.toggle(reason: "Running Application") == false)
    current = .unavailable
    #expect(await session.toggle(reason: "Running Application") == false)
    #expect(changes == [.request(.unlock("Running Application")), .revert, .revert])
}

@MainActor
@Test func anUnverifiedReturnCannotReportSuccess() async {
    let session = Session(read: { .admin(.minutes(2)) }, change: { _ in true })
    #expect(await session.toggle(reason: nil) == false)
    #expect(session.access == .admin(.minutes(2)))
}
