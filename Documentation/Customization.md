# Make Roomtone yours

Open the speaker menu, then **… → Settings…** (⌘,). Changes save locally as you make them. Turning a feature off retains its configuration.

## Keyboard and media keys

For a quick start, choose **Controls → Turn On Basic Controls**. Hold **Control + Option + Command** and press **Space** for play/pause, **← / →** to skip, **↑ / ↓** for group volume, or **M** to mute. Existing custom assignments are kept, and conflicting keys are skipped.

For your own combinations, in **Controls**, enable global keyboard shortcuts and click **Record Shortcut** beside an action. Use Command, Option or Control with a key, or a function key. Escape cancels recording; Delete clears an assignment. Roomtone reports duplicate assignments and combinations already registered by another application. Your macOS keyboard settings determine whether function keys require Fn.

Choose **Selected room** to follow the menu bar selection, or a fixed room for keyboard controls. Volume Up/Down adjusts the room’s entire group by your chosen step (1–10%). Playback commands always go to the group coordinator. TV/line-in and unsupported actions fail with a message rather than switching sources.

Media keys have a separate opt-in switch and individual play/pause, next, and previous options. Roomtone publishes the selected room to macOS Now Playing using MediaPlayer. macOS chooses the active media application, so keys may control another playing app instead. This integration does not intercept the Mac’s volume keys. Use configured shortcuts for Sonos volume. Accessibility and Input Monitoring permissions are not needed, and the app remains sandboxed.

## Artwork and desktop widget

Turn on **General → Larger album artwork** for a centered cover above the track details. The compact layout remains the default. The same toggle is in the popover’s **…** menu.

To use the native desktop widget:

1. Enable **General → Enable desktop widget**. Leave **Allow playback buttons** on if you want to control music from it.
2. Right-click your Mac desktop, choose **Edit Widgets**, and search for **Roomtone**.
3. Add the small or medium widget. It follows the room selected in the menu bar, including that room’s current group.

Keep Roomtone running for fresh track information. macOS schedules widget refreshes, so the desktop can lag behind the menu bar. If its snapshot becomes stale or the speaker disconnects, playback buttons disable and it asks you to open Roomtone. An action from an older snapshot is rechecked against the speaker’s current capabilities. Buttons send explicit play, pause, stop or skip commands to the displayed room’s current coordinator.

The widget and app share a small cache in a local, team-scoped container: room name/ID, playback details, artwork thumbnail, volume and connection status. The extension does not discover speakers or use the network. Turning the widget off clears the shared snapshot; macOS may retain its last rendered image until it refreshes. Remove the widget from your desktop if you want it hidden immediately.

## Saved groups

Choose **Saved Groups → Save Current Group…**, or use **Settings → Groups**. Name the group, select its rooms and choose **Keep playback from**. That room’s existing playback session supplies the group when the preset is applied. Saving or editing the preset does not change playback.

By default, room volumes stay as they are. Enable **Restore saved room volumes** to choose exact levels. **Read Current Volumes** copies observed levels into the editor; the sliders edit the preset only. Saved groups can have a global shortcut, used when both saved groups and keyboard shortcuts are enabled.

Click the preset in the popover or **Apply** in Settings to change the speakers. All saved rooms must be reachable in the same household. IDs are stable across IP changes and room renames. A network failure partway through grouping or volume restoration can still leave a partial result; Roomtone reports the error and refreshes actual speaker state. It does not undo unrelated external changes.

Edit, rename or delete presets in **Settings → Groups**. Deleting a preset does not ungroup speakers. Disabling saved groups also prevents their keyboard shortcuts and Shortcuts/Siri actions from applying them.

## Apple Shortcuts and Siri

First let Roomtone discover your rooms. Enable **Settings → Shortcuts & Siri → Enable Apple Shortcuts and Siri**, then allow the action categories you want. Also enable Siri in macOS System Settings if you want voice control.

Open Shortcuts, create a shortcut, and search for **Roomtone**. Available actions:

| Action | Options |
| --- | --- |
| Control Sonos Playback | Play, pause, toggle, stop, next or previous; optional room |
| Set Sonos Group Volume | 0–100%; optional room; uses Sonos group-volume snapshot |
| Mute Sonos Group | Mute or unmute; optional room |
| Apply Saved Speaker Group | A group saved in Roomtone |
| Set Sonos Sleep Timer | 1–1439 minutes; optional room |
| Cancel Sonos Sleep Timer | Optional room |

Leave **Room** empty to use the room selected in Roomtone. Entity choices come from the local catalogue; merely browsing actions never discovers or controls speakers. Disabled actions remain visible in Shortcuts, but execution returns an explanatory error.

On Mac, **create and name a shortcut first**, then ask Siri to run that name. For example, create **“Pause my speakers”**, add **Control Sonos Playback**, choose **Pause**, and save it. Then say **“Siri, Pause my speakers.”** A “Quiet evening” shortcut could apply a saved group, set its volume, then set a 45-minute timer. All actions await the network result and report failures. They do not start a music service or choose new music.

Apple’s [platform guidance](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts) distinguishes macOS App Intent actions from automatic App Shortcuts, which are not supported on Mac. Roomtone uses the supported user-created-shortcut route; it does not promise automatically installed voice phrases. See Apple’s [Siri shortcut guide](https://support.apple.com/en-mide/guide/shortcuts-mac/apd07c25bb38/mac).

The integration runs on the Mac and requires access to its local Sonos network. It is not a HomePod, iPhone, or off-network remote-control service. Siri recognition, active-app media-key selection, and action execution on an installed app still need manual validation; see [Verification](Verification.md).

## Sleep timer

Open **Sleep Timer…**, choose a preset or type a duration, then click **Start Timer**. It applies to the selected room’s playback group. Existing timers show remaining time and offer **Update Timer** and **Cancel Timer**. A read-only capability probe hides the start controls when unsupported.

<img src="Images/sleep-timer.png" width="344" alt="Sleep timer with a remaining-time display, duration choices and cancellation" />

*Native preview using sample data.*

The timer lives on Sonos, so the Mac can sleep and Roomtone can quit. Timers set in other controllers are read back. Group changes can change which coordinator owns the selected room’s timer; Roomtone displays the current coordinator’s state. Settings controls the default duration and visibility. Hiding the feature does not cancel an active timer; the menu keeps its cancellation view available while an active timer is known.

## Favorite rooms and order

Right-click a room to favorite it, or use the stars in **Settings → Rooms**. Favorites appear first. Use the up/down buttons to arrange rooms within the favorite or ordinary section. **Reset to Alphabetical Order** removes the custom order without removing favorites. Newly discovered rooms append alphabetically; saved IDs are retained when rooms are temporarily absent.

## Defaults and privacy

Keyboard shortcuts, media keys, the desktop widget, larger artwork, and Shortcuts/Siri execution start **off**. Saved groups, sleep-timer controls, favorites, and custom ordering start **on**, with no saved groups, favorites, or assigned shortcuts. Features have separate switches; playback and volume remain available in the compact menu.

Preferences, presets and cached room names/models stay in Roomtone’s local preferences container. No cloud sync, analytics, account, music authentication, or additional paid dependency was introduced. Sparkle update preferences remain separate and available in General settings.
