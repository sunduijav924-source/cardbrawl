# itch.io-д байршуулах заавар

Энэ хавтсанд itch.io хуудсанд тавих зургууд бий. Тоглоомын файл: `builds/itch/CardBrawl-web.zip`
(`tools/export_itch.sh`-ээр гаргана; `Game.SIGNAL_URL` бөглөгдсөн байх ёстой).

| Файл | Хаана тавих | Хэмжээ |
|---|---|---|
| `cover.png` | Cover image | 630×500 (itch.io-ийн санал болгосон, харьцаа 315:250) |
| `screenshot_1_fight.png` … `screenshot_5_swap.png` | Screenshots | 1920×1080 (itch.io 3–5 зураг санал болгодог) |
| `embed_bg.png` | Edit game → Embed options → **Background image** («Run game» товчны ард) | 1280×720 |
| `banner.png` | Edit theme → **Banner** (гарчгийн оронд, тунгалаг) | 960×200 |
| `page_bg.png` | Edit theme → **Background** | 1920×1080 |

Зургийг дахин гаргах: тулааны агшингууд `tests/shot_store.gd`-ээр (AI vs AI, санамсаргүй тул зураг бүр өөр),
cover, embed, banner, арын зураг, тоглоомын ачааллын дэлгэц (`assets/splash.png`), icon (`assets/icon.png`) нь
`python3 tools/make_itch_art.py`-ээр тоглоомын `assets/`-аас бүтээгдэнэ.

## Алхам

1. **Бүртгэл:** https://itch.io/register (байхгүй бол). Нэвтэрнэ.
2. **Шинэ төсөл:** https://itch.io/game/new
   - **Title:** `CardBrawl`. Project URL нь гарчгаас автоматаар үүснэ.
   - **Short description:** доорх «Short description».
   - **Classification:** Games.
   - **Kind of project:** **HTML** (хөтөч дээр тоглоно).
   - **Pricing:** `$0 or donate` эсвэл `No payments`.
3. **Uploads:** `Upload files` → `builds/itch/CardBrawl-web.zip`. Оруулсны дараа файлын доор
   **«This file will be played in the browser»**-ыг тэмдэглэнэ.
4. **Embed options:**
   - **Embed in page**, viewport **1280 × 720** (тоглоом 1280×720-д зохиогдсон).
   - **Fullscreen button**-ыг асаана.
   - Mobile friendly-г **тэмдэглэхгүй** (гар, хулганаар тоглодог).
   - Scrollbars унтраалттай хэвээр.
5. **Details:** доорх «Description», Genre, Tags-ыг хуулна (tag 10 хүртэл).
6. **Зураг:** Cover image → `cover.png`. Screenshots → `screenshot_1` … `screenshot_5`.
7. **Visibility & access:** шинэ хуудас анхнаасаа **Draft** (зөвхөн та харна). Туршиж үзээд **Public** болгоно.
   Найзуудад л харуулах бол **Restricted** сонгож болно.
8. **Save** → **View page** дээр тоглоомыг ажиллуулж, хоёр өөр төхөөрөмжөөс **Онлайн → Тоглоом үүсгэх / Нэгдэх**-ийг шалгана.

## Хуудсыг гоё болгох (Theme editor)

Тоглоомын хуудсаа нээгээд дээд талын **Edit theme** дарна:

1. **Layout:** «Screenshots» → **Sidebar** (тоглоомын цонхны хажууд зураг харагдана).
2. **Banner:** `banner.png` оруулна (гарчгийн оронд «CardBrawl» зураг гарна). Banner align: Center.
3. **Background:** `page_bg.png` оруулна. Repeat: No repeat, Position: Center (эсвэл Top), Size: Cover байвал түүнийг.
4. **Өнгө** (тоглоомын шөнийн өнгө):
   | Талбар | Өнгө |
   |---|---|
   | BG | `#120d26` |
   | BG2 | `#1d1540` (BG2 Alpha ~90%) |
   | Text | `#e8e4f4` |
   | Link | `#ffd27f` |
   | Buttons | `#e85a3c` |
   | Headers font | `Press Start 2P` эсвэл `VT323` (пиксел фонт, байвал) |
5. **Save**.

Дараа нь **Edit game → Embed options**:
- **Background image:** `embed_bg.png` — «Run game» товчны ард тоглоомын зураг харагдана (одоогийн саарал дэвсгэрийн оронд).
- Viewport 1280 × 720, Fullscreen button асаалттай хэвээр.
- Тоглоом ачаалах үед Godot-ийн лого биш CardBrawl-ийн ачааллын зураг гарна (`assets/splash.png`, шинэ zip-д орсон).

Эцэст нь **Uploads**-д хуучин zip-ийг устгаад шинэ `builds/itch/CardBrawl-web.zip`-ийг оруулж
«This file will be played in the browser»-ыг дахин тэмдэглэнэ.

## Short description

```
Хөзрөөрөө чадвараа сонгож, найзтайгаа шууд онлайнаар тулалд — суулгах юм, VPN хэрэггүй.
```

## Details → Description

```
CardBrawl — Smash маягийн платформ тулаан ба хөзрийн стратеги нэг дор.

ХЭРХЭН ТОГЛОХ ВЭ
• Тулааны өмнө 3 амьтны хөзөр сонгож, 3 сувагт тавина: I, A/D + I, W + I.
• Хөзөр бүр нэг тусгай чадвартай: Чоно үсэрч дайрна, Бух хуягтай давхина, Шонхор доош шумбана,
  Могой хордуулна, Баавгай хүч цуглуулна, Туулай супер үсэрнэ...
• Хөзрийн нийт үнэ нь дайснаа унагаах хувь болно. Хүчтэй хөзөр авах уу, хямдыг авч эрт давуу байдал олох уу?
• Тайзнаас шидэгдэж унавал хөзрийн үе нээгдэж, нэг хөзрөө сольж болно.

ГОРИМУУД
• Онлайн — «Онлайн → Тоглоом үүсгэх» дээр гарах 6 тэмдэгт кодыг найздаа илгээ. Суулгах юм, VPN, порт нээх хэрэггүй.
• Аялал — 6 тулаан, төгсгөлд нь босс. Шат давах бүрд ховор, онцгой хөзөр шагнал авна.
• Нэг удаагын тулаан (AI-тай), 2 тоглогч нэг компьютер дээр, Бэлтгэл, Сургалт.

УДИРДЛАГА
A/D алхах · W үсрэх · S буух · K цохих (барьж байгаад тавибал хүчтэй) · I тусгай · L хаалт · Tab хөзөр
Товчнуудыг Тохиргооноос сольж болно. Хөзрийн дэлгэцэд хулганаар чирж тавьж болно.

Хөтөч дээр шууд тоглоно (компьютер, гар ба хулгана). Godot 4 дээр хийсэн.
```

**Genre:** Fighting · **Tags:** `card-game`, `fighting`, `multiplayer`, `pixel-art`, `platform-fighter`,
`local-multiplayer`, `online`, `2d`, `roguelike`, `godot`

## Мэдэх зүйл

- Онлайн нь хөтөч хоорондын шууд холболт (WebRTC). Хоёр тал хоёулаа хатуу NAT-тай сүлжээнд (зарим гар утасны
  интернэт, оффис) байвал холбогдохгүй байж магадгүй — дэлгэц «Шууд холбогдож чадсангүй» гэж хэлнэ.
- Тоглоом шинэчлэх бүрд `tools/export_itch.sh` ажиллуулаад шинэ zip-ийг Uploads-д дахин оруулна (хуучныг устгана).
