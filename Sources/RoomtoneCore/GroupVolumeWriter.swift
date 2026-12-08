import Foundation

/// Serializes group-volume gestures. Values coalesce within a gesture, never
/// across its boundary: the previous final write precedes the next snapshot.
/// Sonos, not this queue, calculates each room's volume from that snapshot.
@MainActor public final class GroupVolumeWriter {
    private final class Gesture {
        var pending: Int?
        var snapped = false
    }
    private var active: Gesture?
    private var queue: [Gesture] = []
    private var editing = false
    private var worker: Task<Void, Never>?
    private let interval: Duration
    private let snapshot: @Sendable () async throws -> Void
    private let write: @Sendable (Int) async throws -> Void
    private let onError: @MainActor (any Error) -> Void

    public var isBusy: Bool { worker != nil }

    public init(interval: Duration = .milliseconds(120),
                snapshot: @escaping @Sendable () async throws -> Void,
                write: @escaping @Sendable (Int) async throws -> Void,
                onError: @escaping @MainActor (any Error) -> Void) {
        self.interval = interval; self.snapshot = snapshot; self.write = write; self.onError = onError
    }

    public func begin() { editing = true; active = Gesture() }

    /// Close synchronously so an older completion cannot close a newer drag.
    /// Any queued final value remains owned by that gesture until it is sent.
    public func end() { editing = false; active = nil }

    public func submit(_ value: Int) {
        if active == nil { active = Gesture() }
        let gesture = active!
        gesture.pending = value
        if !queue.contains(where: { $0 === gesture }) { queue.append(gesture) }
        guard worker == nil else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            while let gesture = queue.first {
                guard let value = gesture.pending else { queue.removeFirst(); continue }
                gesture.pending = nil
                do {
                    if !gesture.snapped { try await snapshot(); gesture.snapped = true }
                    try await write(value)
                } catch {
                    // A failed gesture must not discard a later drag's input.
                    gesture.pending = nil
                    queue.removeFirst()
                    if active === gesture { active = nil }
                    onError(error)
                }
                try? await Task.sleep(for: interval)
            }
            worker = nil
            // Keep the baseline across pauses in an ongoing drag. Inputs without
            // begin/end callbacks (e.g. accessibility) finish when the lane idles.
            if !editing { active = nil }
        }
    }

    public func finish() async { await worker?.value }
}
