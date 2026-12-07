# Verification

Date: 7 December 2026. Build environment: Xcode 27.2, Swift 6.4.2, macOS SDK 27.2. Deployment target: macOS 14.

## Automated checks

**Roomtone checks:** 39 tests across 5 suites passed through both Swift Package Manager and the shared Xcode scheme with Sparkle 2.10.1. The Debug app build succeeded. Ten Python release-tool tests passed, covering version ordering, publication guards, appcast XML, keys, repository names, private-file permissions, and restoration of the keychain search list after a signing setup failure. The real Sparkle signing tool signed a disposable fixture; independent CryptoKit verification accepted it and rejected a tampered copy.

The original controller build (then named Sono) passed 36 tests, built for Apple silicon and Intel, and passed ad hoc code-signature verification. The renamed Roomtone Release app also built successfully for both `arm64` and `x86_64`, with Sparkle and third-party licence notices embedded. GitHub Actions repeats the tests and universal build on its hosted macOS runner; current results appear in the repository’s Actions tab.

Release credentials are configured in the repository’s encrypted `release` environment. A local universal Roomtone 0.1.0 build and all nested Sparkle components passed Developer ID signing and strict signature verification. Its Apple notarization submission is pending; the release workflow requires Apple acceptance, stapling, Gatekeeper verification, and an independently verified Sparkle signature before publishing.

The [0.1.1 release run](https://github.com/rileyloader7/roomtone/actions/runs/47802237458) passed all automated tests, the universal build, and Developer ID signing, and submitted the app to Apple. Apple still reports `In Progress` as of 7 December 2026. No public binary or update feed has been published yet. The 0.1.0 attempt failed during CI signing; 0.1.1 fixes keychain discovery and preserves signing diagnostics. Consult the linked run for the subsequent notarization/publication result.

The suite covers:

- SSDP message construction and case-insensitive response parsing; malformed locations and manual IP rejection.
- Device description parsing, service endpoints, household topology, coordinator resolution, hidden stereo members, bonded surrounds and subwoofers, and changed IP addresses.
- Namespace-aware metadata extraction, escaped Unicode text, CDATA, relative artwork URLs, TV, line-in, radio, and missing metadata.
- Bounded XML/event parsing, DTD rejection, malformed events, partial HTTP notifications, duplicate headers, and message limits.
- SOAP argument escaping, correct service paths, transport routing, play/pause state, unsupported actions, individual/group volume, snapshot sequencing, mute, audio capability detection, and SOAP faults.
- Group membership plans, removing a coordinator, moving an entire group, preserving other groups, cross-household rejection, and refusing stale topology.
- Production-provider grouping and ungrouping through a simulated SOAP speaker, including observed-topology confirmation after writes.
- Rapid slider input coalescing, final-value delivery, serialized writes, error reporting, and recovery on a later write.

All automated tests use fixtures or simulated transport. They do not transmit playback or grouping commands to physical speakers.

## Native interface checks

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
| Master volume | Set two grouped rooms to different levels, drag the master slider, compare with Sonos. Relative levels should follow Sonos group-volume behavior and the final slider value must settle correctly. |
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
| Launch at Login | Install a development-signed app, enable launch at login, approve Login Items if needed, then log out/in. Roomtone should reappear only in the menu bar. |
| Accessibility/appearance | Use VoiceOver, keyboard focus, system light/dark appearances, Increase Contrast, and Reduce Transparency. Check long names and a large household. |

Model and firmware compatibility, actual acoustic relative-volume behavior, network privacy prompts, incoming firewall permissions, and login after reboot cannot be proven by fixtures. Signing and notarization do not constitute hardware or live update-installation certification.
