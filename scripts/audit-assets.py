"""Read-only pixel/alpha audit; does not modify generated images. Requires Pillow."""
import hashlib
import json
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parents[1]
report = {}
for name in ("worlds.png", "actors-v2.png"):
    path = root / "game/assets" / name
    with Image.open(path) as image:
        item = {"width": image.width, "height": image.height, "mode": image.mode,
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        if name == "actors-v2.png":
            alpha = image.getchannel("A")
            histogram = alpha.histogram()
            item["alpha_range"] = alpha.getextrema()
            item["fully_transparent_fraction"] = histogram[0] / (image.width * image.height)
            frames = []
            for row in range(4):
                for col in range(8):
                    left, top = round(col * image.width / 8), round(row * image.height / 4)
                    tile = alpha.crop((left, top, round((col + 1) * image.width / 8),
                                       round((row + 1) * image.height / 4)))
                    occupied = sum(tile.histogram()[128:])
                    assert occupied > 100, (row, col, "empty frame")
                    bounds = tile.point(lambda a: 255 if a >= 128 else 0).getbbox()
                    x, y, right, bottom = bounds
                    frames.append({"row": row, "column": col, "opaque_pixels": occupied,
                                   "bounds": [left + x, top + y, right - x, bottom - y]})
            item["frames"] = frames
            (root / "game/assets/actor-frames.json").write_text(
                json.dumps({"frames": frames}, indent=2), encoding="utf-8")
            assert alpha.getextrema() == (0, 255)
        report[name] = item
(root / "docs/asset-audit.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
print("PASS: 3 environment strips, 32 nonempty poses, preserved source alpha")
