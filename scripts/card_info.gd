extends Control
## Тулаан дундаа Tab барихад гарах хөзрийн дэлгэрэнгүй: хоёр талын 3 суваг, нүүдэл, sigil, хувь, дайсны эхлэх damage.

const Cards := preload("res://scripts/cards.gd")
const CardEffects := preload("res://scripts/card_effects.gd")
const PixelFont := preload("res://scripts/pixel_font.gd")

const COLUMN_X := [50.0, 670.0]
const ROW_H := 132.0
const ART := 96.0

var fighters: Array = []


func setup(fighters_: Array) -> void:
	fighters = fighters_
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(_delta: float) -> void:
	var show := Input.is_action_pressed("card_info")
	if show != visible:
		visible = show
	if visible:
		queue_redraw()


func _draw() -> void:
	var font := PixelFont.font()
	draw_rect(Rect2(Vector2(-2000, -2000), size + Vector2(4000, 4000)), Color(0.04, 0.03, 0.08, 0.98))
	draw_string(font, Vector2(0, 44), "Хөзрүүд", HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.MEDIUM)
	for i in mini(fighters.size(), 2):
		_draw_fighter(fighters[i], COLUMN_X[i], font)
	draw_string(font, Vector2(0, 690), "Хөзөр = тусгай нүүдэл + sigil.  Зардал (%) = эхлэх damage: их % = эмзэг",
		HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.SMALL, Color(1, 1, 1, 0.7))


func _draw_fighter(f, x: float, font: Font) -> void:
	draw_string(font, Vector2(x, 100), "P%d" % f.player_id, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.MEDIUM, f.body_color)
	var y := 120.0
	for s in Cards.Slot.size():
		var c: Dictionary = f.slots[s]
		var rect := Rect2(Vector2(x, y), Vector2(560, ROW_H - 8.0))
		draw_rect(rect, Color(1, 1, 1, 0.07))
		var text_x := x + 14.0
		var art := Cards.art(c)
		if art:
			draw_texture_rect(art, Rect2(x + 8, y + 8, ART, ART), false)
			text_x = x + 8 + ART + 12
		if c.is_empty():
			draw_string(font, Vector2(text_x, y + 30), "(хоосон)", HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, Color(1, 1, 1, 0.5))
		else:
			var sigil_lines: Array = []
			for key in Cards.sigils(c):
				sigil_lines.append("%s — %s" % [Cards.SIGILS[key]["name"], Cards.SIGILS[key]["desc"]])
			var width := x + rect.size.x - 12 - text_x
			draw_string(font, Vector2(text_x, y + 26), "%s   ·   %d%%" % [Cards.display_name(c), c["cost"]],
				HORIZONTAL_ALIGNMENT_LEFT, width, PixelFont.SMALL, Color.WHITE)
			draw_string(font, Vector2(text_x, y + 48), "%s   ·   %s, cooldown %.1fс" % [Cards.slot_input(s),
				Cards.role_name(c), CardEffects.cooldown(c)], HORIZONTAL_ALIGNMENT_LEFT, width, PixelFont.SMALL, Cards.role_color(c).lightened(0.3))
			draw_string(font, Vector2(text_x, y + 70), "Нүүдэл: %s" % Cards.move_desc(c),
				HORIZONTAL_ALIGNMENT_LEFT, width, PixelFont.SMALL, Color(1, 1, 1, 0.85))
			for k in sigil_lines.size():
				draw_string(font, Vector2(text_x, y + 92 + k * 20), "Sigil: %s" % sigil_lines[k],
					HORIZONTAL_ALIGNMENT_LEFT, width, PixelFont.SMALL, Color(1, 1, 1, 0.7))
		y += ROW_H
	draw_string(font, Vector2(x, y + 22), "Нийт %d%%: таны амь бүр ийм damage-тай эхэлнэ (дайсны «Унагах»-д гарна)" % int(f.card_cost),
		HORIZONTAL_ALIGNMENT_LEFT, 560, PixelFont.SMALL, Color("8fd694"))
	var foe = f.opponents[0] if not f.opponents.is_empty() else f
	draw_string(font, Vector2(x, y + 44), "Таны унагах хувь (дайсны damage): %d%%" % int(round(foe.damage)),
		HORIZONTAL_ALIGNMENT_LEFT, 560, PixelFont.SMALL, Color("ff8a6e"))
