#!/usr/bin/env python3
"""Verify the embedded widget and intent routing without running either executable."""
import json
import plistlib
import subprocess
import sys
from pathlib import Path

app = Path(sys.argv[1])
widget = app / "Contents/PlugIns/RoomtoneWidget.appex"
host_info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
info = plistlib.loads((widget / "Contents/Info.plist").read_bytes())
assert info["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.widgetkit-extension"
assert info["CFBundleIdentifier"] == host_info["CFBundleIdentifier"] + ".Widget"
assert info["RoomtoneAppGroup"] == host_info["RoomtoneAppGroup"]
assert info["CFBundleVersion"] == host_info["CFBundleVersion"]
for bundle in (app, widget):
    metadata = json.loads((bundle / "Contents/Resources/Metadata.appintents/extract.actionsdata").read_text())
    intent = metadata["actions"]["WidgetPlaybackIntent"]
    assert {p["name"] for p in intent["parameters"]} == {"command", "roomID"}
    assert intent["openAppWhenRun"] is False
    assert intent["isDiscoverable"] is False
if "--universal" in sys.argv:
    subprocess.run([sys.executable, str(Path(__file__).with_name("verify-universal.py")), str(widget / "Contents/MacOS/RoomtoneWidget")], check=True)
print("Verified embedded WidgetKit extension, shared container, versions and host/extension playback intents. No live actions executed.")
