extends Control
## Амь алдсаны дараах хөзрийн үе. Тоглогч бүр зэрэг 1 сонголт хийнэ:
## амь алдсан тал 4-өөс (гараас 3 + шинэ 1), нөгөө нь гараас 3-аас. «Солихгүй» гэж бас болно.
## Үйлдэл хоёр төрөл (зүүн/баруун товчоор сэлгэнэ):
##   Солих: хөзөр өөрийн төрлийн сувгийг солиж, хуучин нь гарт буцна.
##   Нэгтгэх (merge): хөзрийн sigil-ийг сонгосон сувгийн хөзөрт шилжүүлнэ. Эх хөзөр алга болно.
## Үсрэх/доош = курсор, хөнгөн цохилт = батлах. 15 секунд дуусвал курсор дээрхийг автоматаар батална.

signal finished
## Онлайнд: өөрийн сонголтоо батлахад (сүлжээгээр өрсөлдөгч рүү илгээнэ).
signal local_confirmed(choice)

const PixelFont := preload("res://scripts/pixel_font.gd")
const Cards := preload("res://scripts/cards.gd")

const TIME_LIMIT := 15.0
const OFFER_COUNT := 3
const ROW_SIZE := Vector2(540, 92)
const ROW_GAP := 6.0
const COLUMN_X := [60.0, 680.0]
const ART_SIZE := 64.0
const ART_PAD := 6.0

## {fighter, options, cursor, target, done, lost, fresh_id}. target: -1 = солих, 0..2 = тэр суваг руу нэгтгэх.
var picks: Array = []
var time_left := TIME_LIMIT


## ai_player: компьютерийн тоглогчийн индекс (0-ээс), -1 бол компьютергүй.
## net_local: онлайнд өөрийн талын индекс. Нөгөө талын сонголтыг apply_remote() өгнө. -1 бол онлайн биш.
func start(fighters: Array, losers: Array, rng: RandomNumberGenerator, ai_player: int = -1, net_local: int = -1) -> void:
	size = Vector2(1280, 720)
	for f in fighters:
		var lost: bool = losers.has(f)
		var options: Array = Cards.offer(f, rng, OFFER_COUNT)
		var fresh := Cards.draw_new(f, rng) if lost else {}
		if not fresh.is_empty():
			options.append(fresh)
		options.append({})
		picks.append({"fighter": f, "options": options, "cursor": 0, "target": -1, "done": false,
			"lost": lost, "fresh_id": fresh.get("id", ""),
			"ai": f.player_id - 1 == ai_player, "ai_wait": 1.0,
			"remote": net_local >= 0 and f.player_id - 1 != net_local,
			# Онлайнд өөрийн талыг үргэлж P1-ийн товчоор удирдана
			"prefix": "p1_" if net_local >= 0 else f.prefix})


func _process(delta: float) -> void:
	time_left -= delta
	for p in picks:
		if p["done"] or p["remote"]:
			continue
		if p["ai"]:
			# Компьютер эхний сонголтоо (санамсаргүй seed-ээр холигдсон) үлдээж батална
			p["ai_wait"] -= delta
			if p["ai_wait"] <= 0.0:
				_confirm(p)
			continue
		var prefix: String = p["prefix"]
		var n: int = p["options"].size()
		if Input.is_action_just_pressed(prefix + "jump"):
			p["cursor"] = posmod(p["cursor"] - 1, n)
			p["target"] = -1
		if Input.is_action_just_pressed(prefix + "down"):
			p["cursor"] = posmod(p["cursor"] + 1, n)
			p["target"] = -1
		var step := int(Input.is_action_just_pressed(prefix + "right")) - int(Input.is_action_just_pressed(prefix + "left"))
		if step != 0:
			var choices := actions(p["fighter"], p["options"][p["cursor"]])
			p["target"] = choices[posmod(choices.find(p["target"]) + step, choices.size())]
		if Input.is_action_just_pressed(prefix + "light") or time_left <= 0.0:
			_confirm(p)
			if picks.any(func(o): return o["remote"]):
				local_confirmed.emit([p["cursor"], p["target"]])
	queue_redraw()
	if picks.all(func(p): return p["done"]):
		set_process(false)
		finished.emit()
		queue_free()


## Онлайн: өрсөлдөгчийн сонголт сүлжээгээр ирсэн.
func apply_remote(choice: Array) -> void:
	for p in picks:
		if p["remote"] and not p["done"]:
			p["cursor"] = clampi(int(choice[0]), 0, p["options"].size() - 1)
			p["target"] = int(choice[1])
			_confirm(p)


## Батлаагүй бүх сонголтыг одоогийн курсороор батална (өөрийн тал, онлайнд илгээнэ). Тестэд ашиглана.
func confirm_local_now() -> void:
	for p in picks:
		if not p["done"] and not p["remote"]:
			_confirm(p)
			if picks.any(func(o): return o["remote"]):
				local_confirmed.emit([p["cursor"], p["target"]])


## Хөзөрт боломжтой үйлдлүүд: -1 (солих) + sigil-ийг нь хараахан агуулаагүй сувгууд (нэгтгэх).
static func actions(f, card: Dictionary) -> Array:
	var out: Array = [-1]
	if card.is_empty():
		return out
	for s in f.slots.size():
		var target: Dictionary = f.slots[s]
		if not target.is_empty() and target.get("id") != card["id"] and not Cards.has_sigil(target, card["sigil"]):
			out.append(s)
	return out


func _confirm(p: Dictionary) -> void:
	var card: Dictionary = p["options"][p["cursor"]]
	if card.is_empty():
		pass
	elif p["target"] >= 0:
		p["fighter"].merge(card, p["target"])
	else:
		p["fighter"].swap_in(card)
	p["done"] = true


func _draw() -> void:
	var font := PixelFont.font()
	draw_rect(Rect2(Vector2(-2000, -2000), size + Vector2(4000, 4000)), Color(0.04, 0.03, 0.08, 0.97))
	draw_string(font, Vector2(0, 56), "Хөзрийн үе   %d" % ceili(maxf(time_left, 0.0)),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.MEDIUM)
	draw_string(font, Vector2(0, 690), load("res://scripts/controls.gd").fmt("{jump}/{down}: сонгох     {left}/{right}: солих ↔ нэгтгэх     {light}: батлах"),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.SMALL, Color(1, 1, 1, 0.7))
	for i in picks.size():
		_draw_pick(picks[i], COLUMN_X[i], font)


func _draw_pick(p: Dictionary, x: float, font: Font) -> void:
	var f = p["fighter"]
	var title := "P%d   %s" % [f.player_id, "амь алдсан: 4-өөс сонго" if p["lost"] else "3-аас сонго"]
	if p["done"]:
		title += "   ✓ Бэлэн"
	draw_string(font, Vector2(x, 120), title, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.MEDIUM, f.body_color)
	var y := 140.0
	for i in p["options"].size():
		var card: Dictionary = p["options"][i]
		var rect := Rect2(Vector2(x, y), ROW_SIZE)
		var selected: bool = i == p["cursor"]
		draw_rect(rect, Color(1, 1, 1, 0.16 if selected else 0.06))
		if selected:
			draw_rect(rect, Color("8fd694") if p["done"] else f.body_color, false, 3.0)
		var art := Cards.art(card)
		var text_x := x + 14.0
		if art:
			draw_texture_rect(art, Rect2(x + ART_PAD, y + ART_PAD, ART_SIZE, ART_SIZE), false)
			text_x = x + ART_PAD * 2 + ART_SIZE + 6
		var target: int = p["target"] if selected else -1
		var lines := _describe_option(f, card, card.get("id", "") == p["fresh_id"], target)
		for l in lines.size():
			draw_string(font, Vector2(text_x, y + 22 + l * 20), lines[l][0], HORIZONTAL_ALIGNMENT_LEFT,
				x + ROW_SIZE.x - 14 - text_x, PixelFont.SMALL, lines[l][1])
		y += ROW_SIZE.y + ROW_GAP


## Мөр бүр [текст, өнгө]. Мөр: гарчиг, нүүдэл, sigil, өөрчлөлтийн үр дагавар.
func _describe_option(f, card: Dictionary, fresh: bool, target: int) -> Array:
	var grey := Color(1, 1, 1, 0.75)
	if card.is_empty():
		return [["Солихгүй", Color.WHITE], ["Одоогийн хөзрүүдээ үлдээнэ", grey],
			["Эхлэх damage %d%% хэвээр" % int(f.start_damage), grey]]
	var slot: int = card["slot"]
	var sigil: Dictionary = Cards.SIGILS[card["sigil"]]
	var head := "%s%s   ·   %s (%s)   ·   %d%%" % ["★ ШИНЭ  " if fresh else "", Cards.display_name(card),
		Cards.SLOT_NAMES[slot], Cards.slot_input(slot), card["cost"]]
	var out: Array = [[head, Color.WHITE], ["Нүүдэл: %s" % Cards.move_desc(card), grey],
		["Sigil: %s — %s" % [sigil["name"], sigil["desc"]], grey]]
	var can_merge := actions(f, card).size() > 1
	if target >= 0:
		var into: Dictionary = f.slots[target]
		var merged_start := int(f.start_damage + ceilf(float(card["cost"]) / 2.0))
		var risk: Array = Cards.risk_text(int(f.start_damage), merged_start)
		out.append(["◀▶ Нэгтгэх: %s-д «%s» нэмнэ. Эхлэх %d%% → %d%% %s" % [Cards.display_name(into), sigil["name"],
			int(f.start_damage), merged_start, risk[0]], risk[1]])
		return out
	var old: Dictionary = f.slots[slot]
	var new_start := int(f.start_damage - float(old.get("cost", 0)) + float(card["cost"]))
	var risk: Array = Cards.risk_text(int(f.start_damage), new_start)
	out.append(["Солих: %s. Эхлэх %d%% → %d%% %s%s" % [old.get("name", "—"), int(f.start_damage), new_start, risk[0],
		"  ◀▶" if can_merge else ""], risk[1]])
	return out
