# Verification

Date: 8 December 2026. Build environment: Xcode 27.2, Swift 6.4.2, macOS SDK 27.2. Deployment target: macOS 14.

**Published 0.3.0:** The [release workflow](https://github.com/rileyloader7/roomtone/actions/runs/47936937775) passed all checks, Developer ID signing, Apple notarization, stapling, Gatekeeper assessment and Sparkle signature verification. [Download the release](https://github.com/rileyloader7/roomtone/releases/tag/v0.3.0).

The published 0.3.0 ZIP was independently downloaded and checked on the development Mac: SHA-256 checksum, Ed25519 update signature, strict nested code signatures, stapled notarization ticket, Gatekeeper, both widget architectures, host/extension App Intent metadata, matching 0.3.0 (3000) versions and matching signed shared-container entitlements all passed. The widget has no network entitlement. The downloaded app was not installed or launched. Live speakers, Siri and widget actions, and a live update installation were not exercised.

**Previous 0.2.1 release:** The [signed release workflow](https://github.com/rileyloader7/roomtone/actions/runs/47928640501) completed successfully, including all automated checks, universal build, Developer ID signing, Apple notarization, stapling, Gatekeeper assessment and independent Sparkle signature verification. The [release](https://github.com/rileyloader7/roomtone/releases/tag/v0.2.1) includes the app ZIP, appcast, checksum and MIT licence.

The downloaded archive was independently verified again on the development Mac. The Applications copy already reported 0.2.1 (2001); all 64 regular bundle files and framework symlinks matched the published app, and signature/Gatekeeper checks passed. The assistant did not replace or launch that installed copy, invoke a speaker action, or deliberately exercise a live update installation. The observed installed version is not a controlled Sparkle A-to-B test.

## Unreleased group-volume checks

On 8 December 2026, **67 Swift tests across 10 suites** passed in both Swift Package Manager and the Xcode Debug test action. The app and widget compiled without launching the application. All speaker-related tests used fixtures or mocks; no physical speakers were contacted.

Six new tests exercise the production group-volume queue with the Debug mock provider. They cover returning within one continuous drag, releasing at the cap and starting a new drag, rapid re-grabbing during an in-flight write, preserving the previous drag's final pending value, an older write failing while a newer drag is queued, and input without drag callbacks. Three timing tests failed against the extracted previous implementation and passed after the queue fix.

The mock scales snapshotted levels proportionally, rounds and clamps each room independently. It is deliberately not a Sonos firmware emulator. The [documented 20/60 test outcomes](GroupVolume.md) describe that model only. Exact clipping and balance recovery on physical speakers remain unverified. This source change is on `main`; it is not included in the published 0.3.0 binary.

## 0.3.0 checks

On 8 December 2026, **61 Swift tests across 9 suites** passed in both Swift Package Manager and Xcode. **11 Python release-tool tests** passed. Debug and universal Release builds include the native WidgetKit extension; artifact checks confirm both architectures, matching versions/shared-container identifiers, six Shortcuts actions, and hidden widget playback intents in both targets. No intent was executed.

New automated coverage checks preference migration, the Basic Controls preset, preservation of custom keys and group conflicts, widget control gates for disabled/disconnected/stale/unsupported sessions, corrupt or oversized widget snapshots, and host/widget entitlement expansion. Existing mock-provider tests cover group-volume snapshot sequencing and coordinator routing.

Desktop widget registration, signed shared-container access, interactive widget actions, animated navigation on a live installation, and the live Sparkle update path still require manual validation. No physical Sonos commands were sent for this update. Documentation previews use simulated rooms and fictional track data only.

## Automated checks

**Roomtone 0.2 series checks:** 56 tests across 8 suites passed through both Swift Package Manager and the shared Xcode scheme with Sparkle 2.10.1. Debug and universal Release builds succeeded. The built Release artifact contains six App Intents, optional room parameters, and both entity queries; `Scripts/verify-intents.py` checks that metadata without launching the app or executing an action. Siri on Mac runs user-created shortcuts by name; automatically installed App Shortcut phrases are not supported. Ten Python release-tool tests passed, covering version ordering, publication guards, appcast XML, keys, repository names, private-file permissions, and restoration of the keychain search list after a signing setup failure. Earlier validation used the real Sparkle signing tool on a disposable fixture; independent CryptoKit verification accepted it and rejected a tampered copy.

The original controller build (then named Sono) passed 36 tests, built for Apple silicon and Intel, and passed ad hoc code-signature verification. The renamed Roomtone Release app also built successfully for both `arm64` and `x86_64`, with Sparkle and third-party licence notices embedded. GitHub Actions repeats the tests and universal build on its hosted macOS runner; current results appear in the repository’s Actions tab.

Release credentials are configured in the repository’s encrypted `release` environment. A local universal Roomtone 0.1.0 build and all nested Sparkle components passed Developer ID signing and strict signature verification. Apple accepted that local app, and stapling and Gatekeeper verification succeeded. The release workflow requires Apple acceptance, stapling, Gatekeeper verification, and an independently verified Sparkle signature before publishing each version.

The [0.1.1 release run](https://github.com/rileyloader7/roomtone/actions/runs/47802237458) passed all automated tests, the universal build, and Developer ID signing, but timed out after waiting 30 minutes for Apple and did not publish. The 0.1.0 attempt failed during CI signing; 0.1.1 fixed keychain discovery and preserved signing diagnostics. The 0.2.0 workflow permits a 90-minute notarization wait within a 120-minute release job. Consult [Actions](https://github.com/rileyloader7/roomtone/actions/workflows/release.yml) and [Releases](https://github.com/rileyloader7/roomtone/releases) for subsequent publication results; local compile success alone does not imply publication.

The suite covers:

- SSDP message construction and case-insensitive response parsing; malformed locations and manual IP rejection.
- Device description parsing, service endpoints, household topology, coordinator resolution, hidden stereo members, bonded surrounds and subwoofers, and changed IP addresses.
- Namespace-aware metadata extraction, escaped Unicode text, CDATA, relative artwork URLs, TV, line-in, radio, and missing metadata.
- Bounded XML/event parsing, DTD rejection, malformed events, partial HTTP notifications, duplicate headers, and message limits.
- SOAP argument escaping, correct service paths, transport routing, play/pause state, unsupported actions, individual/group volume, snapshot sequencing, mute, audio capability detection, and SOAP faults.
- Group membership plans, removing a coordinator, moving an entire group, preserving other groups, cross-household rejection, and refusing stale topology.
- Production-provider grouping and ungrouping through a simulated SOAP speaker, including observed-topology confirmation after writes.
- Rapid slider input coalescing, final-value delivery, serialized writes, error reporting, and recovery on a later write.
- Preference migration/round trips, corrupt-data fallback, favorites/custom ordering, shortcut validation/conflicts, and master/category automation switches.
- Shared shortcut command routing, group-volume snapshot sequencing, and refusal of unsupported TV actions or invalid volume values.
- Saved-group validation before writes, unavailable rooms, topology-confirmed volume restoration, failure before restoration, and preserving levels when restoration is disabled.
- Sleep-timer SOAP, coordinator routing, cancellation, supported/unsupported capability responses, and malformed duration rejection.

All automated tests use fixtures or simulated transport. They do not transmit playback or grouping commands to physical speakers.

## Native interface checks

The new Settings, shortcut recorder, saved-group editor, timer view, and favorite-room controls compiled in Debug and Release. They have **not been launched for interactive testing** in this session. Siri recognition, Shortcuts execution in the installed app, global hotkey delivery/conflicts with other apps, and macOS media-key arbitration remain unverified. No physical-speaker or live update-installation tests were performed, as requested by the maintainer. The 0.2.0 release candidate was cancelled before publication to correct macOS Siri setup; 0.2.1 uses the supported named-shortcut route.

The original controller Debug app (before the Roomtone/Sparkle change) was launched with its separate mock provider. Verified through the running macOS interface:

- Compact menu bar popover with native sliders, selection indicators, SF Symbols, and material background.
- Selecting a room updates the selected state and group title.
- Play/pause, mute/unmute, and master volume update the mock session.
- Group membership and individual room volume controls work; Done returns to the main view.
- Bass changes and Reset Equaliser update the values; reset preserves Night Sound.
- Theater options appear for the Beam fixture and disappear for the Era 100 fixture.
- Accessibility names expose room selection, playback actions, and volume values.

These checks validate the interface and state wiring, not physical speaker behavior. The new Sparkle update UI has compiled but has not been exercised through a live signed A-to-B installation; see the update validation checklist in [Releasing](Releasing.md). Live speaker and update-installation tests were explicitly skipped at the maintainer’s request. The signed local app was copied to Applications and stopped; no speaker-control commands or update installation were exercised.

The light appearance was visually inspected. A subsequent dark-appearance inspection was attempted, but the desktop accessibility tool timed out; dark appearance and the final small spacing refinements were not visually re-verified. They use the same native adaptive materials and controls, and compiled successfully.

## Physical Sonos checks — separate, not certified

Physical Sonos testing was **not performed** in this session. The following require an actual Sonos household and have **not been validated by the automated suite**. Record the model, firmware, source, and result when running them:

| Check | Procedure and expected result |
| --- | --- |
| SSDP on Wi-Fi/Ethernet | Launch the signed app, allow Local Network access, compare discovered rooms/models with Sonos. Repeat with each network interface. |
| Manual fallback | Enter one speaker’s IP; the full household appears. Restart Roomtone to verify the saved endpoint. |
| Bonded system | Check a soundbar with surrounds/Sub and a stereo pair. Only independent rooms are selectable. |
| Master volume | Compare grouped room levels and the displayed aggregate with Sonos. Separately record returning within one drag versus releasing and starting another drag after a room reaches its volume limit. A new drag uses current levels; exact recovery of the original balance is not guaranteed. See [mock results](GroupVolume.md). |
| Individual volume/mute | Adjust each room, mute/unmute the group, verify actual sound and official-app state. |
| Playback | Start Spotify or Sonos music. Test play/pause, previous, and next from a non-coordinator room. Confirm commands affect the existing session. |
| Metadata/artwork | Change tracks externally, test Unicode text, radio, no metadata, and unavailable artwork. |
| TV/line-in | Confirm source labels, useful fallback text, disabled transport controls, and working volume. |
| External synchronization | Use physical buttons, Spotify, and the Sonos app. Roomtone should update through events or within the polling interval. |
| Grouping | Add/remove a room, remove the coordinator, transfer a room from another playing group, and verify the rooms left behind. Compare actual topology after each operation. |
| Partial group failure | Disconnect a room during a group change. Roomtone should report the failure and refresh the actual state. |
| Audio options | Test supported bass/treble/loudness, Night Sound, legacy speech enhancement and newer `SpeechEnhanceEnabled` hardware. Verify changes in Sonos. |
| Event fallback | Block incoming callbacks temporarily using an existing test firewall setup; confirm polling still updates. Restore the original configuration afterward. |
| Network recovery | Change speaker DHCP IP, disconnect/reconnect Wi-Fi, and unplug a speaker. Confirm stable UUID selection and eventual recovery. |
| Sleep/wake | Sleep and wake the Mac, then confirm discovery and event subscriptions recover. |
| Custom keyboard controls | Enable, record, clear and change shortcuts; check cross-app conflicts, fixed/selected-room targets, volume steps, disabled actions and saved-group shortcuts. Disable the master switch and confirm registrations are removed. |
| Media keys | Enable with Sonos music playing; test macOS Now Playing, each action toggle, another media app taking focus, and disconnect recovery. Check that Mac volume keys remain unchanged and disabling Roomtone clears its Now Playing state. |
| Saved groups | Save/edit without changing speakers; apply with and without saved levels. Rename a room, change IP, disconnect a member, and interrupt an apply to verify explicit failures and actual-state refresh. |
| Shortcuts and Siri | Install one signed copy, enable allowed categories, check room/group entity choices, create and name shortcuts, invoke each action, ask Siri to run those names, and repeat with each switch off. Verify disabled/unavailable actions report errors rather than success. |
| Sleep timers | Set/replace/cancel; compare remaining time with Sonos; quit Roomtone and sleep the Mac. Set a timer externally, then regroup and check coordinator ownership. Verify active cancellation remains accessible when timer visibility is disabled. |
| Favorites and ordering | Star/reorder, restart, rename rooms, disconnect/reconnect, and discover a new room. Toggle each ordering feature off/on and confirm saved choices persist. |
| Launch at Login | Install a development-signed app, enable launch at login, approve Login Items if needed, then log out/in. Roomtone should reappear only in the menu bar. |
| Accessibility/appearance | Use VoiceOver, keyboard focus, system light/dark appearances, Increase Contrast, and Reduce Transparency. Check long names and a large household. |

Model and firmware compatibility, actual acoustic relative-volume behavior, network privacy prompts, incoming firewall permissions, and login after reboot cannot be proven by fixtures. Signing and notarization do not constitute hardware or live update-installation certification.
