#!/usr/bin/env python3
"""
set_wallpaper_all_spaces.py
Sets the same wallpaper on ALL Spaces and ALL displays on macOS Ventura+
by directly patching the wallpaper plist database.
Usage: python3 set_wallpaper_all_spaces.py /path/to/image.jpg
"""

import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

PLIST_PATH = os.path.expanduser(
    "~/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
)


def make_config_data(image_path: str) -> bytes:
    """Build the embedded bplist Configuration data for an image file."""
    file_url = Path(image_path).resolve().as_uri()
    config = {
        "type": "imageFile",
        "url": {"relative": file_url},
    }
    return plistlib.dumps(config, fmt=plistlib.FMT_BINARY)


def patch_desktop(desktop_dict: dict, config_data: bytes, now: datetime):
    """Patch a Desktop dict in-place with the new wallpaper config."""
    desktop_dict["Content"] = {
        "Choices": [
            {
                "Configuration": config_data,
                "Files": [],
                "Provider": "com.apple.wallpaper.choice.image",
            }
        ],
        "EncodedOptionValues": "$null",
        "Shuffle": "$null",
    }
    desktop_dict["LastSet"] = now
    desktop_dict["LastUse"] = now


def main():
    if len(sys.argv) < 2:
        print(f"Usage: {sys.argv[0]} <image_path>")
        sys.exit(1)

    image_path = os.path.abspath(sys.argv[1])
    if not os.path.isfile(image_path):
        print(f"Error: file not found: {image_path}")
        sys.exit(1)

    if not os.path.isfile(PLIST_PATH):
        print(f"Error: plist not found: {PLIST_PATH}")
        sys.exit(1)

    # Read current plist
    with open(PLIST_PATH, "rb") as f:
        plist = plistlib.load(f)

    config_data = make_config_data(image_path)
    now = datetime.now(timezone.utc).replace(tzinfo=None)  # plist dates are naive UTC

    # Patch SystemDefault
    if "SystemDefault" in plist:
        sd = plist["SystemDefault"]
        if "Desktop" not in sd:
            sd["Desktop"] = {}
        patch_desktop(sd["Desktop"], config_data, now)
        sd["Type"] = "individual"

    # Patch each Space
    spaces = plist.get("Spaces", {})
    for space_id in spaces:
        space = spaces[space_id]

        # Patch Default -> Desktop
        if "Default" in space:
            if "Desktop" not in space["Default"]:
                space["Default"]["Desktop"] = {}
            patch_desktop(space["Default"]["Desktop"], config_data, now)
            space["Default"]["Type"] = "individual"

        # Patch each Display inside the Space
        displays = space.get("Displays", {})
        for display_id in displays:
            if "Desktop" not in displays[display_id]:
                displays[display_id]["Desktop"] = {}
            patch_desktop(displays[display_id]["Desktop"], config_data, now)
            displays[display_id]["Type"] = "individual"

    # Patch top-level Displays
    top_displays = plist.get("Displays", {})
    if isinstance(top_displays, dict):
        for display_id in top_displays:
            if isinstance(top_displays[display_id], dict):
                if "Desktop" not in top_displays[display_id]:
                    top_displays[display_id]["Desktop"] = {}
                patch_desktop(top_displays[display_id]["Desktop"], config_data, now)
                top_displays[display_id]["Type"] = "individual"

    # Write to temp file first, then move (atomic write to avoid corruption)
    plist_dir = os.path.dirname(PLIST_PATH)
    fd, tmp_path = tempfile.mkstemp(dir=plist_dir, suffix=".plist")
    try:
        with os.fdopen(fd, "wb") as f:
            plistlib.dump(plist, f, fmt=plistlib.FMT_BINARY)
        shutil.move(tmp_path, PLIST_PATH)
    except Exception:
        os.unlink(tmp_path)
        raise

    print(f"Patched {len(spaces)} Spaces in plist")

    # Restart WallpaperAgent to pick up changes
    subprocess.run(["killall", "WallpaperAgent"], check=False)
    print(f"Wallpaper set to: {os.path.basename(image_path)}")


if __name__ == "__main__":
    main()
