import Foundation

/// An immediate leading write followed by a bounded stream of latest values.
/// One request per lane can be in flight; cancellation never reorders writes.
@MainActor public final class LatestValueWriter {
    private var pending: Int?
    private var worker: Task<Void, Never>?
    private let interval: Duration
    private let write: @Sendable (Int) async throws -> Void
    private let onError: @MainActor (any Error) -> Void
    private let onIdle: @MainActor () -> Void
    public var isBusy: Bool { worker != nil }
    public init(interval: Duration = .milliseconds(120),
                write: @escaping @Sendable (Int) async throws -> Void,
                onError: @escaping @MainActor (any Error) -> Void,
                onIdle: @escaping @MainActor () -> Void = {}) {
        self.interval = interval; self.write = write; self.onError = onError; self.onIdle = onIdle
    }
    public func submit(_ value: Int) {
        pending = value
        guard worker == nil else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            while let next = pending, !Task.isCancelled {
                pending = nil
                do { try await write(next) }
                catch { pending = nil; onError(error); break }
                do { try await Task.sleep(for: interval) } catch { break }
            }
            worker = nil; onIdle()
        }
    }
    public func finish() async {
        await worker?.value
    }
}
