# Changelog

## Unreleased

- Fixed rapid group-volume drags reusing an earlier snapshot or overwriting the previous drag’s final value. Each drag now completes in order before the next snapshot.
- Kept a failed group-volume gesture from dropping a later drag’s queued input.
- Added a stateful Debug mock and regression tests for clipping within one drag, starting a new drag after clipping, overlapping writes, failure recovery and inputs without drag callbacks.
- Clarified that Sonos controls per-room balancing and exact volume recovery at limits is not guaranteed. Mock results do not certify physical-speaker behavior.

## 0.3.0 — 2026-12-08

- Polished the sleep timer with native duration choices, a stable countdown, custom minutes, and clearer whole-group behavior.
- Added animated page transitions and resizing, respecting Reduce Motion.
- Clarified master volume as “All rooms,” with the current percentage and separate room sliders.
- Added an optional larger album-artwork layout.
- Added an opt-in native desktop widget in small and medium sizes, with Now Playing and independently configurable playback buttons.
- Added a one-click Basic Controls keyboard preset that preserves custom assignments.
- Simplified Shortcuts and Siri setup with a step-by-step example.
- Reworked the GitHub introduction with real SwiftUI screenshots using sample data and a shorter download/setup guide.

## 0.2.1 — 2026-12-08

- Corrected Siri setup for macOS: create a named shortcut from Roomtone’s six native actions, then ask Siri to run that name. Automatic App Shortcut phrases are not supported on Mac.
- Removed unsupported automatic phrase metadata and adjusted artifact verification and setup guidance.
- Includes all customization features below. The 0.2.0 candidate was cancelled before publication; its tag is retained for traceability.

## 0.2.0 — 2026-12-08

- Added a native Settings window with independently configurable features.
- Added opt-in global keyboard shortcuts, per-action recording, conflict reporting, a target room, and adjustable volume steps.
- Added opt-in macOS Now Playing media-key controls for play/pause and track skipping.
- Added saved speaker groups with editable membership, playback room, optional room volumes, and optional keyboard shortcuts.
- Added Apple Shortcuts actions for playback, group volume, mute, saved groups, and sleep timers, with master and per-category permissions. See 0.2.1 for the supported Siri setup on Mac.
- Added speaker-side sleep timers, custom durations, remaining time, and cancellation.
- Added favorite rooms and persistent custom ordering.
- Added 17 automated tests and built-artifact App Intents metadata verification. Hardware, Siri invocation, media-key arbitration, and live update-installation checks remain unperformed.
- Extended the notarization wait to 90 minutes after the previous release exceeded its 30-minute wait.

## 0.1.1 — 2026-12-07

- Make the temporary signing keychain discoverable on clean build runners and restore the original search list afterward.
- Preserve non-secret signing diagnostics when a release build fails.
- The initial 0.1.0 release attempt did not publish a download. Live speaker and update-installation testing remains unverified.

## 0.1.0 — 2026-12-07

- Renamed Sono to Roomtone.
- Added MIT licensing and contributor documentation.
- Integrated Sparkle with manual checks, automatic checks, and optional automatic installation.
- Added automated tests, universal builds, and signed/notarized GitHub releases.
- Initial native Sonos controller: discovery, playback, metadata, room/group volume, grouping, capability-based audio settings, and connection recovery.

Initial release for early testing. Automated tests use simulated speakers. Physical Sonos behavior and live installation of an update have not been validated.
