extends RefCounted
## 8-бит пиксел фонт (GNU Unifont, assets/fonts/). Пиксел нь 16-ын үржвэр хэмжээнд л тод харагдана:
## SMALL (16), MEDIUM (32), LARGE (48), HUGE (64). Label, Button нь төслийн theme-ээр (project.godot) авна,
## draw_string() дуудлагууд font()-ыг ашиглана.

const PATH := "res://assets/fonts/unifont.otf"
const SMALL := 16
const MEDIUM := 32
const LARGE := 48
const HUGE := 64

static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = load(PATH) if ResourceLoader.exists(PATH) else ThemeDB.fallback_font
		# .import тохиргоо (git-д ордоггүй) алдагдсан ч пикселүүд тод байна. Theme ч ижил resource-ийг ашиглана.
		if _font is FontFile:
			_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			_font.hinting = TextServer.HINTING_NONE
			_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			_font.allow_system_fallback = false
	return _font
