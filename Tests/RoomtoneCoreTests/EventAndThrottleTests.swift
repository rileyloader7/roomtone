import Foundation
import Testing
@testable import RoomtoneCore

@Suite("Event callbacks and volume throttling") struct EventAndThrottleTests {
    private var body: String { "<e:propertyset xmlns:e=\"urn:schemas-upnp-org:event-1-0\"><e:property><GroupVolume>24</GroupVolume></e:property></e:propertyset>" }
    private func request(path: String = "/events/token") -> Data {
        Data("NOTIFY \(path) HTTP/1.1\r\nNT: upnp:event\r\nNTS: upnp:propchange\r\nSID: uuid:test\r\nSEQ: 1\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)".utf8)
    }
    @Test func parsesSplitNotifyAndRejectsWrongMethod() throws {
        let data = request()
        #expect(try EventRequest.parse(data.prefix(40)) == nil)
        #expect(try EventRequest.parse(data.dropLast(5)) == nil)
        let event = try #require(try EventRequest.parse(data))
        #expect(event.sid == "uuid:test" && event.path == "/events/token" && event.sequence == 1)
        let invalid = Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "NOTIFY", with: "POST").utf8)
        #expect(throws: SonosError.invalidXML) { try EventRequest.parse(invalid) }
    }
    @Test func rejectsHugeOrAmbiguousEventBodies() {
        #expect(throws: SonosError.invalidXML) { try EventRequest.parse(Data(repeating: 1, count: 262_145)) }
        let duplicate = String(decoding: request(), as: UTF8.self).replacingOccurrences(of: "NT: upnp:event", with: "NT: upnp:event\r\nNT: other")
        #expect(throws: SonosError.invalidXML) { try EventRequest.parse(Data(duplicate.utf8)) }
        let negative = String(decoding: request(), as: UTF8.self).replacingOccurrences(of: "Content-Length: \(body.utf8.count)", with: "Content-Length: -1")
        #expect(throws: SonosError.invalidXML) { try EventRequest.parse(Data(negative.utf8)) }
    }
    @Test @MainActor func rapidSliderChangesKeepFinalValueAndSerializeWrites() async throws {
        let sink = SlowSink()
        var failed = false
        let writer = LatestValueWriter(interval: .milliseconds(10), write: { try await sink.write($0) }, onError: { _ in failed = true })
        writer.submit(1)
        try await Task.sleep(for: .milliseconds(5))
        for value in 2...100 { writer.submit(value) }
        await writer.finish()
        let values = await sink.values
        #expect(values.first == 1 && values.last == 100)
        #expect(values.count == 2)
        #expect(await sink.maximumConcurrent == 1)
        #expect(!writer.isBusy && !failed)
    }
    @Test @MainActor func errorsAreReportedAndNewGestureCanRecover() async {
        var errors = 0
        let writer = LatestValueWriter(interval: .milliseconds(1), write: { _ in throw SonosError.unavailable }, onError: { _ in errors += 1 })
        writer.submit(20); await writer.finish()
        writer.submit(30); await writer.finish()
        #expect(errors == 2 && !writer.isBusy)
    }
}

private actor SlowSink {
    var values: [Int] = []
    var active = 0
    var maximumConcurrent = 0
    func write(_ value: Int) async throws {
        active += 1; maximumConcurrent = max(active, maximumConcurrent)
        try await Task.sleep(for: .milliseconds(20))
        values.append(value); active -= 1
    }
}
