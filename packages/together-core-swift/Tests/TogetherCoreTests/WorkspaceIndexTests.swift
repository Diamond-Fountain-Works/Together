import Foundation
import Testing
@testable import TogetherCore

@MainActor struct WorkspaceIndexTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func fixture(_ count: Int) -> DomainSnapshot {
        var snapshot = DomainSnapshot()
        let member = UUID(), partner = UUID()
        for i in 0..<count {
            let id = StableID.make("workspace-test-\(i)")
            let due = now.addingTimeInterval(Double(i % 32 - 8))
            snapshot.tasks[id] = TodoTask(taskId: id, spaceId: member, title: "Task \(i)", notes: "", createdBy: member,
                dueAt: i % 5 == 0 ? nil : due, status: i % 3 == 0 ? .completed : .pending,
                createdAt: now, updatedAt: now, completedAt: i % 3 == 0 ? due : nil,
                deletedAt: i % 7 == 0 ? now : nil, occurrenceIndex: 0)
            snapshot.grants[id] = WishGrant(grantId: id, spaceId: member, fulfillerId: member, beneficiaryId: partner,
                quantity: 3, grantedOn: CivilDate(year: 2026, month: 1, day: i % 28 + 1),
                createdAt: now.addingTimeInterval(Double(i)), createdBy: member, notes: "")
            snapshot.wishes[id] = WishItem(wishId: id, grantId: id, title: "", description: "", beneficiaryId: partner,
                fulfillerId: member, createdBy: partner, status: [WishStatus.conflict,.open,.fulfilled,.completionRequested][i % 4], createdAt: now)
            snapshot.adjustments.append(GrantAdjustment(id: id, grantId: id, delta: i % 3 - 1, notes: "", createdBy: member, createdAt: now, isEffective: i % 2 == 0))
        }
        return snapshot
    }

    // The original single-grant implementation remains an independent test oracle.
    func originalBalance(_ snapshot: DomainSnapshot, _ id: UUID) -> GrantBalance {
        let delta = snapshot.adjustments.filter { $0.grantId == id && $0.isEffective }.reduce(0) { $0 + $1.delta }
        let items = snapshot.wishes.values.filter { $0.grantId == id && $0.status != .conflict }
        return GrantBalance(total: (snapshot.grants[id]?.quantity ?? 0) + delta, fulfilled: items.filter { $0.status == .fulfilled }.count, occupied: items.count)
    }

    @Test func preservesLedgerAndTaskOrdering() {
        for n in [0,1,201] {
            var snapshot = fixture(n)
            if n > 100 {
                snapshot.tasks[StableID.make("workspace-test-1")]?.dueAt = Date.distantFuture.addingTimeInterval(1)
            }
            let index = WorkspaceIndex(snapshot)
            for id in Array(snapshot.grants.keys) + [UUID()] {
                #expect(index.balance(for: id) == originalBalance(snapshot, id))
            }
            #expect(index.grants == snapshot.grants.values.sorted {
                if $0.grantedOn != $1.grantedOn { return $0.grantedOn > $1.grantedOn }
                if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
                return $0.id.uuidString < $1.id.uuidString
            })
            let tasks = snapshot.tasks.values.filter { $0.deletedAt == nil }.sorted {
                let a = $0.dueAt ?? .distantFuture, b = $1.dueAt ?? .distantFuture
                return a == b ? $0.id.uuidString < $1.id.uuidString : a < b
            }
            #expect(index.pending == tasks.filter { $0.status != .completed })
            #expect(index.completed == tasks.filter { $0.status == .completed }.sorted {
                let a = $0.completedAt ?? .distantPast, b = $1.completedAt ?? .distantPast
                return a == b ? $0.id.uuidString < $1.id.uuidString : a > b
            })
            for date in [Date.distantPast, now, now.addingTimeInterval(3), Date.distantFuture] {
                #expect(Array(index.upcoming(at: date)) == index.pending.filter { ($0.dueAt ?? .distantPast) > date })
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["TOGETHER_BENCHMARK"] == "1"))
    func compareHomeReads() {
        let snapshot = fixture(1000)
        func original() -> Int {
            snapshot.grants.keys.reduce(0) { $0 + originalBalance(snapshot, $1).remaining }
        }
        let cached = WorkspaceIndex(snapshot)
        func measure(_ label: String, expected: Int, _ read: () -> Int) {
            var times = [UInt64]()
            for i in 0..<33 {
                let start = DispatchTime.now().uptimeNanoseconds
                let value = read()
                let duration = DispatchTime.now().uptimeNanoseconds - start
                #expect(value == expected)
                if i >= 3 { times.append(duration) }
            }
            times.sort()
            print("Workspace", label, "n=30 ns p50=\(times[14]) p95=\(times[28])")
        }
        func sortedTasks() -> [TodoTask] {
            snapshot.tasks.values.filter { $0.deletedAt == nil }.sorted {
                let a = $0.dueAt ?? .distantFuture, b = $1.dueAt ?? .distantFuture
                return a == b ? $0.id.uuidString < $1.id.uuidString : a < b
            }
        }
        let total = original()
        measure("balance.original", expected: total, original)
        measure("balance.first", expected: total) { WorkspaceIndex(snapshot).remaining }
        let upcoming = cached.upcoming(at: now).count
        measure("upcoming.original", expected: upcoming) {
            sortedTasks().filter { $0.status != .completed && ($0.dueAt.map { $0 > now } ?? false) }.count
        }
        measure("upcoming.first", expected: upcoming) { WorkspaceIndex(snapshot).upcoming(at: now).count }
        measure("completed.original", expected: cached.completed.count) {
            sortedTasks().filter { $0.status == .completed }.sorted {
                let a = $0.completedAt ?? .distantPast, b = $1.completedAt ?? .distantPast
                return a == b ? $0.id.uuidString < $1.id.uuidString : a > b
            }.count
        }
        measure("completed.first", expected: cached.completed.count) { WorkspaceIndex(snapshot).completed.count }
        let dates = (0..<100).map { now.addingTimeInterval(Double($0 % 25)) }
        let sum = dates.reduce(0) { $0 + cached.upcoming(at: $1).count }
        measure("upcoming.100.cached", expected: sum) {
            dates.reduce(0) { $0 + cached.upcoming(at: $1).count }
        }
    }
}
