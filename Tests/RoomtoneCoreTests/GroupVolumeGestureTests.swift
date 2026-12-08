import Foundation
import Testing
@testable import RoomtoneCore

#if DEBUG
/// Exercises the production slider queue against a stateful, explicitly simplified
/// mock coordinator. Exact numbers below describe this fake, not Sonos firmware.
@Suite("Group volume clipping and gesture boundaries") @MainActor struct GroupVolumeGestureTests {
    private let room = MockSonosProvider.rooms[0]
    private func provider() -> MockSonosProvider { MockSonosProvider(volumes: ["living": 20, "kitchen": 60, "bedroom": 17]) }
    private func writer(_ provider: MockSonosProvider, gate: FirstWriteGate? = nil,
                        onError: @escaping @MainActor (any Error) -> Void = { Issue.record("Unexpected write error: \($0)") }) -> GroupVolumeWriter {
        let room = room
        return GroupVolumeWriter(interval: .zero, snapshot: { try await provider.snapshotGroupVolume(on: room) }, write: { value in
            if let gate { try await gate.waitOnce() }
            try await provider.setGroupVolume(value, on: room)
        }, onError: onError)
    }
    private func levels(_ provider: MockSonosProvider) async throws -> [Int] {
        var result: [Int] = []
        for room in MockSonosProvider.rooms { result.append(try await provider.volume(for: room)) }
        return result
    }
    @Test func continuousDragPastCapAndBackRestoresOriginalMockLevels() async throws {
        let provider = provider()
        let control = self.writer(provider)
        control.begin(); control.submit(80); await control.finish()
        #expect(try await levels(provider) == [40, 100, 17])
        #expect(try await provider.playback(for: room).volume == 70)
        control.submit(40); control.end(); await control.finish()
        #expect(try await levels(provider) == [20, 60, 17])
        #expect(await provider.volumeEvents == [.snapshot(["living": 20, "kitchen": 60]), .volume(80), .volume(40)])
    }
    @Test func releaseAtCapThenDragBackUsesCurrentMockBalance() async throws {
        let provider = provider()
        let writer = self.writer(provider)
        writer.begin(); writer.submit(80); writer.end(); await writer.finish()
        #expect(try await levels(provider) == [40, 100, 17])
        writer.begin(); writer.submit(40); writer.end(); await writer.finish()
        #expect(try await levels(provider) == [23, 57, 17])
        #expect(await provider.volumeEvents == [.snapshot(["living": 20, "kitchen": 60]), .volume(80), .snapshot(["living": 40, "kitchen": 100]), .volume(40)])
    }
    @Test func inputWithoutDragCallbacksTakesFreshSnapshotAfterIdle() async throws {
        let provider = provider()
        let writer = writer(provider)
        writer.submit(80); await writer.finish()
        writer.submit(40); await writer.finish()
        #expect(try await levels(provider) == [23, 57, 17])
        #expect(await provider.volumeEvents == [.snapshot(["living": 20, "kitchen": 60]), .volume(80), .snapshot(["living": 40, "kitchen": 100]), .volume(40)])
    }
    @Test func newDragWaitsForInFlightWriteThenTakesFreshSnapshot() async throws {
        let provider = provider(), gate = FirstWriteGate()
        let writer = writer(provider, gate: gate)
        writer.begin(); writer.submit(80)
        await gate.waitUntilEntered()
        writer.end(); writer.begin(); writer.submit(40); writer.end()
        await gate.release(); await writer.finish()
        #expect(try await levels(provider) == [23, 57, 17])
        #expect(await provider.volumeEvents == [.snapshot(["living": 20, "kitchen": 60]), .volume(80), .snapshot(["living": 40, "kitchen": 100]), .volume(40)])
    }
    @Test func endingDragKeepsItsFinalPendingValueWhenAnotherDragStarts() async throws {
        let provider = provider(), gate = FirstWriteGate()
        let writer = writer(provider, gate: gate)
        writer.begin(); writer.submit(80); await gate.waitUntilEntered()
        writer.submit(85); writer.submit(90); writer.end()
        writer.begin(); writer.submit(40); writer.end()
        await gate.release(); await writer.finish()
        #expect(try await levels(provider) == [25, 55, 17])
        #expect(await provider.volumeEvents == [.snapshot(["living": 20, "kitchen": 60]), .volume(80), .volume(90), .snapshot(["living": 45, "kitchen": 100]), .volume(40)])
    }
    @Test func failedOldDragDoesNotDiscardNextDragsValue() async throws {
        let provider = provider(), gate = FirstWriteGate(fail: true)
        var errors = 0
        let writer = writer(provider, gate: gate, onError: { _ in errors += 1 })
        writer.begin(); writer.submit(80); await gate.waitUntilEntered()
        writer.end(); writer.begin(); writer.submit(60); writer.end()
        await gate.release(); await writer.finish()
        #expect(errors == 1)
        #expect(try await levels(provider) == [30, 90, 17])
        #expect(await provider.volumeEvents == [.snapshot(["living": 20, "kitchen": 60]), .snapshot(["living": 20, "kitchen": 60]), .volume(60)])
    }
}

/// Handshake-controlled suspension: regression tests never depend on sleep timing.
private actor FirstWriteGate {
    private let fail: Bool
    private var entered = false
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    init(fail: Bool = false) { self.fail = fail }
    func waitOnce() async throws {
        guard !entered else { return }
        entered = true; enteredWaiter?.resume(); enteredWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        if fail { throw SonosError.unavailable }
    }
    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiter = $0 }
    }
    func release() { releaseWaiter?.resume(); releaseWaiter = nil }
}
#endif
