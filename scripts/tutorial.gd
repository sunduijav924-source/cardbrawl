extends Node2D
## Сургалт (13 богино алхам): алхам бүр нэг өгүүлбэр, дэлгэцийн тухайн хэсгийг (хөзөр, суваг, хувь, товч, HUD)
## тодруулж сумаар заана. Хөзрийн дэлгэцээс эхэлж, 3 хөзрөө сонгоод тайзан дээр хийж үзнэ.
## Алхам бүр: гарчиг, текст, бэлтгэл (enter), биелсэн эсэх (check). check-гүй алхам нь тайлбар:
## Enter эсвэл цохилтын товч дарж үргэлжлүүлнэ. Сүүлийн алхам нь хялбар компьютертэй жинхэнэ тулаан.

const PixelFont := preload("res://scripts/pixel_font.gd")
const FighterScript := preload("res://scripts/fighter.gd")
const Cards := preload("res://scripts/cards.gd")
const Ai := preload("res://scripts/ai.gd")
const Game := preload("res://scripts/game.gd")
const Controls := preload("res://scripts/controls.gd")
const CardGrid := preload("res://scripts/card_grid.gd")

## Сонголт хийхээс өмнөх түр хөзөр (HUD хоосон харагдахгүйн тулд): 3 суваг ({special}, {left}/{right}+{special}, {jump}+{special}) + гар.
const P1_DECK := ["fox", "snake", "rabbit", "turtle", "bull", "deer"]
const P2_DECK := ["turtle", "bear", "wolf", "falcon", "hedgehog", "fox"]
const CHARS_PER_SEC := 60.0
## «Хөзрийн дэлгэрэнгүй» алхамд заах хөзөр.
const PEEK_CARD := "fox"
const DONE_PAUSE := 1.3
const DUMMY_SPOT := Vector2(800, 380)
## Самбар: богино (1–2 мөр). Тодруулсан хэсэг дээд талд бол доор, доод талд бол дээр гарна.
## Өндөр нь текстээс хамаарна (_panel_rect): PANEL нь доод ирмэгээрээ, бусад нь дээд ирмэгээрээ байрлана.
const PANEL := Rect2(190, 596, 900, 84)
const PANEL_UP := Rect2(190, 160, 900, 84)
## Хөзрийн дэлгэцийн үед самбар дээд талд; заасан хэсэг дээд талд байвал дунд хэсэгт.
const PANEL_TOP := Rect2(150, 2, 980, 84)
const PANEL_MID := Rect2(150, 330, 980, 84)
## Тайлбарын текстийн хэмжээ (гарчиг, явц нь SMALL).
const TEXT_SIZE := PixelFont.MEDIUM
## Хөзрийн дэлгэц дүүрэн тул тэнд самбарын бичиг жижиг
const GRID_TEXT_SIZE := PixelFont.SMALL
const ACCENT := Color(1.0, 0.78, 0.35)
## HUD-ийн тодруулах хэсгүүд (дэлгэцийн координат).
const HUD_CARDS := Rect2(34, 76, 180, 68)
## Эцсийн тулаанд зорилгын бичиг хэдэн секунд харагдаад алга болно (тулаан, хөзрийн дэлгэцийг таглахгүй).
const FIGHT_BANNER_TIME := 4.0

var main
var p1
var p2
var steps: Array = []
var step := -1
var reveal := 0.0
var done_timer := -1.0
var finished := false
var note := ""
var sub := 0
## Энэ алхамд хүүхэлдэйг цохисон нүүдлүүд (нэр → тоо), тоглогчийн эффектүүд (төрөл → тоо).
var hits := {}
var fx_counts := {}
var p2_kos := 0
var rewards := 0
var p1_was_dead := false
var picker_started := false
## Хөзрийн дэлгэц (тайлбар ба сонголтын алхмуудад).
var grid
var dummy_clock := 0
var ui: Control
## «Таны хөзрүүд» алхамд ашигласан тусгай нүүдлүүд.
var specials_used := {}
var fight_time := 0.0


## Сургалтын тогтмол хөзрүүд (main.gd тулаанч үүсгэхэд дуудна).
static func give_cards(f, side: int) -> void:
	var deck: Array = P1_DECK if side == 0 else P2_DECK
	for i in Cards.Slot.size():
		f.set_slot(i, Cards.card(deck[i]))
	f.hand = deck.slice(Cards.Slot.size()).map(func(id): return Cards.card(id))


func setup(main_) -> void:
	main = main_
	p1 = main.fighters[0]
	p2 = main.fighters[1]
	process_mode = Node.PROCESS_MODE_ALWAYS
	main.auto_respawn = true
	main.balance_enabled = false
	main.balance_rewarded.connect(func(w): rewards += 1 if w == p1 else 0)
	main.input_hooks[1] = _dummy_idle
	for f in main.fighters:
		f.stocks = 99
	p2.damaged.connect(_on_p2_damaged)
	p2.died.connect(func(_f): p2_kos += 1)
	p1.fx.connect(_on_p1_fx)
	var layer := CanvasLayer.new()
	layer.layer = 11
	layer.add_to_group("centered_ui")
	add_child(layer)
	ui = Control.new()
	ui.size = Vector2(1280, 720)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_ui)
	layer.add_child(ui)
	steps = _make_steps()
	_go(0)


func _make_steps() -> Array:
	return [
		# Хөзрийн дэлгэц: 3 хурдан тайлбар (Enter), дараа нь сонголт. Алхам бүр дэлгэцийн тухайн хэсэг рүү сумаар заана.
		{"title": "Хөзрүүд", "enter": _open_grid, "grid": true, "box": _box_cards,
			"text": "Эдгээр бол хөзрүүд. Хөзөр бүр нэг тусгай чадвартай — дээр нь дарвал тайлбар гарна."},
		{"title": "Хөзрийн дэлгэрэнгүй", "grid": true, "enter": _start_peek, "check": _check_peek, "box": _box_peek,
			"text": "%s хөзөр дээр дарж дэлгэрэнгүйг нь үз (эсвэл курсороор очоод {heavy})." % Cards.CARDS[PEEK_CARD]["name"]},
		{"title": "Сувгууд", "grid": true, "enter": _end_peek, "box": _box_slots,
			"text": "3 хөзрөө эдгээр сувагт тавина. Тулаанд: {special} · {left}/{right}+{special} · {jump}+{special}."},
		{"title": "Дайснаа унагаах хувь", "grid": true, "box": func(): return Rect2(270, 82, 400, 100),
			"text": "Хөзрүүдийн хувийн нийлбэр. Тулаанд дайсны «Унагах»-д гарна: хүчтэй хөзөр = эмзэг."},
		{"title": "Хөзрөө сонго", "grid": true, "enter": _start_draft, "check": _check_draft, "box": func(): return CardGrid.RECOMMEND_RECT,
			"text": "Хөзрөө суваг руу чирж тавь, эсвэл «★ Санал болгох». Дараа нь «Үргэлжлүүлэх»."},
		# Тулаан
		{"title": "Товчнууд", "box": func(): return Rect2(150, 684, 980, 32),
			"text": "Доорх мөр бол товчны заавар — мартвал эндээс хар. H товч нууна."},
		{"title": "Цохилт", "enter": _show_dummy, "check": func(): return hits.get("light", 0) >= 2 and hits.get("heavy", 0) >= 1,
			"progress": func(): return "хөнгөн %d / 2 · хүнд %d / 1" % [mini(hits.get("light", 0), 2), mini(hits.get("heavy", 0), 1)],
			"text": "{heavy} богино = хөнгөн, барьж тавих = хүчтэй. Хөнгөн ×2, хүчтэй ×1."},
		{"title": "Унагах хувь", "enter": _prepare_ko, "check": func(): return p2_kos >= 1, "box": func(): return Rect2(36, 20, 380, 48),
			"text": "Энэ бол таны «Унагах» хувь. Өндөр бол дайсан хол нисдэг. Хүүхэлдэйг тайзнаас шид!"},
		{"title": "Хаалт", "enter": _start_dummy_attack, "check": func(): return fx_counts.get("block", 0) >= 3,
			"progress": func(): return "%d / 3" % fx_counts.get("block", 0),
			"text": "{shield} барь — хаалт. 3 цохилт хаа."},
		{"title": "Таны хөзрүүд", "enter": _show_dummy, "check": func(): return specials_used.size() >= 3, "box": func(): return HUD_CARDS,
			"progress": func(): return "%d / 3" % specials_used.size(), "text_fn": _specials_text},
		{"title": "Сэргэлт", "enter": _start_recovery, "check": _check_recovery,
			"text": "Тайзнаас шидэгдлээ! {jump}, {jump}, дараа нь {jump}+{special} — буц."},
		{"title": "Хөзрийн үе", "enter": _start_card_phase, "check": _check_card_phase, "grid": true, "box": func(): return CardGrid.CONTINUE_RECT,
			"text": "Амь алдахад нэг хөзрөө сольж болно. Солихгүй бол «Үргэлжлүүлэх»."},
		{"title": "Шалгалт", "enter": _start_final, "fight": true,
			"text": "Сүүлийн шалгалт: тус бүр 2 амь. Ялаарай!"},
	]


## «Хөзрийн дэлгэрэнгүй» алхам: тоглогч энэ хөзөр дээр дарж (эсвэл курсороор) дэлгэрэнгүй цонхыг нээнэ.
func _start_peek() -> void:
	grid.locked = false


func _check_peek() -> bool:
	if grid == null or not is_instance_valid(grid):
		return false
	var p: Dictionary = grid.picks[0]
	return p["stage"] == "slot" and grid._ids(p)[p["cursor"]] == PEEK_CARD


## Дэлгэрэнгүй цонхыг хааж, тайлбарын алхмуудад хөзрийн дэлгэцийг дахин түгжинэ (цонхонд тавьсан хөзрийг ч цэвэрлэнэ).
func _end_peek() -> void:
	if grid == null or not is_instance_valid(grid):
		return
	var p: Dictionary = grid.picks[0]
	p["stage"] = "card"
	p["chosen"] = []
	grid.locked = true


func _box_peek() -> Rect2:
	if grid == null or not is_instance_valid(grid) or grid.picks[0]["stage"] == "slot":
		return Rect2()
	return grid._tile_rect(grid.order.find(PEEK_CARD))


## Тодруулах хэсгүүд (1280×720 координат, хөзрийн дэлгэцийн зохиомжоос).
func _box_cards() -> Rect2:
	if grid == null or not is_instance_valid(grid):
		return Rect2()
	# Мөр бүрийн урт өөр байж болох тул бүх хөзрийг нэгтгэнэ (эхний ба сүүлийнх хангалтгүй)
	var r: Rect2 = grid._tile_rect(0)
	for i in grid.order.size():
		r = r.merge(grid._tile_rect(i))
	return r


func _box_slots() -> Rect2:
	if grid == null or not is_instance_valid(grid):
		return Rect2()
	return grid._slot_rect(0).merge(grid._slot_rect(Cards.Slot.size() - 1))


func _go(i: int) -> void:
	step = i
	reveal = 0.0
	done_timer = -1.0
	note = ""
	sub = 0
	hits = {}
	fx_counts = {}
	p2_kos = 0
	specials_used = {}
	fight_time = 0.0
	var s: Dictionary = steps[i]
	if s.has("enter"):
		s["enter"].call()


func _text() -> String:
	var s: Dictionary = steps[step]
	return Controls.fmt(s["text_fn"].call() if s.has("text_fn") else s["text"])


func _process(delta: float) -> void:
	ui.queue_redraw()
	queue_redraw()
	if step < 0:
		return
	# Хүүхэлдэй дахин төрсний дараа ч шууд цохигдоно (эцсийн тулаанаас бусад үед)
	if not steps[step].get("fight", false) and p2.visible:
		p2.invuln = 0.0
	var text := _text()
	reveal = minf(reveal + delta * CHARS_PER_SEC, float(text.length()))
	var advance: bool = Input.is_action_just_pressed("ui_accept") or Input.is_action_just_released("p1_heavy")
	if finished:
		return
	var s: Dictionary = steps[step]
	if done_timer >= 0.0:
		done_timer -= delta
		if done_timer < 0.0 and step + 1 < steps.size():
			_go(step + 1)
		return
	if s.get("fight", false):
		fight_time += delta
		return
	if p1.state == FighterScript.State.ATTACK and p1.attack_name.begins_with("special"):
		specials_used[p1.attack_name] = true
	if not s.has("check"):
		# Тайлбар алхам: эхний дарахад бүх текст, дараагийнх нь үргэлжлүүлнэ
		if advance:
			if reveal < text.length():
				reveal = text.length()
			else:
				_go(step + 1)
		return
	if s["check"].call():
		done_timer = DONE_PAUSE


# --- Алхмуудын бэлтгэл ба шалгуур ---

func _check_on_main() -> bool:
	return p1.grounded and p1.global_position.y > 450.0


func _check_special(move: String) -> bool:
	return p1.state == FighterScript.State.ATTACK and p1.attack_name == move


## Тоглогчийн сонгосон 3 хөзөр товчтой нь: «I: Үнэг · A/D + I: Могой · W + I: Туулай».
func _specials_text() -> String:
	var parts: Array = []
	for slot in Cards.Slot.size():
		var c: Dictionary = p1.slots[slot]
		var mark := "✓ " if specials_used.has(Cards.SLOT_MOVES[slot]) else ""
		parts.append("%s%s: %s" % [mark, Cards.SLOT_INPUT[slot], c.get("name", "—")])
	return "3 хөзрөө бүгдийг хий (бараан = хүлээх хугацаа):\n" + "   ·   ".join(parts)


## Хөзрийн дэлгэцийг (зөвхөн харуулах) нээнэ. Тоглоом зогсоно.
func _open_grid() -> void:
	_park_dummy()
	get_tree().paused = true
	grid = CardGrid.new()
	main.card_layer.add_child(grid)
	grid.start(main.fighters, [], main.rng, 1, -1, true)
	grid.locked = true
	grid.show_only = 0


func _start_draft() -> void:
	grid.picks[0]["cursor"] = 0
	grid._reset_action(grid.picks[0])
	grid.time_left = 600.0
	grid.locked = false


func _check_draft() -> bool:
	if is_instance_valid(grid):
		return false
	grid = null
	get_tree().paused = false
	for f in main.fighters:
		f.damage = f.start_damage
	return true


func _park_dummy() -> void:
	main.input_hooks[1] = _dummy_idle
	p2.state = FighterScript.State.DEAD
	p2.visible = false
	p2.global_position = Vector2(640, -200)
	p2.velocity = Vector2.ZERO


func _show_dummy() -> void:
	main.input_hooks[1] = _dummy_idle
	if p2.state == FighterScript.State.DEAD:
		p2.respawn(DUMMY_SPOT)
	p2.invuln = 0.0


func _prepare_ko() -> void:
	_show_dummy()
	p2.damage = maxf(p2.damage, 60.0)


func _start_dummy_attack() -> void:
	_show_dummy()
	main.input_hooks[1] = _dummy_attack


func _start_recovery() -> void:
	_park_dummy()
	p1_was_dead = false
	_launch_p1()


func _launch_p1() -> void:
	p1.global_position = Vector2(200, 430)
	p1.velocity = Vector2(-60, -100)
	p1.state = FighterScript.State.NORMAL
	p1.jumps_left = FighterScript.MAX_JUMPS
	p1.air_up_used = false
	p1.fast_fall = false
	p1.hitstun_time = 0.0
	p1.invuln = 0.0
	p1.grounded = false


func _check_recovery() -> bool:
	if p1.state == FighterScript.State.DEAD:
		p1_was_dead = true
		note = "Унасан! Дахиад оролдоорой."
		return false
	if p1_was_dead:
		# Дахин төрсний дараа дахин тайзны гадна шиднэ
		p1_was_dead = false
		_launch_p1()
		return false
	return _check_on_main() and absf(p1.global_position.x - main.MAIN_PLATFORM.get_center().x) < main.MAIN_PLATFORM.size.x / 2.0


func _start_card_phase() -> void:
	_park_dummy()
	picker_started = true
	main._card_phase()
	# Хүүхэлдэйн сонголтыг компьютер хийнэ, баганыг нь нууна
	for c in main.card_layer.get_children():
		if "picks" in c:
			if "show_only" in c:
				c.show_only = 0
			for pk in c.picks:
				if pk["fighter"] == p2:
					pk["ai"] = true


func _check_card_phase() -> bool:
	if not picker_started or get_tree().paused:
		return false
	return not main.card_layer.get_children().any(func(c): return "picks" in c)


func _start_final() -> void:
	main.input_hooks[1] = null
	main.auto_respawn = false
	main.ai = Ai.new("p2_", main.match_seed + 1)
	main.ai.difficulty = Game.rules()["ai"]
	main.balance = 0.0
	main.balance_enabled = true
	for f in main.fighters:
		f.stocks = Game.rules()["stocks"]
		f.empowered = false
		f.respawn(main.SPAWNS[f.player_id - 1])
	main.show_start_score()


func on_game_over(winner) -> void:
	finished = true
	Game.set_tutorial_done()
	var won: bool = winner == p1
	steps[step]["title"] = "Сургалт дууслаа"
	steps[step]["text"] = ("Ялалт! " if won else "Ялагдлаа, гэхдээ одоо дүрмийг мэднэ. ") \
		+ "Аялал эсвэл онлайнаар тоглоорой.\nЦэс рүү буцна... (Enter: шууд)"
	reveal = 0.0


# --- Хүүхэлдэй ---

func _dummy_idle() -> int:
	return 0


## Тоглогч руу ойртож, хааяа хөнгөн цохилт хийнэ. Тоглогч тавцан дээр байвал үсэрч хүрнэ.
func _dummy_attack() -> int:
	dummy_clock += 1
	var dx: float = p1.global_position.x - p2.global_position.x
	var dy: float = p1.global_position.y - p2.global_position.y
	var toward: int = FighterScript.BTN_RIGHT if dx > 0.0 else FighterScript.BTN_LEFT
	if dy < -60.0 and p2.grounded and absf(dx) < 160.0 and dummy_clock % 30 < 2:
		return toward | FighterScript.BTN_JUMP
	if dy > 60.0 and p2.grounded and p1.grounded and dummy_clock % 30 < 2:
		return FighterScript.BTN_DOWN
	if absf(dx) > 70.0:
		return toward
	if dummy_clock % 50 < 2:
		return FighterScript.BTN_HEAVY | toward
	return 0


func _on_p2_damaged(_victim, attacker, _amount: float) -> void:
	if attacker == p1:
		var name: String = attacker.attack_name
		hits[name] = hits.get(name, 0) + 1


func _on_p1_fx(kind, _pos, _dir, _strength, _color) -> void:
	fx_counts[kind] = fx_counts.get(kind, 0) + 1


# --- Зураг ---

## Сургалтын самбар харагдах эсэх: эцсийн тулаанд (дуусахаас өмнө) болон сургалтын бус хөзрийн дэлгэцийн үед нуугдана.
func panel_visible() -> bool:
	if step < 0:
		return false
	var s: Dictionary = steps[step]
	if s.get("fight", false) and not finished:
		return false
	return not (_card_screen_open() and not s.get("grid", false))


func _card_screen_open() -> bool:
	return main.card_layer.get_children().any(func(c): return "picks" in c)


## Тодруулах хэсгийг анивчих хүрээгээр хүрээлж, түүн рүү хөдөлгөөнт сумаар заана
## (хэсэг дээд талд бол доороос дээш, бусад үед дээрээс доош).
func _draw_pointer(box: Rect2, pulse: float) -> void:
	ui.draw_rect(box.grow(4), Color(ACCENT, 0.5 + 0.45 * pulse), false, 3.0)
	var up: bool = box.get_center().y < 300.0
	var bob := 8.0 * pulse
	var tip := Vector2(box.get_center().x, box.end.y + 10 + bob) if up else Vector2(box.get_center().x, box.position.y - 10 - bob)
	var dir := -1.0 if up else 1.0
	var tail := tip - Vector2(0, 46) * dir
	ui.draw_line(tail, tip, ACCENT, 5.0)
	ui.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-13, -16 * dir), tip + Vector2(13, -16 * dir)]), ACCENT)


## Самбарын өндрийг бүтэн текстэд (бичигдэж дуусаагүй ч) тааруулна. PANEL доод ирмэгээрээ тогтмол.
func _panel_rect(base: Rect2, font: Font) -> Rect2:
	var width := base.size.x - 40
	var ts := _text_size()
	var h := 0.0
	for line in _text().split("\n"):
		h += maxf(font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, ts).y, ts + 2)
	var min_h: float = base.size.y if ts == TEXT_SIZE else 0.0
	var r := Rect2(base.position, Vector2(base.size.x, maxf(min_h, 44.0 + h + (22.0 if note != "" else 0.0))))
	if base == PANEL:
		r.position.y = base.end.y - r.size.y
	return r


func _text_size() -> int:
	return GRID_TEXT_SIZE if step >= 0 and step < steps.size() and steps[step].get("grid", false) else TEXT_SIZE


func _draw_ui() -> void:
	if step < 0:
		return
	var font := PixelFont.font()
	var s: Dictionary = steps[step]
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
	# Эцсийн тулаан: самбаргүй, эхэнд нь зорилгыг хэдэн секунд жижиг бичгээр
	if s.get("fight", false) and not finished and fight_time < FIGHT_BANNER_TIME and not _card_screen_open():
		var a := clampf(FIGHT_BANNER_TIME - fight_time, 0.0, 1.0)
		ui.draw_string(font, Vector2(0, 130), _text(), HORIZONTAL_ALIGNMENT_CENTER, ui.size.x, TEXT_SIZE, Color(ACCENT, a))
	if not panel_visible():
		return
	var box: Rect2 = s["box"].call() if s.has("box") and not finished else Rect2()
	if box.has_area():
		_draw_pointer(box, pulse)
	# Хөзрийн дэлгэцийн үед самбар дээд талд (хөзрүүдийг таглахгүй); тулаанд тодруулсан хэсгийг таглахгүй талд
	var panel: Rect2 = PANEL
	if s.get("grid", false):
		panel = PANEL_TOP
	elif box.has_area() and box.get_center().y > 400.0:
		panel = PANEL_UP
	panel = _panel_rect(panel, font)
	if s.get("grid", false) and box.has_area() and box.intersects(panel):
		panel = _panel_rect(PANEL_MID, font)
	ui.draw_rect(panel, Color(0.05, 0.04, 0.09, 0.95))
	ui.draw_rect(panel, Color(ACCENT, 0.7), false, 2.0)
	var head: String = "Сургалт %d / %d  ·  %s" % [step + 1, steps.size(), s["title"]] if not finished else s["title"]
	ui.draw_string(font, panel.position + Vector2(20, 22), head, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, ACCENT)
	var text := _text().left(int(reveal))
	# Пиксел фонт мөр шилжүүлэх тэмдэгтийг ч зурдаг тул мөр бүрийг тусад нь зурна
	var ts := _text_size()
	var y := 34.0 + ts * 0.8
	var width := panel.size.x - 40
	for line in text.split("\n"):
		ui.draw_multiline_string(font, panel.position + Vector2(20, y), line, HORIZONTAL_ALIGNMENT_LEFT,
			width, ts, -1, Color(1, 1, 1, 0.92))
		y += maxf(font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, ts).y, ts + 2)
	var right := ""
	var color := Color(1, 1, 1, 0.75)
	if done_timer >= 0.0:
		right = "✓ Сайн байна!"
		color = Color("8fd694")
	elif finished:
		right = "Enter ▶"
	elif not s.has("check") and not s.get("fight", false):
		right = "Enter ▶"
		color = Color(ACCENT, 0.6 + 0.4 * pulse)
	elif s.has("progress"):
		right = s["progress"].call()
	ui.draw_string(font, Vector2(panel.end.x - 420, panel.position.y + 22), right, HORIZONTAL_ALIGNMENT_RIGHT, 400, PixelFont.SMALL, color)
	if note != "":
		ui.draw_string(font, panel.position + Vector2(20, panel.size.y - 10), note, HORIZONTAL_ALIGNMENT_LEFT, 600, PixelFont.SMALL, Color("e8593c"))
