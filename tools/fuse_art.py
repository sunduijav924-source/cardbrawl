#!/usr/bin/env python3
"""Онцгой хөзрийн түр зураг: хоёр амьтны зургийг диагоналиар хослуулж, алтан хүрээ нэмнэ.
python3 tools/fuse_art.py  →  assets/cards/<онцгой id>.png (data/cards.json-ийн "fused_from"-оор)."""
import json
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
GOLD = (255, 200, 90, 255)


def fuse(a: Image.Image, b: Image.Image) -> Image.Image:
    size = a.size
    mask = Image.new("L", size)
    px = mask.load()
    w, h = size
    for y in range(h):
        for x in range(w):
            # Зүүн дээд хэсэг = a, баруун доод = b, дунд нь 12px зөөлөн шилжилт
            t = (x + y - (w + h) / 2) / 12.0
            px[x, y] = int(max(0.0, min(1.0, 0.5 + t)) * 255)
    out = Image.composite(b, a, mask)
    d = ImageDraw.Draw(out)
    d.rectangle([0, 0, w - 1, h - 1], outline=GOLD, width=3)
    # Баруун дээд буланд жижиг од
    cx, cy = w - 12, 12
    d.polygon([(cx, cy - 7), (cx + 2, cy - 2), (cx + 7, cy - 2), (cx + 3, cy + 1), (cx + 5, cy + 7),
               (cx, cy + 3), (cx - 5, cy + 7), (cx - 3, cy + 1), (cx - 7, cy - 2), (cx - 2, cy - 2)], fill=GOLD)
    return out


def main() -> None:
    data = json.loads((ROOT / "data/cards.json").read_text())
    for cid, c in data["cards"].items():
        if c.get("rarity") != "special":
            continue
        a, b = c["fused_from"]
        img = fuse(Image.open(ROOT / f"assets/cards/{a}.png").convert("RGBA"),
                   Image.open(ROOT / f"assets/cards/{b}.png").convert("RGBA"))
        img.save(ROOT / f"assets/cards/{cid}.png")
        print("wrote", cid)


if __name__ == "__main__":
    main()
