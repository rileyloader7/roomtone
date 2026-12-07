import AppKit
import SwiftUI
import WidgetKit
import RoomtoneCore

struct RoomtoneEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}
struct RoomtoneTimeline: TimelineProvider {
    func placeholder(in context: Context) -> RoomtoneEntry { .init(date: Date(), snapshot: .init()) }
    func getSnapshot(in context: Context, completion: @escaping (RoomtoneEntry) -> Void) {
        completion(.init(date: Date(), snapshot: WidgetStorage.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RoomtoneEntry>) -> Void) {
        let now = Date(), value = WidgetStorage.read()
        let expiry = max(now.addingTimeInterval(1), value.updatedAt.addingTimeInterval(300))
        completion(Timeline(entries: [.init(date: now, snapshot: value), .init(date: expiry, snapshot: value)], policy: .after(now.addingTimeInterval(300))))
    }
}
struct RoomtoneWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RoomtoneEntry
    private var value: WidgetSnapshot { entry.snapshot }
    var body: some View {
        Group {
            if value.enabled {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 5) {
                        Image(systemName: value.memberCount > 1 ? "hifispeaker.2.fill" : "hifispeaker.fill")
                        Text(value.roomName + (value.memberCount > 1 ? " + \(value.memberCount - 1)" : "")).lineLimit(1)
                        Spacer(minLength: 0)
                    }.font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        artwork.frame(width: family == .systemMedium ? 72 : 38, height: family == .systemMedium ? 72 : 38)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(value.title).font(.headline).lineLimit(2)
                            Text(value.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 15) {
                        if family == .systemMedium { playbackButton("Previous", symbol: "backward.fill", label: "Previous track") }
                        playbackButton(value.primaryAction, symbol: value.playing ? (value.primaryAction == "Stop" ? "stop.fill" : "pause.fill") : "play.fill", label: value.primaryAction)
                        if family == .systemMedium { playbackButton("Next", symbol: "forward.fill", label: "Next track") }
                        Spacer(minLength: 0)
                        if family == .systemMedium {
                            Text(value.memberCount > 1 ? "All rooms · \(value.volume)%" : "\(value.volume)%").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if let error = value.error {
                        Text(error).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    } else if !value.connected || !value.isFresh(at: entry.date) {
                        Text("Open Roomtone to reconnect").font(.caption2).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 3) { Text("Updated"); Text(value.updatedAt, style: .relative) }
                            .font(.system(size: 9)).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Roomtone", systemImage: "speaker.wave.2.fill").font(.headline)
                    Text("Enable the desktop widget in Roomtone Settings.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }.containerBackground(.fill.tertiary, for: .widget)
    }
    @ViewBuilder private var artwork: some View {
        if let data = value.artwork, let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFill() }
        else { RoundedRectangle(cornerRadius: 7).fill(.quaternary).overlay { Image(systemName: value.source == "TV" ? "tv" : "music.note").foregroundStyle(.secondary) } }
    }
    private func playbackButton(_ command: String, symbol: String, label: String) -> some View {
        Button(intent: WidgetPlaybackIntent(roomID: value.roomID, command: command)) {
            Image(systemName: symbol).frame(width: 20, height: 20)
        }.buttonStyle(.plain).accessibilityLabel(label)
            .disabled(!value.canControl(command, at: entry.date))
    }
}
@main struct RoomtoneWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStorage.kind, provider: RoomtoneTimeline()) { entry in
            RoomtoneWidgetView(entry: entry)
        }
        .configurationDisplayName("Roomtone")
        .description("Now Playing and playback controls for your selected Sonos room or group.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
