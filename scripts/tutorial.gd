extends Node2D
## Сургалт: бодит тоглоом шиг хөзрийн дэлгэцээс эхэлнэ. Хөтлөгч 10 хөзрийг нэг нэгээр нь тайлбарлаж,
## тоглогч 3 хөзрөө сонгоод тэр хөзрүүдээрээ тайзан дээр хийж үзнэ.
## Алхам бүр: гарчиг, текст, бэлтгэл (enter), биелсэн эсэх (check). check-гүй алхам нь тайлбар:
## Enter эсвэл J дарж үргэлжлүүлнэ. Сүүлийн алхам нь хялбар компьютертэй жинхэнэ тулаан.

const PixelFont := preload("res://scripts/pixel_font.gd")
const FighterScript := preload("res://scripts/fighter.gd")
const Cards := preload("res://scripts/cards.gd")
const Ai := preload("res://scripts/ai.gd")
const Game := preload("res://scripts/game.gd")
const Controls := preload("res://scripts/controls.gd")
const CardGrid := preload("res://scripts/card_grid.gd")

## Сонголт хийхээс өмнөх түр хөзөр (HUD хоосон харагдахгүйн тулд): суваг (дунд, хажуу, дээш) + гар.
const P1_DECK := ["fox", "snake", "rabbit", "turtle", "bull", "deer"]
const P2_DECK := ["turtle", "bear", "wolf", "falcon", "hedgehog", "fox"]
const CHARS_PER_SEC := 60.0
const DONE_PAUSE := 1.3
const FINAL_STOCKS := 2
const FINAL_AI_DIFFICULTY := 0.4
const DUMMY_SPOT := Vector2(800, 380)
const PANEL := Rect2(150, 566, 980, 144)
## Хөзрийн дэлгэцийн үед самбар дээд талд.
const PANEL_TOP := Rect2(150, 2, 980, 88)
## Хөзөр тус бүрийн тайлбар (хөзрийн дэлгэцийн дарааллаар харуулна).
const CARD_TOUR := {
	"falcon": "Шонхор — агаарын анчин. Агаарт байхдаа ч ашиглаж болно: доош шумбаж дайсныг доош нь цохино.\nТайзны гадна байгаа дайсныг доош унагаж дуусгахад хамгийн тохиромжтой. Маш хямд.",
	"fox": "Үнэг — бултах. Дарсны дараа 0.3 секунд дайсан цохивол бултаад ард нь гарч, түүнийг ухаан алдуулна.\nЦаг тааруулж чадвал хамгийн аюултай хөзөр. Буруу мөчид дарвал чи өөрөө нээлттэй үлдэнэ.",
	"turtle": "Яст мэлхий — хясаа. Хясаандаа нуугдаж 0.8 секунд ямар ч цохилт нэвтрэхгүй, цохисон хүн ухарна.\nДайсны хүчтэй цохилт ирэх мөчид нуугд. Хаалт эвдэгч (Бух) ч нэвтэлж чадахгүй. Хямд, тэсвэртэй.",
	"hedgehog": "Зараа — өргөстэй бөмбөлөг. Бөмбөлөг болж урагш өнхөрч дайсныг мөргөнө.\nSigil: чамайг цохисон хүн бүр өргөсөнд хатгуулж 2% авна. Ойрын тулаанд дайсныг шийтгэнэ.",
	"snake": "Могой — хорт хазалт. Хол хүрэх хурдан хазалт, хазуулсан дайсан 3 секундэд хордож 6% нэмж авна.\nХэд хэдэн удаа хазаж хорыг шинэчилж байвал дайсны damage тасралтгүй өснө.",
	"bear": "Баавгай — хүч цуглуулах. Товчоо барьж байгаад тавь: удаан барих тусам хүчтэй (1 секундэд 2 дахин).\nДайсан ухаан алдсан эсвэл буух мөчид бүрэн хүчээр цохиж KO хий.",
	"bull": "Бух — хуягт давхилт. Урагш давхиж байхдаа цохиулсан ч шидэгдэхгүй.\nSigil: хаалтыг эвдэж дайсныг мэдээ алдуулна. Хүчтэй ч үнэтэй (18%).",
	"wolf": "Чоно — үсэрч дайрах. Урагш налуу үсэрч дайсныг газар унагаана, «Хоёр дахин» sigil-ээр хоёр удаа үсэрнэ.\nХол байгаа дайсан руу хурдан ойртож довтлоход тохиромжтой. Тэнцвэртэй, хямд.",
	"rabbit": "Туулай — сэргэлт. Хамгийн өндөр өргөж, агаарын үсрэлтийг дахин сэргээнэ.\nТайзнаас унахаас айдаг бол дээш сувагтаа энийг тавь. Цохилт нь сул.",
	"deer": "Буга — эвэрт шидэлт. Урагш алхаж эвэрээр дайсныг шууд дээш хүчтэй шиднэ.\nДайсны damage өндөр болсон үед дээд хил рүү шидэж KO хийхэд хамгийн сайн.",
}
const ACCENT := Color(1.0, 0.78, 0.35)
## HUD-ийн тодруулах хэсгүүд (дэлгэцийн координат).
const HUD_CARDS := Rect2(34, 76, 180, 68)
const HUD_BALANCE := Rect2(430, 4, 420, 80)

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
	var out: Array = [
		{"title": "Тавтай морил", "enter": _open_grid, "grid": true,
			"text": "…Шинэ тоглогч ирлээ. Энд хөзөр хүчийг чинь тодорхойлно, цус бол үнэ нь.\nТулаан бүр хөзөр сонгохоос эхэлдэг. Эхлээд хөзрүүдтэй танилцъя."},
		{"title": "Хөзөр гэж юу вэ", "grid": true, "enter": _tour_card.bind(""),
			"text": "Хөзөр бүр нэг тусгай нүүдэл ба нэг sigil (нэмэлт чадвар)-тай. Чамд 3 суваг бий: Дунд ({special}), Хажуу ({left}/{right} + {special}), Дээш ({jump} + {special}).\nХөзрийн доорх % нь «цус»: сонгосон 3 хөзрийн нийлбэр = амь бүрийн эхлэх damage. Хүчтэй хөзөр = эмзэг."},
	]
	var order: Array = Cards.CARDS.keys()
	order.sort_custom(func(a, b):
		var ca: Dictionary = Cards.CARDS[a]
		var cb: Dictionary = Cards.CARDS[b]
		return ca["slot"] < cb["slot"] or (ca["slot"] == cb["slot"] and (ca["cost"] < cb["cost"] or (ca["cost"] == cb["cost"] and a < b))))
	for k in order.size():
		var id: String = order[k]
		out.append({"title": "Хөзөр %d / %d: %s" % [k + 1, order.size(), Cards.CARDS[id]["name"]], "grid": true,
			"enter": _tour_card.bind(id), "text": CARD_TOUR.get(id, Cards.MOVES[Cards.CARDS[id]["move"]].get("desc", ""))})
	out.append_array([
		{"title": "Хөзрөө сонго", "grid": true, "enter": _start_draft, "check": _check_draft,
			"text": "Одоо 3 хөзрөө сонго: хөзөр дээр {light}, дараа нь доороос суваг сонгоод ({left}/{right}) дахин {light}.\nЯмар ч хөзрийг ямар ч сувагт тавьж болно. {shield} — буцаах.\nЗөвлөгөө: дээш сувагт өргөдөг хөзөр (Туулай, Чоно) тавивал тайз руу буцахад амар."},
		{"title": "Хөдөлгөөн", "check": _check_move, "progress": func(): return "%d / 2" % sub,
			"text": "{left} / {right} — алхах. Тэмдэг рүү оч."},
		{"title": "Үсрэлт", "check": _check_on_side_platform,
			"text": "{jump} — үсрэх, агаарт дахин {jump}. Баруун дээд тавцан дээр гар."},
		{"title": "Доош буух", "check": _check_on_main,
			"text": "Тавцан дээр {down} — доош буух. Чулуун тайз руу буу."},
		{"title": "Хөнгөн цохилт", "enter": _show_dummy, "check": func(): return hits.get("light", 0) >= 3,
			"progress": func(): return "%d / 3" % hits.get("light", 0),
			"text": "{light} — хөнгөн цохилт. Хүүхэлдэйг 3 удаа цохи."},
		{"title": "Хүнд цохилт", "check": func(): return hits.get("heavy", 0) >= 2,
			"progress": func(): return "%d / 2" % hits.get("heavy", 0),
			"text": "{heavy} — хүнд цохилт: удаан ч хүчтэй. 2 удаа цохи."},
		{"title": "Damage %", "enter": _prepare_ko, "check": func(): return p2_kos >= 1,
			"text": "Цохиулах тусам % өсч, улам хол нисдэг болно.\nХүүхэлдэйг тайзнаас шид."},
		{"title": "Хаалт", "enter": _start_dummy_attack, "check": func(): return fx_counts.get("block", 0) >= 3,
			"progress": func(): return "%d / 3" % fx_counts.get("block", 0),
			"text": "{shield} барих — хаалт. Хүүхэлдэйн 3 цохилтыг хаа."},
		{"title": "Таны хөзөр: Дунд", "enter": _show_dummy, "check": _check_special.bind("special_neutral"), "highlight": HUD_CARDS,
			"text_fn": _special_text.bind(0, "{special}")},
		{"title": "Таны хөзөр: Хажуу", "enter": _show_dummy, "check": _check_special.bind("special_side"), "highlight": HUD_CARDS,
			"text_fn": _special_text.bind(1, "{left}/{right} + {special}")},
		{"title": "Таны хөзөр: Дээш", "enter": _show_dummy, "check": _check_special.bind("special_up"), "highlight": HUD_CARDS,
			"text_fn": _special_text.bind(2, "{jump} + {special}")},
		{"title": "Цусны зардал", "highlight": HUD_CARDS, "text_fn": _blood_text},
		{"title": "Сэргэлт", "enter": _start_recovery, "check": _check_recovery,
			"text": "Чамайг тайзнаас шиднэ. {jump}, {jump}, дараа нь {jump} + {special} — тайз руу буц.\nИрмэгт ойртвол автоматаар барина."},
		{"title": "Золиослол", "enter": _start_sacrifice, "check": _check_sacrifice,
			"progress": func(): return "%d / 2" % sub,
			"text": "{shield} барьж {special}-ийг 1с барь — золиослол: 15% damage, дараагийн цохилт ×1.5.\nЗолиослоод хүүхэлдэйг цохи."},
		{"title": "Хөзрийн үе", "enter": _start_card_phase, "check": _check_card_phase, "grid": true,
			"text": "Амь алдах бүрд бүх хөзрөөс сонгоно: хөзөр дээр {light}, дараа нь суваг ({left}/{right}) ба «Солих» эсвэл «Нэгтгэх» ({jump}/{down}) — {light}.\n«Нэгтгэх» нь хөзрийн sigil-ийг суваг дахь хөзөрт нэмнэ. «Солихгүй» ч болно."},
		{"title": "Жинлүүр", "highlight": HUD_BALANCE, "enter": _start_balance, "check": func(): return rewards >= 1,
			"progress": func(): return "%d / %d" % [int(absf(main.balance)), int(main.BALANCE_LIMIT)],
			"text": "Жинлүүр: илүү цохисон тал %d хүрвэл шагнал авна (damage −%d%%).\nХүүхэлдэйг цохиж шагнал ав." % [int(main.BALANCE_LIMIT), int(main.BALANCE_HEAL)]},
		{"title": "Шалгалт", "enter": _start_final, "fight": true,
			"text": "Сүүлийн шалгалт: жинхэнэ өрсөлдөгч, тус бүр 2 амь. Ялаарай."},
	])
	return out


func _go(i: int) -> void:
	step = i
	reveal = 0.0
	done_timer = -1.0
	note = ""
	sub = 0
	hits = {}
	fx_counts = {}
	p2_kos = 0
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
	var advance: bool = Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("p1_light")
	if finished:
		return
	var s: Dictionary = steps[step]
	if done_timer >= 0.0:
		done_timer -= delta
		if done_timer < 0.0 and step + 1 < steps.size():
			_go(step + 1)
		return
	if s.get("fight", false):
		return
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

func _check_move() -> bool:
	if sub == 0 and p1.global_position.x >= 880.0:
		sub = 1
	return sub == 1 and p1.global_position.x <= 400.0 and _bump(2)


## Ахицыг нэмэгдүүлээд true буцаана (progress дээр 2 / 2 харагдахын тулд).
func _bump(value: int) -> bool:
	sub = value
	return true


func _marker() -> Vector2:
	match steps[step]["title"]:
		"Хөдөлгөөн":
			return Vector2(900, 500) if sub == 0 else Vector2(380, 500)
		"Үсрэлт":
			return Vector2(830, 375)
		"Доош буух":
			return Vector2(640, 500)
	return Vector2.ZERO


func _check_on_side_platform() -> bool:
	return p1.grounded and p1.global_position.y < 450.0 and p1.global_position.x > 730.0 and p1.global_position.x < 930.0


func _check_on_main() -> bool:
	return p1.grounded and p1.global_position.y > 450.0


func _check_special(move: String) -> bool:
	return p1.state == FighterScript.State.ATTACK and p1.attack_name == move


## Тоглогчийн сонгосон хөзрөөр: «{special} — Дунд: Үнэг. Бултах: ...»
func _special_text(slot: int, keys: String) -> String:
	var c: Dictionary = p1.slots[slot]
	var tip := "Хүүхэлдэйн хажууд хий."
	match Cards.MOVES[c["move"]].get("kind", ""):
		"counter":
			tip = "Нүүдлээ хийгээд үз (жинхэнэ тулаанд дайсан цохих мөчид дарна)."
		"charge":
			tip = "Товчоо барьж хүч цуглуулаад тавь."
		"shell":
			tip = "Нүүдлээ хийгээд үз (жинхэнэ тулаанд дайсан цохих мөчид нуугдана)."
	return "%s — %s сувгийн хөзөр: %s.\n%s\n%s" % [keys, Cards.SLOT_NAMES[slot], c["name"], Cards.move_desc(c), tip]


## Хөзрийн дэлгэцийг (зөвхөн харуулах) нээнэ. Тоглоом зогсоно.
func _open_grid() -> void:
	_park_dummy()
	get_tree().paused = true
	grid = CardGrid.new()
	main.card_layer.add_child(grid)
	grid.start(main.fighters, [], main.rng, 1, -1, true)
	grid.locked = true
	grid.show_only = 0


## Тухайн хөзөр дээр курсор (id == "" бол курсоргүй).
func _tour_card(id: String) -> void:
	if grid == null or not is_instance_valid(grid):
		return
	var p: Dictionary = grid.picks[0]
	p["cursor"] = maxi(grid.order.find(id), 0)
	grid._reset_action(p)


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


func _blood_text() -> String:
	var parts: Array = []
	var total := 0
	for c in p1.slots:
		parts.append("%s %d%%" % [c["name"], c["cost"]])
		total += int(c["cost"])
	return "Хөзрийн зардал: %s = %d%%.\nАмь бүр %d%% damage-тай эхэлнэ: хүчтэй хөзөр = эмзэг." % [" + ".join(parts), total, total]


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


func _start_sacrifice() -> void:
	_show_dummy()
	p1.sacrifice_cooldown = 0.0


func _check_sacrifice() -> bool:
	if sub == 0 and fx_counts.get("sacrifice", 0) >= 1:
		sub = 1
		hits = {}
	if sub == 1 and not hits.is_empty():
		sub = 2
	if sub == 1 and not p1.empowered and p1.state != FighterScript.State.ATTACK and hits.is_empty():
		# Хүчирхэгжсэн цохилтоо алдсан: дахин золиосло
		sub = 0
		fx_counts.erase("sacrifice")
		p1.sacrifice_cooldown = 0.0
		note = "Цохилт алдлаа. Дахин золиосолж цохи."
	return sub == 2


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


func _start_balance() -> void:
	_show_dummy()
	main.balance_enabled = true
	main.balance = 0.0
	rewards = 0


func _start_final() -> void:
	main.input_hooks[1] = null
	main.auto_respawn = false
	main.ai = Ai.new("p2_", main.match_seed + 1)
	main.ai.difficulty = FINAL_AI_DIFFICULTY
	main.balance = 0.0
	main.balance_enabled = true
	for f in main.fighters:
		f.stocks = FINAL_STOCKS
		f.empowered = false
		f.respawn(main.SPAWNS[f.player_id - 1])


func on_game_over(winner) -> void:
	finished = true
	Game.set_tutorial_done()
	var won: bool = winner == p1
	steps[step]["title"] = "Сургалт дууслаа"
	steps[step]["text"] = ("Ялалт! " if won else "Ялагдлаа, гэхдээ одоо дүрмийг мэднэ. ") \
		+ "Roguelike эсвэл онлайнаар тоглоорой.\nEnter: цэс."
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
		return FighterScript.BTN_LIGHT | toward
	return 0


func _on_p2_damaged(_victim, attacker, _amount: float) -> void:
	if attacker == p1:
		var name: String = attacker.attack_name
		hits[name] = hits.get(name, 0) + 1


func _on_p1_fx(kind, _pos, _dir, _strength, _color) -> void:
	fx_counts[kind] = fx_counts.get(kind, 0) + 1


# --- Зураг ---

func _draw() -> void:
	if step < 0 or finished or done_timer >= 0.0:
		return
	var m := _marker()
	if m == Vector2.ZERO:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
	draw_circle(m, 18.0 + 6.0 * pulse, Color(ACCENT, 0.18 + 0.15 * pulse))
	draw_arc(m, 22.0 + 6.0 * pulse, 0.0, TAU, 32, Color(ACCENT, 0.8), 3.0)
	draw_line(m + Vector2(0, -60), m + Vector2(0, -34), Color(ACCENT, 0.9), 3.0)
	draw_line(m + Vector2(-8, -44), m + Vector2(0, -34), Color(ACCENT, 0.9), 3.0)
	draw_line(m + Vector2(8, -44), m + Vector2(0, -34), Color(ACCENT, 0.9), 3.0)


func _draw_ui() -> void:
	if step < 0:
		return
	var font := PixelFont.font()
	var s: Dictionary = steps[step]
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
	if s.has("highlight") and not finished:
		ui.draw_rect(s["highlight"], Color(ACCENT, 0.45 + 0.45 * pulse), false, 3.0)
	# Хөзрийн дэлгэцийн үед самбар дээд талд (хөзрүүдийг таглахгүй)
	var panel: Rect2 = PANEL_TOP if s.get("grid", false) else PANEL
	ui.draw_rect(panel, Color(0.05, 0.04, 0.09, 0.95))
	ui.draw_rect(panel, Color(ACCENT, 0.7), false, 2.0)
	var head: String = "Сургалт %d / %d  ·  %s" % [step + 1, steps.size(), s["title"]] if not finished else s["title"]
	ui.draw_string(font, panel.position + Vector2(20, 22), head, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, ACCENT)
	var text := _text().left(int(reveal))
	# Пиксел фонт мөр шилжүүлэх тэмдэгтийг ч зурдаг тул мөр бүрийг тусад нь зурна
	var y := 44.0 if panel == PANEL_TOP else 56.0
	var width := panel.size.x - 40
	for line in text.split("\n"):
		ui.draw_multiline_string(font, panel.position + Vector2(20, y), line, HORIZONTAL_ALIGNMENT_LEFT,
			width, PixelFont.SMALL, -1, Color(1, 1, 1, 0.92))
		y += maxf(font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, PixelFont.SMALL).y, PixelFont.SMALL + 2)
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
