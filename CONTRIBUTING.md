# Contributing to Roomtone

Roomtone is free to use and MIT licensed. Bug fixes, accessibility improvements, tests, documentation, and carefully scoped features are welcome. Contributions are made under the project's MIT licence; no separate contributor agreement is required.

## Start here

1. Fork the repository and create a branch for one change.
2. Open `Roomtone.xcodeproj` using Xcode 26 or later and select the Roomtone scheme.
3. Run `swift test` for protocol tests and ⌘U for the complete Xcode target.
4. Use the Debug argument `--mock` to develop without speakers. Release builds always use real devices.
5. Submit a pull request describing the behavior, why it matters, and how you checked it. Include interface screenshots when useful.

See [development and troubleshooting](Documentation/Development.md) for signing and build instructions.

The Xcode app, widget, shared and test folders are synchronized. New Swift files in `Sources/RoomtoneApp` and `Tests/RoomtoneCoreTests` are picked up automatically. The protocol package remains in `Sources/RoomtoneCore`.

## Design and scope

Keep Roomtone compact and native: SwiftUI, system typography, SF Symbols, adaptive materials, and accessible controls. Prefer proven Sonos group operations, capability checks, and recovery over device-specific guesses. Avoid accounts, telemetry, paywalls, streaming authentication, music browsing, and queue management.

If you report a hardware issue, include macOS version, Roomtone version, speaker model/firmware, playback source, grouping arrangement, and steps to reproduce. Redact serial numbers, household IDs, IP addresses, and private music URLs from shared logs. Distinguish simulated tests from physical-device checks.

Pull requests run without signing credentials. Only maintainers can publish official signed releases. Discuss large features in an issue before committing substantial time.

## Updates and forks

Sparkle is pinned in the Xcode project and `Package.resolved`. Update it deliberately and test the complete updater flow. Forks distributing their own builds must use their own bundle identifier, repository/feed, and signing keys; see [Releasing](Documentation/Releasing.md).

Be respectful, discuss code rather than people, and help maintain a welcoming project.
