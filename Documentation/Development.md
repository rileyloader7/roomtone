# Developing Roomtone

A free, open-source macOS menu bar controller for Sonos. SwiftUI, SF Symbols, system materials, and direct local UPnP/SOAP control. No accounts, subscriptions, or backend.

[![Build and test](https://github.com/rileyloader7/roomtone/actions/workflows/ci.yml/badge.svg)](https://github.com/rileyloader7/roomtone/actions/workflows/ci.yml) · [MIT licence](../LICENSE) · [Contributing](../CONTRIBUTING.md) · [Releases](https://github.com/rileyloader7/roomtone/releases)

## Downloads and updates

Download published builds from [GitHub Releases](https://github.com/rileyloader7/roomtone/releases/latest). The release workflow produces a universal app for Apple silicon and Intel Macs, signed with Developer ID and notarized by Apple before publication. Unzip the download and move **Roomtone.app** to **Applications**.

Roomtone is an early release. Automated tests use simulated speakers; physical Sonos behavior and live installation of an update have not been validated.

Official builds use [Sparkle](https://sparkle-project.org/) for automatic update checks. The settings menu includes **Check for Updates…**, **Check for Updates Automatically**, and an optional **Install Updates Automatically** switch. Downloads are verified with an Ed25519 signature. Update checks are enabled by default; automatic installation is opt-in. System profiling is disabled.

GitHub hosts both downloads and the update feed. Local development builds leave the feed/key unset and do not start the updater or show inactive update controls. See [release setup](Releasing.md) to publish signed versions.

## Run locally

Requires macOS 14 or later. Building the application requires Xcode 26 or later; it was built and tested with Xcode 27.2 / Swift 6.4.2. Liquid Glass playback controls are used on macOS 26 and later, with native bordered controls on older systems.

1. Open `Roomtone.xcodeproj` in Xcode.
2. Select the **Roomtone** scheme and **My Mac** destination.
3. Under **Signing & Capabilities**, choose your development team on **both Roomtone and RoomtoneWidget** and, if necessary, unique bundle identifiers. Keep the widget identifier prefixed by the app identifier. Both targets must use the same team-prefixed app group in their entitlements and Info.plist. A consistent Apple-issued signing identity gives macOS Local Network privacy a stable application identity.
4. Press **⌘R**. Click the speaker icon in the menu bar. Roomtone has no persistent Dock icon or main window.
5. Allow **Local Network** access when macOS asks. Use the same network as your Sonos speakers.
6. Select a room. Start music using Spotify or the Sonos app, then control that session from Roomtone.

For reliable Local Network permission persistence and Launch at Login, build with your development signing identity, copy the app to `/Applications`, and run it there. No paid Sonos API, account, server, or subscription is needed. Xcode downloads the pinned Sparkle dependency on the first build.

Command-line build:

```sh
xcodebuild -project Roomtone.xcodeproj -scheme Roomtone \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath .build/xcode \
  CODE_SIGNING_ALLOWED=NO build
# Choose a development team in Xcode to run with sandbox and widget access.
```

## Controls

- The master slider and mute button control the selected room’s **entire playback group**. Selecting a grouped room still sends transport commands to the coordinator.
- Previous, play/pause (or stop for streams that cannot pause), and next follow the session’s advertised actions. TV and line-in transport controls are disabled.
- **Group Speakers** changes group membership when you press **Done**. Individual room and group volume changes apply immediately. At least one room must remain selected. Moving a room away from an existing group preserves the session of rooms left behind where Sonos supports coordinator delegation.
- **Audio Settings** controls the selected room, rather than its group coordinator. Bass, treble, and loudness are probed individually. Home theater models are additionally probed for Night Sound and Speech Enhancement. Newer speakers use `SpeechEnhanceEnabled` when available; older models use `DialogLevel`.
- **Reset Equaliser** sets supported bass/treble controls to zero and loudness to on. It leaves Night Sound and Speech Enhancement as they are.
- **Settings…** opens a native window for General, Controls, Rooms, Groups, and Shortcuts & Siri. Launch at Login, remembered room selection, and automatic updates are configurable there. The small menu also includes rediscovery, manual IP connection, Local Network Settings, About, and Quit.
- **Keyboard shortcuts** are opt-in and configurable per action. Choose a fixed room or the selected room, record combinations, and set the volume step. Saved groups can have their own shortcut.
- **Media keys** are opt-in and use macOS Now Playing for the selected room. macOS chooses the active media app. Play/pause and each skip direction can be enabled separately; system volume keys continue to control the Mac. No Accessibility or Input Monitoring permission is requested.
- **Saved Groups** recalls a set of rooms using the saved playback room’s session. Keep current volumes or explicitly restore saved per-room levels. Saving/editing a preset never changes the speakers. Unavailable rooms prevent the apply operation before grouping begins.
- **Sleep Timer** configures a timer on the Sonos group coordinator for 1–1439 minutes. It keeps working when Roomtone quits or the Mac sleeps. You can replace or cancel it and customize the default duration.
- **Favorites and ordering** use stable room identifiers. Star rooms in their context menu or Settings, then move them with the accessible arrow buttons. Either ordering option can be disabled without losing its saved choices.
- **Apple Shortcuts and Siri** expose six native actions. They are disabled by default; enable the master switch and allowed action categories in Settings. Actions remain listed when disabled but reject execution. See the [customization guide](Customization.md) for setup, examples, and limitations.

## Discovery and recovery

Roomtone sends SSDP M-SEARCH on every active multicast-capable IPv4 interface and receives unicast responses. It retrieves each household’s topology, then resolves model information and advertised service URLs from device descriptions. Bonded surrounds, subwoofers, and invisible stereo members remain in the internal topology but never appear as independently selectable rooms.

Discovery runs at startup and periodically, with network-path and sleep/wake recovery. Room identity follows the Sonos UUID, not its IP address. Previously known endpoints and explicitly entered IP addresses supplement multicast discovery. Manual IPs are saved only after a Sonos device at that address is verified.

GENA subscriptions cover transport, group rendering, selected-room rendering, topology, and device properties. Roomtone hosts a small local callback listener, renews subscriptions, and unsubscribes when changing targets. Events trigger coalesced reads. Polling remains active as a fallback: roughly every 2 seconds with the popover open and every 8 seconds in the background. Topology is refreshed periodically and after grouping; discovery runs about once a minute. These are target intervals plus request time, not hard real-time guarantees.

Volume updates are optimistic in the UI, serialized, and throttled to at most one write per 120 ms plus network latency. Intermediate values are coalesced within each drag; its final value is sent before the next drag takes a snapshot. Group changes use `SnapshotGroupVolume` followed by `SetGroupVolume`, leaving per-room balancing to Sonos. A continuous drag retains one snapshot even across pauses; a new drag snapshots the current levels. Exact balance recovery at volume limits is not guaranteed. See [group-volume behavior and mock test results](GroupVolume.md). Failed writes show a dismissible message, and subsequent reads reconcile the displayed value.

## Network permissions and troubleshooting

- **No speakers:** Check **System Settings → Privacy & Security → Local Network → Roomtone**. Try Rediscover Speakers or Connect by IP Address. The IP is available in the Sonos app’s system information.
- **Manual IP succeeds but discovery fails:** Multicast SSDP is likely filtered. Guest Wi-Fi, client isolation, VPNs, and VLAN boundaries can prevent discovery. Roomtone does not change router configuration.
- **Updates appear after a delay:** A firewall may be blocking inbound UPnP event callbacks. Polling continues to work. Allow Roomtone’s incoming connections if you want callbacks.
- **A speaker or action is unavailable:** Keep the official Sonos app available for setup, firmware updates, service authentication, and source selection. Local control differs by firmware, source, and model; a SOAP fault is surfaced instead of pretending a command worked.
- **Grouping reports an error:** A multi-speaker operation can partially succeed. Roomtone refreshes the actual topology; review the room selection before trying again. It never attempts to undo unrelated external changes automatically.
- **Launch at Login requires approval:** Use the settings menu’s **Allow in Login Items…** action. Enable the installed, signed copy you intend to use.

The app sandbox enables outgoing and incoming network connections. `NSLocalNetworkUsageDescription` explains local access. ATS allows local networking and HTTP for private/link-local IPv4 ranges because Sonos’s local SOAP service normally uses port 1400. TLS certificate checks are not bypassed. macOS does not require the iOS multicast entitlement for SSDP.

## Development without speakers

The real `SonosClient` is the default in every build. Mock data is available only in **Debug** and SwiftUI previews:

```sh
open .build/xcode/Build/Products/Debug/Roomtone.app --args --mock
# Force dark appearance for the mock app only:
open .build/xcode/Build/Products/Debug/Roomtone.app --args --mock --dark
```

First quit any running copy of Roomtone. Alternatively add `--mock` in Xcode’s **Edit Scheme → Run → Arguments**. The development popover says **Preview**, uses an isolated preferences domain, and never scans or contacts speakers. Global hotkeys, Now Playing registration, login-item changes, and automatic updates are suppressed in mock mode. Release builds compile the mock provider out and ignore these arguments.

## Test

Run **⌘U** in the Roomtone Xcode scheme, or:

```sh
swift test
```

The package test suite uses real parsers, command construction, group planning, and the production `SonosClient` with a simulated HTTP transport. Debug tests also exercise the production `GroupVolumeWriter` against a stateful `MockSonosProvider`, including clipping and overlapping drag lifetimes. It does not require or change a Sonos system. The test target is also included in the shared Xcode scheme. Release tooling tests run with `python3 -m unittest discover -s Scripts/tests -v`. GitHub Actions runs these checks and builds both Mac architectures for pull requests and pushes to `main`.

See [verification results](Verification.md) for executed checks and the separate physical-hardware checklist. Passing these tests is not a claim that every Sonos model or firmware has been hardware-certified.

## Source layout

| Location | Responsibility |
| --- | --- |
| `Sources/RoomtoneCore/Models.swift` | Sendable models and provider protocol |
| `Sources/RoomtoneCore/Discovery.swift` | IPv4 address validation and SSDP sockets |
| `Sources/RoomtoneCore/XML.swift` | Bounded XML parsing, topology, metadata, descriptions |
| `Sources/RoomtoneCore/SOAP.swift` | Injectable HTTP transport, SOAP envelopes and faults |
| `Sources/RoomtoneCore/SonosClient.swift` | Real Sonos service operations and discovery |
| `Sources/RoomtoneCore/Grouping.swift` | Coordinator-aware, testable group plans |
| `Sources/RoomtoneCore/Events.swift` | Local event server, subscriptions, renewal, validation |
| `Sources/RoomtoneCore/LatestValueWriter.swift` | Ordered, coalescing individual-volume and audio writes |
| `Sources/RoomtoneCore/GroupVolumeWriter.swift` | Serialized group gestures with one snapshot per drag |
| `Sources/RoomtoneCore/MockSonosProvider.swift` | Debug-only stateful provider for previews and regression tests |
| `Sources/RoomtoneApp/RoomtoneStore.swift` | Main-actor observable state and recovery |
| `Sources/RoomtoneApp/` | SwiftUI scenes, popover pages, artwork cache, preview setup |
| `Tests/RoomtoneCoreTests/` | Automated protocol and concurrency checks |
| `Configuration/` | Info.plist and app sandbox entitlements |
| `Resources/` | App icon asset catalog; menu bar and interface use SF Symbols |

The Xcode project includes the core as a local Swift package and pins Sparkle 2.10.1. App and test source folders are synchronized with Xcode; new files are included automatically. The app icon can be regenerated with `swift Scripts/generate-icon.swift Resources/Assets.xcassets/AppIcon.appiconset`.

Roomtone intentionally contains no music browsing, queue management, streaming authentication, telemetry, or remote backend. Preferences remain in the local application container. Artwork may be fetched from an HTTP(S) address supplied by a speaker; it has bounded memory/disk caches and a native fallback image. Official builds also contact GitHub for enabled update checks and downloads; GitHub receives ordinary network request information such as the IP address. You can disable update checks in the app.

Roomtone's code is [MIT licensed](../LICENSE). Sparkle and its bundled components retain their own [licence notices](../Sources/RoomtoneApp/ThirdPartyNotices.txt), included inside the app. Bug reports and pull requests are welcome.

See [protocol and platform references](References.md). Roomtone is independent software and is not affiliated with Sonos, Inc.

## Widget development and screenshots

The host publishes a bounded JSON snapshot into `$(DEVELOPMENT_TEAM).io.github.rileyloader7.Roomtone.shared`. The WidgetKit extension reads it without network access. Shared `AudioPlaybackIntent` definitions route widget actions into the host’s command gate. Choose the same signing team for both targets to test installation and container access. Unsigned builds compile but cannot validate widget registration or sandbox access. Developer ID releases use Apple’s supported team-prefixed macOS app groups without a provisioning profile. See [Apple’s app-group guidance](https://developer.apple.com/documentation/xcode/accessing-app-group-containers).

To regenerate documentation screenshots, build Debug and run its executable with `--mock --export-previews /absolute/output/directory`. This uses isolated preferences and simulated speakers only; it renders native SwiftUI views offscreen in dark appearance. It does not start discovery, global controls, widgets, login items or updates. WindowServer material effects can differ from these offscreen previews. Release builds omit the exporter and mock artwork.
