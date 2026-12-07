#!/usr/bin/env python3
"""Check shipped Shortcuts metadata without launching the app or running an intent."""
import json
import sys
from pathlib import Path

app = Path(sys.argv[1])
metadata = json.loads((app / "Contents/Resources/Metadata.appintents/extract.actionsdata").read_text())
required = {
    "ControlPlaybackIntent": {"action", "room"},
    "SetGroupVolumeIntent": {"volume", "room"},
    "SetGroupMuteIntent": {"muted", "room"},
    "ApplySavedGroupIntent": {"group"},
    "SetSleepTimerIntent": {"minutes", "room"},
    "CancelSleepTimerIntent": {"room"},
}
for name, parameters in required.items():
    action = metadata["actions"][name]
    actual = {parameter["name"] for parameter in action["parameters"]}
    if actual != parameters or action.get("openAppWhenRun") is not False:
        raise SystemExit(f"Unexpected App Intent metadata: {name}")
    if "room" in parameters and not next(p for p in action["parameters"] if p["name"] == "room")["isOptional"]:
        raise SystemExit(f"Selected-room fallback is missing: {name}")
if not {"SonosRoomEntity", "SavedGroupEntity"}.issubset(metadata["entities"]):
    raise SystemExit("Missing room or saved group entity query metadata")
if len(metadata.get("autoShortcuts", [])) < 4:
    raise SystemExit("Missing Siri App Shortcuts")
print("Verified six Shortcuts actions, room/group entities, and four Siri shortcuts. No actions were executed.")
