extends Control
## Roguelike: тулаан хожсоны дараах шагнал. Шинэ хөзөр (өөрийн суваг руу орно, хуучин нь гарт буцна)
## эсвэл хамгийн үнэтэй хөзрийн зардлыг бууруулах сайжруулалтын аль нэгийг сонгоно.
## Үсрэх / доош = курсор, хөнгөн цохилт (эсвэл Enter) = батлах.

signal finished

const PixelFont := preload("res://scripts/pixel_font.gd")
const Cards := preload("res://scripts/cards.gd")
const Fighter := preload("res://scripts/fighter.gd")

const ROW_SIZE := Vector2(640, 100)
const ROW_GAP := 8.0
const ART_SIZE := 76.0
const ART_PAD := 8.0

var run
var options: Array = []
var cursor := 0
var done := false


func start(run_: RefCounted, rng: RandomNumberGenerator) -> void:
	run = run_
	size = Vector2(1280, 720)
	options = run.offer_rewards(rng)


func _process(_delta: float) -> void:
	if done:
		return
	if Input.is_action_just_pressed("p1_jump"):
		cursor = posmod(cursor - 1, options.size())
	if Input.is_action_just_pressed("p1_down"):
		cursor = posmod(cursor + 1, options.size())
	if Input.is_action_just_pressed("p1_heavy") or Input.is_action_just_pressed("ui_accept"):
		choose(cursor)
	queue_redraw()


## Сонголтыг батлаж run-д хэрэглээд дэлгэцийг хаана.
func choose(index: int) -> void:
	if done or options.is_empty():
		return
	done = true
	run.take_reward(options[clampi(index, 0, options.size() - 1)])
	finished.emit()
	queue_free()


## Өөрийн хөзрийн нийт хувь = өөрийн эхлэх damage (унах хувь).
func _start_damage() -> int:
	return Cards.total_cost(run.slots)


func _draw() -> void:
	var font := PixelFont.font()
	draw_rect(Rect2(Vector2(-2000, -2000), size + Vector2(4000, 4000)), Color(0.04, 0.03, 0.08, 0.97))
	draw_string(font, Vector2(0, 70), "Ялалт! Шагнал сонго", HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.LARGE)
	draw_string(font, Vector2(0, 104), "Дараагийн тулаан: %s   (%d / %d)" % [run.current()["name"], run.stage + 1, run.STAGES.size()],
		HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.SMALL, Color(1, 1, 1, 0.75))
	var x := (size.x - ROW_SIZE.x) / 2.0
	var y := 150.0
	for i in options.size():
		var o: Dictionary = options[i]
		var rect := Rect2(Vector2(x, y), ROW_SIZE)
		var selected := i == cursor
		draw_rect(rect, Color(1, 1, 1, 0.16 if selected else 0.06))
		if selected:
			draw_rect(rect, Color("e8593c"), false, 3.0)
		var text_x := x + 16.0
		var lines := _describe(o)
		if not o.get("upgrade", false):
			var art := Cards.art(o)
			if art:
				draw_texture_rect(art, Rect2(x + ART_PAD, y + ART_PAD, ART_SIZE, ART_SIZE), false)
				text_x = x + ART_PAD * 2 + ART_SIZE + 6.0
		for l in lines.size():
			draw_string(font, Vector2(text_x, y + 24 + l * 22), lines[l][0], HORIZONTAL_ALIGNMENT_LEFT,
				x + ROW_SIZE.x - 14.0 - text_x, PixelFont.SMALL, lines[l][1])
		y += ROW_SIZE.y + ROW_GAP
	draw_string(font, Vector2(0, 690), load("res://scripts/controls.gd").fmt("{jump}/{down}: сонгох     {heavy}: батлах"),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.SMALL, Color(1, 1, 1, 0.7))


## Мөр бүр [текст, өнгө].
func _describe(o: Dictionary) -> Array:
	var grey := Color(1, 1, 1, 0.78)
	var start := _start_damage()
	if o.get("upgrade", false):
		var t: int = run.upgrade_target()
		var c: Dictionary = run.slots[t]
		var pct := int(Fighter.UPGRADE_POWER * 100.0)
		return [["Сайжруулалт: %s" % Cards.display_name(c), Color.WHITE],
			["Нүүдлийн damage +%d%% (сайжруулалт бүрд)" % pct, grey],
			["Хувь нь %d%% хэвээр — таны унах хувь өөрчлөгдөхгүй" % c["cost"], grey],
			["Таны унах хувь %d%%" % start, Color(1, 1, 1, 0.6)]]
	var slot: int = o["slot"]
	var old: Dictionary = run.slots[slot]
	var sigil: Dictionary = Cards.SIGILS[o["sigil"]]
	var new_start: int = start - int(old["cost"]) + int(o["cost"])
	var risk: Array = Cards.pressure_text(start, new_start)
	var star := "★ ОНЦГОЙ  " if Cards.is_special(o) else ""
	return [["%s%s   ·   %s   ·   %d%%" % [star, Cards.display_name(o), Cards.slot_input(slot), o["cost"]], Color.WHITE],
		["Нүүдэл: %s" % Cards.move_desc(o), grey],
		["Sigil: %s — %s" % [sigil["name"], sigil["desc"]], grey],
		["Солих: %s. Таны унах хувь %d%% → %d%% %s" % [old["name"], start, new_start, risk[0]], risk[1]]]
