# CardBrawl: зургийн prompt-ууд

Эдгээр prompt-ууд нь гадны зураг үүсгэгчид (ChatGPT, Midjourney гэх мэт) ашиглах зориулалттай. Англи хэлээр бичигдсэн, учир нь ихэнх генератор англиар илүү сайн ойлгодог.

Бүх зураг нэг стилийн тогтмол хэсгээр (STYLE) эхэлнэ.

## Ерөнхий стиль

```
pixel art, 16-bit style, limited palette of 16 colors, crisp hard pixels, no anti-aliasing, no blur, clean outlines, flat shading with 2-3 tone steps, side view, original design, no text, no watermark
```

## Тулаанчид

Өнгийг кодтой таарахаар тавьсан: P1 улаан-улбар (`#e8593c`), P2 цэнхэр (`#378add`).

**P1:**
```
STYLE + a small original warrior creature standing in idle pose, facing right, orange-red color scheme (#e8593c accents), sprite on a solid magenta #FF00FF background, 48x64 pixels, centered, full body
```

**P2:**
```
STYLE + a small original warrior creature standing in idle pose, facing right, blue color scheme (#378add accents), sprite on a solid magenta #FF00FF background, 48x64 pixels, centered, full body
```

Үйлдлийн дүрс (нэг дүрд нэг prompt-оор нэг зураг): `idle`, `run`, `jump`, `attack`, `hurt`, `shield`. Нэг дүрийн дотор бүгд ижил өнгө, ижил хэмжээтэй байх ёстой.

## Хөзрүүд (10 ширхэг)

Хөзөр бүрт дараахь загвар хэрэглэнэ:

```
STYLE + a small original creature portrait for a trading card, centered in a square frame, [CARD DESCRIPTION], dark background, 64x64 pixels, no text
```

| Файл | CARD DESCRIPTION |
|---|---|
| `wolf.png` | a howling wolf rising upward, sharp claws |
| `bear.png` | a heavy brown bear swiping a paw sideways |
| `falcon.png` | a falcon diving downward with spread wings |
| `snake.png` | a green snake lunging forward, fangs out |
| `bull.png` | a charging bull with lowered horns |
| `rabbit.png` | a rabbit mid-hop, ears up |
| `hedgehog.png` | a hedgehog curled up with spikes out |
| `turtle.png` | a turtle in its shell, slowly spinning |
| `deer.png` | a deer with large antlers raised upward |
| `fox.png` | a quick orange fox in a flurry of motion |

## Тайз ба фон

**Үндсэн платформ:**
```
STYLE + a stone floating platform, grey tones (#5f5e5a and #888780), flat top surface, 700x40 pixels, seamless edges, solid magenta background
```

**Хажуугийн платформ (2 ширхэг):**
```
STYLE + a small floating wooden platform, grey tones, 180x12 pixels, solid magenta background
```

**Фон:**
```
STYLE + a dark moody sky background with distant layered hills, deep navy and purple tones (#1b1b24 base), 1280x720 pixels, no characters, no platforms
```

## Файлын нэрийн дүрэм

Зургуудыг `assets/` хавтсанд дараах нэрээр хадгална:

- `assets/fighters/p1_idle.png`, `p1_run.png` гэх мэт
- `assets/fighters/p2_idle.png` гэх мэт
- `assets/cards/wolf.png` гэх мэт
- `assets/stage/main_platform.png`, `side_platform.png`, `background.png`

## Хэрэглэх зөвлөмж

- Зургийг PNG хэлбэрээр, фонгүй (transparent) эсвэл `#FF00FF` фонтой татна. Фонг нь кодоор арилгана.
- Генератор хэмжээг чанд барьдаггүй. Гарсны дараа хэмжээг засна.
- Нэг стиль барих хамгийн сайн арга: эхний гарсан сайн зургаа дараагийн prompt-ийн reference болгож оруулах.
- Inscryption-ийн зураг, дүрийг хуулахгүй. Бүх дүр өөрсдийн бүтээл байна.
