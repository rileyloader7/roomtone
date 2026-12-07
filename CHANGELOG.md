# Changelog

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
