import Foundation
import Testing
@testable import RoomtoneCore

@Suite("Grouping plans") struct GroupingTests {
    @Test func addRoomJoinsCurrentCoordinator() throws {
        let plan = try GroupPlanner.plan(household: Fixtures.household, anchor: Fixtures.kitchen, memberIDs: ["A", "B", "C"])
        #expect(plan.count == 1)
        #expect(plan[0].speaker.id == "C" && plan[0].action == .join("A"))
    }
    @Test func removeMemberBecomesStandalone() throws {
        let plan = try GroupPlanner.plan(household: Fixtures.household, anchor: Fixtures.living, memberIDs: ["A"])
        #expect(plan.count == 1)
        #expect(plan[0].speaker.id == "B" && plan[0].action == .standalone)
    }
    @Test func removingCoordinatorTransfersPlaybackToRemainingRoom() throws {
        let plan = try GroupPlanner.plan(household: Fixtures.household, anchor: Fixtures.living, memberIDs: ["B"])
        #expect(plan.count == 1)
        #expect(plan[0].speaker.id == "A" && plan[0].action == .delegate("B"))
    }
    @Test func replaceEntireGroupJoinsBeforeDelegating() throws {
        let plan = try GroupPlanner.plan(household: Fixtures.household, anchor: Fixtures.living, memberIDs: ["C"])
        #expect(plan.map(\.action) == [.join("A"), .delegate("C"), .standalone])
        #expect(plan.map { $0.speaker.id } == ["C", "A", "B"])
    }
    @Test func foreignGroupKeepsItsSession() throws {
        var extra = Fixtures.kitchen; extra.id = "D"; extra.groupID = "C:1"; extra.coordinatorID = "C"
        let household = Household(speakers: Fixtures.household.speakers + [extra])
        let plan = try GroupPlanner.plan(household: household, anchor: Fixtures.living, memberIDs: ["A", "B", "C"])
        #expect(plan.map(\.action) == [.delegate("D"), .join("A")])
    }
    @Test func movingEntireForeignGroupMovesMembersFirst() throws {
        var extra = Fixtures.kitchen; extra.id = "D"; extra.groupID = "C:1"; extra.coordinatorID = "C"
        let household = Household(speakers: Fixtures.household.speakers + [extra])
        let plan = try GroupPlanner.plan(household: household, anchor: Fixtures.living, memberIDs: ["A", "B", "C", "D"])
        #expect(plan.map { $0.speaker.id } == ["D", "C"])
        #expect(plan.map(\.action) == [.join("A"), .join("A")])
    }
    @Test func rejectsEmptyUnknownAndCrossHouseholdGroups() {
        #expect(throws: SonosError.invalidGroup) { try GroupPlanner.plan(household: Fixtures.household, anchor: Fixtures.living, memberIDs: []) }
        #expect(throws: SonosError.invalidGroup) { try GroupPlanner.plan(household: Fixtures.household, anchor: Fixtures.living, memberIDs: ["unknown"]) }
        var other = Fixtures.bedroom; other.householdID = "other"
        #expect(throws: SonosError.invalidGroup) { try GroupPlanner.plan(household: Household(speakers: [Fixtures.living, other]), anchor: Fixtures.living, memberIDs: ["A", "C"]) }
    }
    @Test func staleTopologyPreventsAnyGroupingWrites() async throws {
        let transport = SimulatedTransport()
        await transport.updateTopology(Fixtures.topology.replacingOccurrences(of: "UUID=\"B\"", with: "UUID=\"NEW\""))
        let client = SonosClient(transport: transport)
        await #expect(throws: SonosError.invalidGroup) { try await client.regroup(household: Fixtures.household, anchor: Fixtures.living, memberIDs: ["A", "C"]) }
        let records = await transport.records
        #expect(!records.contains { ["SetAVTransportURI", "DelegateGroupCoordinationTo", "BecomeCoordinatorOfStandaloneGroup"].contains($0.action) })
    }
    @Test func realProviderGroupsAndUngroupsThroughSOAP() async throws {
        let transport = SimulatedTransport(); let client = SonosClient(transport: transport, discovery: FixedDiscovery())
        let initial = try await client.discover(manualHosts: [])
        let anchor = try #require(initial.rooms.first { $0.id == "A" })
        try await client.regroup(household: initial, anchor: anchor, memberIDs: ["A", "B", "C"])
        let grouped = try await client.refreshTopology(from: initial)
        #expect(grouped.members(of: try #require(grouped.rooms.first { $0.id == "A" })).count == 3)
        try await client.regroup(household: grouped, anchor: try #require(grouped.rooms.first { $0.id == "A" }), memberIDs: ["B", "C"])
        let final = try await client.refreshTopology(from: grouped)
        let kitchen = try #require(final.rooms.first { $0.id == "B" })
        #expect(Set(final.members(of: kitchen).map(\.id)) == ["B", "C"])
        let records = await transport.records
        let join = try #require(records.first { $0.action == "SetAVTransportURI" })
        #expect(join.host == "192.168.1.12" && join.body?.value("CurrentURI") == "x-rincon:A")
        let handoff = try #require(records.first { $0.action == "DelegateGroupCoordinationTo" })
        #expect(handoff.host == "192.168.1.10" && handoff.body?.value("RejoinGroup") == "0")
    }
}
