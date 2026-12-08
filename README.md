# Roomtone

**Your Sonos speakers, right in the Mac menu bar.**

Change the volume, skip a track, bring rooms together, and settle in for the evening. Roomtone is a small, native Mac app that controls the music you already play through Sonos or Spotify.

**[Download Roomtone →](https://github.com/rileyloader7/roomtone/releases/latest)**  ·  [Getting started](#get-started)  ·  [Make it yours](Documentation/Customization.md)

macOS 14+ · Apple silicon & Intel · Free forever · [MIT licensed](LICENSE)

[![Build and test](https://github.com/rileyloader7/roomtone/actions/workflows/ci.yml/badge.svg)](https://github.com/rileyloader7/roomtone/actions/workflows/ci.yml)

<p>
  <img src="Documentation/Images/compact.png" height="500" alt="Roomtone’s compact interface, with group volume, Now Playing and three rooms" />
  &nbsp;
  <img src="Documentation/Images/large-artwork.png" height="500" alt="Roomtone in dark mode with the optional larger album artwork" />
</p>

<sub>Native SwiftUI previews, rendered with sample rooms, fictional music and original demo artwork. Choose compact or larger artwork in Settings. Both layouts also follow your Mac’s light appearance.</sub>

## A little less reaching for your phone

- **All your rooms, together.** The top slider controls the whole playback group using Sonos’s group-volume controls. Fine-tune individual rooms in Group Speakers.
- **Now Playing at a glance.** Artwork, track details and source-aware playback controls, in light or dark mode.
- **Make it feel like your Mac.** Optional keyboard shortcuts and media keys, favorite rooms, custom ordering and saved groups.
- **Wind down.** Set a sleep timer for the whole group. It keeps running on Sonos while your Mac sleeps.
- **Keep it on your desktop.** An optional small or medium widget shows Now Playing and playback controls. macOS manages its refresh schedule.
- **Use your own shortcuts.** Combine Roomtone actions in Apple Shortcuts, then ask Siri to run your named shortcut.

Group-volume balance can change at volume limits. A new drag starts from the current room levels, so returning the slider is not an undo of an earlier drag. [Group-volume behavior and mock test results](Documentation/GroupVolume.md).

No Roomtone account, subscription, analytics or cloud backend. Features are individually configurable. Signed, notarized downloads include automatic update checks through Sparkle; automatic installation is optional.

## Get started

1. **[Download the latest release](https://github.com/rileyloader7/roomtone/releases/latest)**, unzip it, and move **Roomtone.app** into **Applications**.
2. Open it, allow **Local Network** access, and click the speaker icon in the menu bar. Your Mac and Sonos speakers need to be on the same network.
3. Choose a room. Start music in Sonos or Spotify, then use Roomtone to control it.

Open **… → Settings** to customize the app. For an easy start with keyboard shortcuts, choose **Controls → Turn On Basic Controls**. To add the widget, enable it in **General**, then right-click your desktop → **Edit Widgets** → **Roomtone**.

Roomtone controls existing playback. Use the official Sonos app for music browsing, speaker setup, services and firmware updates. This is early software: automated checks use simulated speakers, and compatibility varies by model, firmware and source. [Testing status and limitations](Documentation/Verification.md).

## Help shape Roomtone

Found a bug or have an idea? **[Open an issue](https://github.com/rileyloader7/roomtone/issues/new/choose)**. Want to build something? **[Contributions are welcome](CONTRIBUTING.md)**. You can fork the code and change it under the MIT licence; changes to this repository are reviewed by its maintainers.

- [Customization, keyboard controls, widgets and Siri](Documentation/Customization.md)
- [Troubleshooting and building from source](Documentation/Development.md)
- [Changelog](CHANGELOG.md) · [Release process](Documentation/Releasing.md) · [Security](SECURITY.md)

Roomtone is independent software and is not affiliated with Sonos, Inc. Sonos is a trademark of its respective owner. [Third-party licences](Sources/RoomtoneApp/ThirdPartyNotices.txt).
