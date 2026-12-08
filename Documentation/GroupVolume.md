# Group volume and volume limits

Roomtone sends group-volume commands to the selected group's coordinator. Sonos calculates the individual room levels; Roomtone does not apply its own balancing formula to real speakers. Individual room sliders remain available in **Group Speakers**.

## One drag versus a new drag

For a continuous drag, Roomtone takes a `SnapshotGroupVolume` before its first write, then sends throttled `SetGroupVolume` values against that same snapshot. Pausing while still holding the slider does not replace the snapshot. This follows [Sonos's guidance on group volume and snapshots](https://docs.sonos.com/docs/volume).

Releasing and starting another drag creates a new snapshot of the current room levels. If a room has hit a volume limit, those levels can have a different balance. Returning the slider to an earlier number is therefore **not an undo** and does not promise to restore the original room volumes. Sonos firmware determines clipping, rounding and redistribution; exact behavior on physical speakers has not been tested here.

## The two regression cases

These are **mock-only results**, using the production slider queue and a stateful, Debug-only mock provider. The mock deliberately uses a simple formula: scale each snapshotted room by the requested level divided by the snapshot's mean, round to an integer, then clamp each room to 0–100. It is not a Sonos firmware emulator.

Both tests begin with grouped rooms at **20 and 60**, giving a mean of **40**, plus an unrelated room at **17**. Requesting **80** makes the mock rooms **40 and 100**. After clipping, their actual mean is **70**, not the requested 80.

| Case | Snapshot used for the return to 40 | Final mock room levels |
| --- | --- | --- |
| Raise past the cap, then return during the same drag | Original 20 / 60 snapshot | **20 / 60** |
| Raise past the cap, release, then start a new drag back to 40 | Fresh 40 / 100 snapshot | **23 / 57** |

The unrelated room stays at 17 in both cases. These numbers demonstrate the distinction between retained and fresh snapshots under this mock's formula; they are not predictions of exact Sonos hardware values.

## Timing regressions fixed on main

Additional tests hold the first mock write in flight with a continuation, without relying on sleep timing. They exposed three failures in the previous slider lifecycle:

- A new drag could reuse the previous drag's snapshot while its write was still running.
- A new drag could replace the previous drag's final pending value.
- A failed write from the previous drag could discard the next drag's input.

The group-volume queue now serializes gestures, coalesces values only within each gesture, and completes its final write before taking the next snapshot. A failed gesture reports an error without dropping later gestures. Input without drag callbacks also gets a fresh snapshot once the queue has gone idle.

The fix is in the source on `main`, recorded under **Unreleased** in the [changelog](../CHANGELOG.md). It is not part of the existing 0.3.0 download.

- [Regression tests](../Tests/RoomtoneCoreTests/GroupVolumeGestureTests.swift)
- [Production group-volume queue](../Sources/RoomtoneCore/GroupVolumeWriter.swift)
- [Debug mock and its explicit scaling formula](../Sources/RoomtoneCore/MockSonosProvider.swift)
- [Verification status](Verification.md)

Run the mock cases with `swift test --filter GroupVolumeGestureTests` in a Debug build (the default). No discovery, sockets or real speakers are involved. Physical clipping behavior remains a separate, unperformed hardware check.
