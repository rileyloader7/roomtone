import Foundation

public struct GroupOperation: Sendable, Equatable {
    public enum Action: Sendable, Equatable { case join(String), standalone, delegate(String) }
    public let speaker: Speaker
    public let action: Action
}

public enum GroupPlanner {
    /// A pure plan makes coordinator handoff and foreign-group preservation testable.
    public static func plan(household: Household, anchor: Speaker, memberIDs: Set<String>) throws -> [GroupOperation] {
        let current = household.members(of: anchor)
        let eligible = household.rooms.filter { $0.householdID == anchor.householdID }
        guard !memberIDs.isEmpty, memberIDs.isSubset(of: Set(eligible.map(\.id))) else { throw SonosError.invalidGroup }
        let coordinator = try household.coordinator(for: anchor)
        let currentIDs = Set(current.map(\.id))
        var operations: [GroupOperation] = []
        var remaining = Dictionary(grouping: eligible, by: \.groupID)
        // Move ordinary rooms before a foreign coordinator. If its old group has
        // rooms staying behind, hand its session to one of those rooms first.
        let additions = eligible.filter { memberIDs.contains($0.id) && !currentIDs.contains($0.id) }.sorted {
            let lhs = $0.id == $0.coordinatorID; let rhs = $1.id == $1.coordinatorID
            return lhs == rhs ? $0.id < $1.id : !lhs
        }
        for room in additions {
            remaining[room.groupID]?.removeAll { $0.id == room.id }
            if room.id == room.coordinatorID, let successor = remaining[room.groupID]?.first {
                operations.append(.init(speaker: room, action: .delegate(successor.id)))
            }
            operations.append(.init(speaker: room, action: .join(coordinator.id)))
        }
        if !memberIDs.contains(coordinator.id) {
            guard let successor = eligible.first(where: { memberIDs.contains($0.id) && currentIDs.contains($0.id) })
                    ?? eligible.first(where: { memberIDs.contains($0.id) }) else { throw SonosError.invalidGroup }
            operations.append(.init(speaker: coordinator, action: .delegate(successor.id)))
        }
        for room in current where !memberIDs.contains(room.id) && room.id != coordinator.id {
            operations.append(.init(speaker: room, action: .standalone))
        }
        return operations
    }
}
