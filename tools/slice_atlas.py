"""CardBrawl atlas-ыг хэрчиж, фонг арилгаад тоглоомын хэмжээнд багасгана.

Ажиллуулах (төслийн үндэс хавтаснаас):
    python3 tools/slice_atlas.py "assets/CardBrawl-ын Пиксел Урлагийн Атлас.png"

Гаралт:
    assets/fighters/p1_<action>.png, p2_<action>.png  (тулаанч, хөл нь доод голд)
    assets/cards/<id>.png                              (хөзрийн зураг)
    assets/stage/main_platform.png, side_platform.png, background.png
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ACTIONS = ["idle", "run", "jump", "attack", "hurt", "shield"]
CARDS = ["wolf", "bear", "falcon", "snake", "bull", "rabbit", "hedgehog", "turtle", "deer", "fox"]
# Тулаанчийн нэг frame-ийн атлас дахь өндөр (~190px) → тоглоомд ~86px
FIGHTER_SCALE = 0.45
CARD_SIZE = 96
MAIN_PLATFORM_WIDTH = 700
SIDE_PLATFORM_WIDTH = 180
SCREEN = (1280, 720)


def is_bg(px: np.ndarray) -> np.ndarray:
    """Шатрын хээтэй цайвар саарал фон: гэрэлтэй, өнгөгүй."""
    mx = px.max(-1)
    mn = px.min(-1)
    return (mx >= 226) & ((mx - mn) <= 14)


def is_fg(px: np.ndarray) -> np.ndarray:
    mx = px.max(-1)
    mn = px.min(-1)
    return (mx < 232) | ((mx - mn) > 18)


def spans(mask_1d: np.ndarray, gap: int) -> list:
    out, start, last = [], None, None
    for i, v in enumerate(mask_1d):
        if v:
            if start is None:
                start = i
            last = i
        elif start is not None and i - last > gap:
            out.append((start, last))
            start = None
    if start is not None:
        out.append((start, last))
    return out


def remove_bg(rgb: np.ndarray) -> Image.Image:
    """Ирмэгээс эхлэн холбогдсон фоныг л арилгана (илд, бамбайн доторх цагаан хадгалагдана)."""
    h, w, _ = rgb.shape
    bg = is_bg(rgb)
    alpha = np.full((h, w), 255, np.uint8)
    seen = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if bg[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if bg[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        alpha[y, x] = 0
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and bg[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    # Хүрээний цайвар хүрээ (anti-alias halo)-г 2 удаа идэнэ
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    light = (mx >= 200) & ((mx - mn) <= 30)
    for _ in range(2):
        clear = alpha == 0
        near = np.zeros_like(clear)
        near[1:] |= clear[:-1]
        near[:-1] |= clear[1:]
        near[:, 1:] |= clear[:, :-1]
        near[:, :-1] |= clear[:, 1:]
        alpha[near & light] = 0
    return Image.fromarray(np.dstack([rgb, alpha]).astype(np.uint8), "RGBA")


def trim(img: Image.Image) -> Image.Image:
    box = img.getbbox()
    return img.crop(box) if box else img


def scale(img: Image.Image, size: tuple) -> Image.Image:
    """Premultiplied alpha-аар багасгаад, alpha-г 0/255 болгож pixel art-ын хурц ирмэг хадгална."""
    out = img.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    a = np.array(out)
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    return Image.fromarray(a, "RGBA")


def body_center_x(img: Image.Image) -> float:
    """Тулаанчийн биеийн төв: илдний цохилт, «!!» гэх мэт цайвар эффектийг тооцохгүй."""
    a = np.array(img).astype(int)
    rgb = a[..., :3]
    solid = (a[..., 3] > 0) & (rgb.max(-1) < 200)
    xs = np.nonzero(solid)[1]
    return float(np.median(xs)) if len(xs) else img.width / 2


def main(src: str) -> None:
    root = Path(src).resolve().parent
    atlas = np.array(Image.open(src).convert("RGB")).astype(int)
    fg = is_fg(atlas)
    bands = spans(fg.sum(1) > 3, 4)
    if len(bands) < 4:
        sys.exit(f"Хүлээгдэж буй 4 мөр олдсонгүй: {bands}")
    (out_f := root / "fighters").mkdir(exist_ok=True)
    (out_c := root / "cards").mkdir(exist_ok=True)
    (out_s := root / "stage").mkdir(exist_ok=True)

    # 1-2. Тулаанчид: frame бүрийг хөл нь доод голд, нэг ижил хэмжээтэй зотон дээр тавина
    for player, (y0, y1) in zip(["p1", "p2"], bands[:2]):
        cols = [c for c in spans(fg[y0:y1 + 1].sum(0) > 0, 14) if c[1] - c[0] > 8]
        if len(cols) != len(ACTIONS):
            sys.exit(f"{player}: {len(ACTIONS)} frame хүлээсэн, {len(cols)} олдсон")
        frames = []
        for x0, x1 in cols:
            crop = atlas[max(y0 - 6, 0):y1 + 7, max(x0 - 6, 0):x1 + 7].astype(np.uint8)
            img = trim(remove_bg(crop))
            img = scale(img, (round(img.width * FIGHTER_SCALE), round(img.height * FIGHTER_SCALE)))
            frames.append(img)
        # Нэг ижил зотон: биеийн төв зотны голд, хөл доод ирмэгт
        half = max(max(body_center_x(f), f.width - body_center_x(f)) for f in frames)
        cw = int(np.ceil(half)) * 2 + 2
        ch = max(f.height for f in frames)
        for action, f in zip(ACTIONS, frames):
            canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
            canvas.paste(f, (round(cw / 2 - body_center_x(f)), ch - f.height), f)
            canvas.save(out_f / f"{player}_{action}.png")
        print(f"{player}: {len(frames)} frame, зотон {cw}x{ch}")

    # 3. Хөзрүүд
    y0, y1 = bands[2]
    cols = [c for c in spans(fg[y0:y1 + 1].sum(0) > 0, 1) if c[1] - c[0] > 40]
    if len(cols) != len(CARDS):
        sys.exit(f"Хөзөр: {len(CARDS)} хүлээсэн, {len(cols)} олдсон")
    for cid, (x0, x1) in zip(CARDS, cols):
        crop = atlas[y0 - 3:y1 + 4, x0 - 3:x1 + 4].astype(np.uint8)
        img = trim(remove_bg(crop))
        scale(img, (CARD_SIZE, CARD_SIZE)).save(out_c / f"{cid}.png")
    print(f"cards: {len(cols)}")

    # 4. Тайз: зүүн тал = платформууд, баруун тал = фон
    y0, y1 = bands[3]
    cols = [c for c in spans(fg[y0:y1 + 1].sum(0) > 0, 14) if c[1] - c[0] > 8]
    (px0, px1), (bx0, bx1) = cols[0], cols[-1]
    rows = spans(fg[y0:y1 + 1, px0:px1 + 1].sum(1) > 0, 6)
    (m0, m1), (s0, s1) = rows[0], rows[-1]
    main_p = trim(remove_bg(atlas[y0 + m0 - 4:y0 + m1 + 5, px0 - 4:px1 + 5].astype(np.uint8)))
    main_p = scale(main_p, (MAIN_PLATFORM_WIDTH, round(main_p.height * MAIN_PLATFORM_WIDTH / main_p.width)))
    main_p.save(out_s / "main_platform.png")
    side_band = fg[y0 + s0:y0 + s1 + 1, px0:px1 + 1]
    sx0, sx1 = spans(side_band.sum(0) > 0, 14)[0]
    side = trim(remove_bg(atlas[y0 + s0 - 4:y0 + s1 + 5, px0 + sx0 - 4:px0 + sx1 + 5].astype(np.uint8)))
    side = scale(side, (SIDE_PLATFORM_WIDTH, round(side.height * SIDE_PLATFORM_WIDTH / side.width)))
    side.save(out_s / "side_platform.png")
    # Фон: дэлгэцийг бүрхэхээр томруулж, голоор нь тайрна (дээд хэсэг нь сар)
    bg_rows = [r for r in range(y0, y1 + 1) if fg[r, bx0:bx1 + 1].mean() > 0.9]
    bg = Image.fromarray(atlas[bg_rows[0] + 2:bg_rows[-1] - 1, bx0 + 2:bx1 - 1].astype(np.uint8))
    k = max(SCREEN[0] / bg.width, SCREEN[1] / bg.height)
    bg = bg.resize((round(bg.width * k), round(bg.height * k)), Image.LANCZOS)
    left = (bg.width - SCREEN[0]) // 2
    bg.crop((left, 0, left + SCREEN[0], SCREEN[1])).save(out_s / "background.png")
    print(f"stage: main {main_p.size}, side {side.size}, background {SCREEN}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/CardBrawl-ын Пиксел Урлагийн Атлас.png")
