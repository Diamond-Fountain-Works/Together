import Foundation

/// Read-only projections of one published snapshot. The engine owns the lifetime.
@MainActor public final class WorkspaceIndex {
    private let snapshot: DomainSnapshot
    public init(_ snapshot: DomainSnapshot) { self.snapshot = snapshot }

    // Canonical UUID text uses the same byte order. Avoid formatting twice per comparison.
    private static func precedes(_ lhs: UUID, _ rhs: UUID) -> Bool {
        var a = lhs.uuid, b = rhs.uuid
        return memcmp(&a, &b, MemoryLayout<uuid_t>.size) < 0
    }
    // Sort only the date and identity. Moving full rows repeatedly also moves
    // titles, notes and recurrence metadata on every swap.
    private func orderedTasks(completed: Bool) -> [TodoTask] {
        let tasks = snapshot.tasks
        var order: [(date: Date, id: UUID)] = []
        order.reserveCapacity(tasks.count)
        for task in tasks.values where task.deletedAt == nil && (task.status == .completed) == completed {
            let date = completed ? task.completedAt ?? .distantPast : task.dueAt ?? .distantFuture
            order.append((date, task.id))
        }
        order.sort {
            if $0.date == $1.date { return Self.precedes($0.id, $1.id) }
            return completed ? $0.date > $1.date : $0.date < $1.date
        }
        var rows: [TodoTask] = []
        rows.reserveCapacity(order.count)
        for key in order {
            if let row = tasks[key.id] { rows.append(row) }
        }
        return rows
    }
    public private(set) lazy var pending = orderedTasks(completed: false)
    public private(set) lazy var completed = orderedTasks(completed: true)
    // Undated rows sort at distantFuture. Share the pending buffer unless an
    // imported date at or beyond that sentinel interleaves with undated rows.
    private lazy var dated: ArraySlice<TodoTask> = {
        let rows = pending
        guard let first = rows.firstIndex(where: { $0.dueAt == nil }) else { return rows[...] }
        if rows[first...].contains(where: { $0.dueAt != nil }) {
            return rows.filter { $0.dueAt != nil }[...]
        }
        return rows[..<first]
    }()
    public func upcoming(at now: Date) -> ArraySlice<TodoTask> {
        var low = 0, high = dated.count
        while low < high {
            let middle = low + (high - low) / 2
            if let due = dated[middle].dueAt, due > now { high = middle }
            else { low = middle + 1 }
        }
        return dated[low...]
    }

    public private(set) lazy var grants = snapshot.grants.values.sorted {
        if $0.grantedOn != $1.grantedOn { return $0.grantedOn > $1.grantedOn }
        if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
        return Self.precedes($0.id, $1.id)
    }
    public private(set) lazy var latest = snapshot.grants.values.max { $0.createdAt < $1.createdAt }
    private lazy var balances = snapshot.grantBalances()
    public func balance(for grant: UUID) -> GrantBalance {
        balances[grant] ?? snapshot.balance(for: grant)
    }
    public private(set) lazy var remaining = snapshot.grants.keys.reduce(0) { $0 + balance(for: $1).remaining }
}
