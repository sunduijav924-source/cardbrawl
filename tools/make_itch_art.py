#!/usr/bin/env python3
"""itch.io хуудас ба вэб ачааллын зургийг тоглоомын assets/-аас бүтээнэ (Pillow).

Ажиллуулах (төслийн үндсэн хавтаснаас): python3 tools/make_itch_art.py
Гаралт:
  docs/itch/cover.png      630x500   — Cover image (itch.io: 315:250 харьцаа)
  docs/itch/embed_bg.png   1280x720  — тоглоомын цонхны ард («Run game» товчны ард)
  docs/itch/banner.png     960x200   — хуудасны гарчгийн оронд (тунгалаг PNG)
  docs/itch/page_bg.png    1920x1080 — хуудасны арын зураг
  assets/splash.png        1280x720  — Godot-ийн ачааллын дэлгэц (project.godot boot_splash)
  assets/icon.png          256x256   — тоглоомын icon (хөтчийн tab, favicon)
"""
from PIL import Image, ImageDraw, ImageFilter, ImageFont

N = Image.NEAREST
FONT = "assets/fonts/unifont.otf"
GOLD = (255, 210, 127)
INK = (20, 10, 40)
CARDS = ["wolf", "falcon", "bear", "snake", "bull"]


def background(w, h, dx=60, dim=0.0):
    bg = Image.open("assets/stage/background.png").convert("RGBA")
    s = max(w / bg.width, h / bg.height)
    bg = bg.resize((round(bg.width * s), round(bg.height * s)), Image.LANCZOS)
    x0 = min(max((bg.width - w) // 2 + dx, 0), bg.width - w)
    out = bg.crop((x0, 0, x0 + w, h))
    if dim > 0:
        out = Image.alpha_composite(out, Image.new("RGBA", (w, h), (10, 6, 24, int(255 * dim))))
    return out


def shade_bottom(img, start, alpha):
    w, h = img.size
    sh = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(sh)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=(10, 6, 24, int(max(0.0, (y - start) / (h - start)) * alpha)))
    return Image.alpha_composite(img, sh)


def fighter(path, scale, flip):
    im = Image.open(path).convert("RGBA")
    im = im.crop(im.getbbox())
    im = im.resize((im.width * scale, im.height * scale), N)
    return im.transpose(Image.FLIP_LEFT_RIGHT) if flip else im


def paste_glow(dst, im, x, y, color, pad=20):
    big = Image.new("RGBA", (im.width + 2 * pad, im.height + 2 * pad))
    big.alpha_composite(im, (pad, pad))
    m = big.split()[3].filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(6))
    g = Image.new("RGBA", big.size, color)
    g.putalpha(m.point(lambda v: int(v * 0.8)))
    dst.alpha_composite(g, (x - pad, y - pad))
    dst.alpha_composite(big, (x - pad, y - pad))


def card_fan(dst, cx, top, size, gap, curve):
    n = len(CARDS)
    for i, cid in enumerate(CARDS):
        off = i - (n - 1) / 2
        c = Image.open(f"assets/cards/{cid}.png").convert("RGBA").resize((size, size), N)
        x = int(cx + off * gap - size / 2)
        y = int(top + abs(off) ** 2 * curve)
        sh = Image.new("RGBA", (size + 8, size + 8))
        ImageDraw.Draw(sh).rectangle([4, 6, size + 4, size + 6], fill=(0, 0, 0, 110))
        dst.alpha_composite(sh, (x - 4, y - 2))
        b = max(2, size // 27)
        frame = Image.new("RGBA", (size + 2 * b, size + 2 * b), GOLD + (255,))
        frame.alpha_composite(c, (b, b))
        dst.alpha_composite(frame, (x - b, y - b))


def title(dst, y, size, sub_size, cx=None):
    d = ImageDraw.Draw(dst)
    cx = dst.width / 2 if cx is None else cx
    f = ImageFont.truetype(FONT, size)
    w = d.textlength("CardBrawl", font=f)
    d.text((cx - w / 2, y), "CardBrawl", font=f, fill=(255, 255, 255), stroke_width=max(3, size // 16), stroke_fill=INK)
    if sub_size:
        s = ImageFont.truetype(FONT, sub_size)
        t = "Хөзөр ба тулаан"
        w = d.textlength(t, font=s)
        d.text((cx - w / 2, y + size + size // 8), t, font=s, fill=GOLD, stroke_width=3, stroke_fill=INK)


def arena(w, h, fighter_scale, plat_scale, margin):
    """Тайз, хоёр тулаанч бүхий зураг (cover, embed, splash-д)."""
    img = shade_bottom(background(w, h), int(h * 0.4), 120)
    plat = Image.open("assets/stage/main_platform.png").convert("RGBA")
    plat = plat.resize((int(plat.width * plat_scale), int(plat.height * plat_scale)), N)
    py = h - plat.height - int(h * 0.03)
    img.alpha_composite(plat, ((w - plat.width) // 2, py))
    ground = py + int(18 * plat_scale)
    a = fighter("assets/fighters/p1_attack.png", fighter_scale, False)
    b = fighter("assets/fighters/p2_attack.png", fighter_scale, True)
    paste_glow(img, a, margin, ground - a.height, (255, 90, 60, 255))
    paste_glow(img, b, w - b.width - margin, ground - b.height, (120, 190, 255, 255))
    return img


def main():
    cover = arena(630, 500, 3, 0.82, 22)
    card_fan(cover, 315, 150, 76, 84, 6)
    title(cover, 24, 64, 32)
    cover.convert("RGB").save("docs/itch/cover.png")

    # Голд «Run game» товч гарна: хөзрүүд дээд хэсэгт, тулаанчид хоёр захад
    embed = arena(1280, 720, 4, 1.3, 60)
    title(embed, 40, 96, 32)
    card_fan(embed, 640, 230, 88, 100, 6)
    embed.convert("RGB").save("docs/itch/embed_bg.png")
    embed.convert("RGB").save("assets/splash.png")

    banner = Image.new("RGBA", (960, 200))
    card_fan(banner, 480, 112, 64, 74, 4)
    title(banner, 8, 80, 0)
    banner.save("docs/itch/banner.png")

    page = background(1920, 1080, 0, 0.45).filter(ImageFilter.GaussianBlur(2))
    page.convert("RGB").save("docs/itch/page_bg.png")

    # Icon: улаан үнэгний толгой (idle зургийн дээд хэсэг)
    fox = Image.open("assets/fighters/p1_idle.png").convert("RGBA")
    fox = fox.crop(fox.getbbox())
    head = fox.crop((0, 0, fox.width, min(fox.height, fox.width)))
    side = max(head.size)
    sq = Image.new("RGBA", (side, side))
    sq.alpha_composite(head, ((side - head.width) // 2, 0))
    icon = Image.new("RGBA", (256, 256), (26, 18, 48, 255))
    ImageDraw.Draw(icon).rectangle([0, 0, 255, 255], outline=GOLD + (255,), width=8)
    icon.alpha_composite(sq.resize((224, 224), N), (16, 24))
    icon.save("assets/icon.png")
    print("ok")


if __name__ == "__main__":
    main()
