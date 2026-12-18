#!/usr/bin/env python3
"""Скины хүснэгтийг (6 скин × 6 үйлдэл + том хөрөг) хэрчиж, фонг арилгаад тоглоомын хэмжээнд оруулна.

Ажиллуулах (төслийн үндэс хавтаснаас):
    python3 tools/slice_skins.py "assets/Зургаан үнэгэн дайчны пиксел арт хүснэгт.png"

Гаралт:
    assets/fighters/skin<N>_<action>.png  (142×77 орчим, хөл нь доод голд — p1_*.png-тэй ижил хэмжээ)
    assets/fighters/skin<N>_portrait.png  (хөзрийн дэлгэцийн голд харуулах том зураг)
Хүснэгтийн бүтэц: 3×2 самбар, самбар бүрт зүүн талд хөрөг, баруун талд 2 мөр × 3 үйлдэл.
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/fighters"
ACTIONS = [["idle", "run", "jump"], ["attack", "hurt", "shield"]]
# Самбарын зүүн дээд булан (1774×887 хүснэгтэд), самбар доторх үүрнүүд
PANEL_X = [0, 592, 1184]
PANEL_Y = [0, 449]
CELL_X = [(232, 350), (350, 458), (458, 578)]
CELL_Y = [(78, 197), (226, 347)]
PORTRAIT = (4, 70, 244, 366)
SPRITE_H = 77
CANVAS_W = 142
PORTRAIT_H = 180
## Idle-ийн өндөртэй харьцуулсан зорилтот өндөр (хүснэгтэд том зурагдсан үйлдлүүд).
SAME_HEIGHT = {"shield": 1.02}
BG_DIST = 34
MIN_AREA = 25
NEAR = 12


def fg_mask(px: np.ndarray) -> np.ndarray:
    """Үүрний захын өнгөнөөс (цайвар пастел фон) ялгаатай пикселүүд."""
    edge = np.concatenate([px[0], px[-1], px[:, 0], px[:, -1]])
    bg = np.median(edge, axis=0)
    dist = np.abs(px.astype(int) - bg.astype(int)).sum(-1)
    mask = dist > BG_DIST
    # Самбарын хүрээ: бараг бүтэн урт шулуун мөр/багана — дүрсэнд наалдсан ч хасна
    h, w = mask.shape
    mask[:, mask.sum(0) > h * 0.95] = False
    mask[mask.sum(1) > w * 0.95, :] = False
    # Дүрсэнд наалдсан нимгэн хүрээ: өөрөө урт, хоёр талын багана нь бараг хоосон
    cols = mask.sum(0)
    for x in range(w):
        side = max(cols[x - 2] if x >= 2 else 0, cols[x + 2] if x + 2 < w else 0)
        if cols[x] > h * 0.5 and side < cols[x] * 0.3:
            mask[:, max(x - 1, 0):x + 2] = False
    return mask


def components(mask: np.ndarray) -> list:
    h, w = mask.shape
    seen = np.zeros_like(mask)
    out = []
    for y in range(h):
        for x in range(w):
            if mask[y, x] and not seen[y, x]:
                q = deque([(y, x)])
                seen[y, x] = True
                pts = []
                while q:
                    cy, cx = q.popleft()
                    pts.append((cy, cx))
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
                out.append(pts)
    return out


# Стикер маягийн цагаан хүрээ: цайвар, бараг өнгөгүй пиксел (фон ба контурын хоорондох холимог ч орно)
WHITE_MIN = 165
WHITE_SAT = 30
GREY_MIN = 115


## Фонтой ижил өнгөтэй цагаан үстэй скинүүд (3 = Мөсөн хамгаалагч, цайвар цэнхэр самбартай).
## Бусад скинд дотоод нүх нь гар, биеийн хоорондох жинхэнэ фон тул нөхөхгүй (өнгөөр ялгагдахгүй).
FILL_HOLE_SKINS = [3]
## Доод хэсгийн нүх (хөлний завсар) нь фон тул нөхөхгүй.
HOLE_FEET_SHARE = 0.85
## Бүх скинд: толгойн хэсгийн (дүрсийн дээд 40%) хүрээлэгдсэн нүх = нүдний цагаан гэрэл (фонтой ойр өнгөтэй).
HOLE_HEAD_SHARE = 0.4


def fill_holes(px: np.ndarray, keep: np.ndarray, head_only: bool) -> np.ndarray:
    """Фонтой ойролцоо өнгөтэй хэсэг (нүдний цагаан гэрэл, Мөсөн хамгаалагчийн цагаан үс) анхнаасаа фон гэж
    хасагддаг. Дүрсийн дотор бүрэн хүрээлэгдсэн нүхийг буцааж нөхнө: head_only бол зөвхөн толгойн хэсэгт,
    үгүй бол хөлний завсраас бусад бүгдийг."""
    h, w = keep.shape
    ys = np.nonzero(keep)[0]
    top, bottom = (int(ys.min()), int(ys.max())) if ys.size else (0, h - 1)
    limit = HOLE_HEAD_SHARE if head_only else HOLE_FEET_SHARE
    seen = np.zeros_like(keep)
    keep = keep.copy()
    for sy in range(h):
        for sx in range(w):
            if keep[sy, sx] or seen[sy, sx]:
                continue
            q = deque([(sy, sx)])
            seen[sy, sx] = True
            pts = []
            enclosed = True
            while q:
                cy, cx = q.popleft()
                pts.append((cy, cx))
                if cy == 0 or cx == 0 or cy == h - 1 or cx == w - 1:
                    enclosed = False
                for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                    if 0 <= ny < h and 0 <= nx < w and not keep[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            if enclosed and (np.mean([y for y, _ in pts]) - top) < (bottom - top) * limit:
                for y, x in pts:
                    keep[y, x] = True
    return keep


## Дүрсийн доторх нүхний дундаж өнгө фоноос үүнээс их ялгаатай бол (хуяг, бамбайн цайвар гэрэл, маск,
## хутганы ир) буруу хасагдсан хэсэг гэж үзээд буцааж нөхнө. Жинхэнэ фон (гар, нөмрөгийн завсар) ~20–30.
HOLE_BG_DIST = 40
## Хөрөгт: дүрсийн талбайн энэ хувиас бага нүхийг өнгөнөөс үл хамааран нөхнө (гуталны гэрэл гэх мэт).
## Хөлний завсар ~1.5% тул хэвээр үлдэнэ. Тулааны жижиг зурагт хэрэглэхгүй (гар, биеийн жинхэнэ завсар жижиг).
HOLE_SMALL_SHARE = 0.005


def restore_holes(px: np.ndarray, keep: np.ndarray, small: bool) -> np.ndarray:
    """Цагаан хүрээ хасах үед (strip_outline) цайвар гэрэлтэй дотоод хэсгүүд дүрсийн доторх жижиг фон-төст
    пикселээс эхлэн хамт арилж, тоглогчийн зурагт хар нүх болж харагддаг байсан. Бүрэн хүрээлэгдсэн
    (хөлний завсраас бусад) нүх фоноос мэдэгдэхүйц ялгаатай өнгөтэй бол буцааж нөхнө.
    small бол (хөрөг) маш жижиг нүхийг хаана ч байсан нөхнө."""
    edge = np.concatenate([px[0], px[-1], px[:, 0], px[:, -1]])
    bg = np.median(edge, axis=0).astype(int)
    dist = np.abs(px.astype(int) - bg).sum(-1)
    h, w = keep.shape
    ys = np.nonzero(keep)[0]
    top, bottom = (int(ys.min()), int(ys.max())) if ys.size else (0, h - 1)
    area = int(keep.sum())
    seen = np.zeros_like(keep)
    keep = keep.copy()
    for sy in range(h):
        for sx in range(w):
            if keep[sy, sx] or seen[sy, sx]:
                continue
            q = deque([(sy, sx)])
            seen[sy, sx] = True
            pts = []
            enclosed = True
            while q:
                cy, cx = q.popleft()
                pts.append((cy, cx))
                if cy == 0 or cx == 0 or cy == h - 1 or cx == w - 1:
                    enclosed = False
                for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                    if 0 <= ny < h and 0 <= nx < w and not keep[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            if not enclosed:
                continue
            tiny = small and len(pts) < area * HOLE_SMALL_SHARE
            rel = (np.mean([y for y, _ in pts]) - top) / max(bottom - top, 1)
            head = rel < HOLE_HEAD_SHARE
            feet = rel >= HOLE_FEET_SHARE
            if tiny or head or (not feet and np.mean([dist[y, x] for y, x in pts]) > HOLE_BG_DIST):
                for y, x in pts:
                    keep[y, x] = True
    return keep


def strip_outline(px: np.ndarray, keep: np.ndarray, depth: int = 3) -> np.ndarray:
    """Дүрсийн гаднах цагаан хүрээг хасна: тунгалаг хэсгээс эхлэн зөвхөн цагаан пикселээр дамжиж,
    гаднаас depth пикселийн гүнд хүрэх цагаан пикселийг арилгана. Хүрээ нимгэн тул ингэхэд хангалттай;
    гүнд байгаа цагаан (Мөсөн хамгаалагчийн үс, нүдний гэрэл, сэлэм) хүрээтэй залгаа байсан ч хөндөгдөхгүй."""
    mx = px.max(-1).astype(int)
    mn = px.min(-1).astype(int)
    white = keep & (mn >= WHITE_MIN) & ((mx - mn) <= WHITE_SAT)
    h, w = keep.shape
    dist = np.full(keep.shape, -1, dtype=int)
    q = deque()
    for y, x in zip(*np.nonzero(~keep)):
        dist[y, x] = 0
        q.append((y, x))
    outside = np.zeros_like(keep)
    while q:
        cy, cx = q.popleft()
        d = dist[cy, cx]
        if d >= depth:
            continue
        for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
            if 0 <= ny < h and 0 <= nx < w and white[ny, nx] and dist[ny, nx] < 0:
                dist[ny, nx] = d + 1
                outside[ny, nx] = True
                q.append((ny, nx))
    keep = keep & ~(outside & white)
    # Цагаан хүрээ ба бараан контурын хоорондох саарал холимог: гадна захын 1 давхар
    p = np.pad(keep, 1, constant_values=False)
    inner = p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]
    grey = (mn >= GREY_MIN) & ((mx - mn) <= WHITE_SAT)
    return keep & ~(keep & ~inner & grey)


def shrink(im: Image.Image, size: tuple) -> Image.Image:
    """Пиксел алгасахгүйгээр багасгана (LANCZOS, premultiplied alpha), ирмэгийг хатуу alpha болгоно
    (хагас тунгалаг ирмэг цайвар хүрээ шиг харагддаг)."""
    out = im.resize(size, Image.LANCZOS)
    a = np.array(out)
    a[:, :, 3] = np.where(a[:, :, 3] >= 128, 255, 0).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def cut(img: Image.Image, box: tuple, erase: bool = False, depth: int = 3, fill: bool = False) -> Image.Image:
    """Үүрнээс дүрсийг тасдаж (жижиг хог хаягдал хасаж) ил тод фонтой RGBA болгоно."""
    cell = img.crop(box)
    px = np.array(cell)
    mask = fg_mask(px)
    # Гол (хамгийн том) дүрс + түүнд ойрхон жижиг хэсгүүд (цохилтын шугам, «!»). Үүрний захад хүрсэн
    # бусад хэсэг нь хөрш үүрний дүрс эсвэл самбарын хүрээ тул хасна.
    comps = sorted((c for c in components(mask) if len(c) >= MIN_AREA), key=len, reverse=True)
    keep = np.zeros_like(mask)
    if not comps:
        return Image.new("RGBA", (1, 1))
    main_ys = [y for y, _ in comps[0]]
    main_xs = [x for _, x in comps[0]]
    y0, y1, x0, x1 = min(main_ys) - NEAR, max(main_ys) + NEAR, min(main_xs) - NEAR, max(main_xs) + NEAR
    h, w = mask.shape
    for i, pts in enumerate(comps):
        ys = [y for y, _ in pts]
        xs = [x for _, x in pts]
        touches_edge = min(xs) <= 2 or max(xs) >= w - 3 or min(ys) <= 2
        near = max(xs) >= x0 and min(xs) <= x1 and max(ys) >= y0 and min(ys) <= y1
        # Тасархай хүрээний хэсэг: нарийн, босоо
        thin_line = max(xs) - min(xs) <= 3 and max(ys) - min(ys) >= 6
        if i == 0 or (near and not touches_edge and not thin_line):
            for y, x in pts:
                keep[y, x] = True
    if erase:
        # Хөрөг: хөрш үүрэнд орсон хэсгийг (сэлэмний үзүүр) хүснэгтээс арилгана
        edge = np.concatenate([px[0], px[-1], px[:, 0], px[:, -1]])
        clean = px.copy()
        clean[keep] = np.median(edge, axis=0).astype(np.uint8)
        img.paste(Image.fromarray(clean, "RGB"), box[:2])
    keep = fill_holes(px, keep, not fill)
    keep = strip_outline(px, keep, depth)
    keep = restore_holes(px, keep, erase)
    rgba = np.dstack([px, (keep * 255).astype(np.uint8)])
    out = Image.fromarray(rgba, "RGBA")
    return out.crop(out.getbbox())


def feet_x(sprite: Image.Image) -> float:
    """Доод 15% мөрийн тунгалаг биш пикселийн дундаж x (хөлний төв)."""
    a = np.array(sprite)[:, :, 3]
    rows = a[int(a.shape[0] * 0.85):]
    xs = np.nonzero(rows)[1]
    return float(xs.mean()) if xs.size else sprite.width / 2


def main() -> None:
    sheet = Image.open(sys.argv[1] if len(sys.argv) > 1 else
                       ROOT / "assets/Зургаан үнэгэн дайчны пиксел арт хүснэгт.png").convert("RGB")
    n = 0
    for py in PANEL_Y:
        for px0 in PANEL_X:
            n += 1
            portrait = cut(sheet, (px0 + PORTRAIT[0], py + PORTRAIT[1], px0 + PORTRAIT[2], py + PORTRAIT[3]), erase=True, depth=5, fill=n in FILL_HOLE_SKINS)
            ps = PORTRAIT_H / portrait.height
            portrait = shrink(portrait, (round(portrait.width * ps), PORTRAIT_H))
            portrait.save(OUT / f"skin{n}_portrait.png")
            frames = {}
            for r, row in enumerate(ACTIONS):
                for c, action in enumerate(row):
                    box = (px0 + CELL_X[c][0], py + CELL_Y[r][0], px0 + CELL_X[c][1], py + CELL_Y[r][1])
                    frames[action] = cut(sheet, box, fill=n in FILL_HOLE_SKINS)
            # Бүх үйлдэл ижил масштабтай: idle-ийн өндөр = SPRITE_H
            scale = SPRITE_H / frames["idle"].height
            for action, fr in frames.items():
                # Хүснэгтэд зарим үйлдэл (бамбай) бусдаасаа томоор зурагдсан тул idle-ийн өндөртэй тэнцүүлнэ
                s = SPRITE_H * SAME_HEIGHT[action] / fr.height if action in SAME_HEIGHT else scale
                w, h = max(1, round(fr.width * s)), max(1, round(fr.height * s))
                fr = shrink(fr, (w, h))
                canvas = Image.new("RGBA", (CANVAS_W, max(SPRITE_H, h)))
                x = round(CANVAS_W / 2 - feet_x(fr))
                x = min(max(x, 0), CANVAS_W - w)
                canvas.paste(fr, (x, canvas.height - h), fr)
                canvas.save(OUT / f"skin{n}_{action}.png")
            print("skin", n, {a: f.size for a, f in frames.items()})


if __name__ == "__main__":
    main()
