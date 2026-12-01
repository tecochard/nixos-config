"""Correct the ASRock header channel order while retaining OpenRGB settings."""

import json
import os
from pathlib import Path
import sys
import tempfile


path = Path(sys.argv[1])
settings = json.loads(path.read_text()) if path.exists() else {}
swap = settings.setdefault("ASRock Polychrome USB", {}).setdefault("RGSwap", {})
for zone in (
    "RGB LED 1 Header",
    "Addressable Header 1",
    "Addressable Header 2",
    "Addressable Header 3/Audio",
):
    swap[zone] = False

path.parent.mkdir(parents=True, exist_ok=True)
with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
    temporary = Path(output.name)
    try:
        json.dump(settings, output, indent=4)
        output.write("\n")
        output.close()
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)
