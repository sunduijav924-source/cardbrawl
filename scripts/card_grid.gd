extends Control
## Хөзөр сонгох дэлгэц (AI-тай, 2 тоглогч, онлайн, сургалт):
##   draft — тулааны өмнө дурын 3 хөзрийг дурын сувагт тавина.
##   ko    — амь алдах бүрд нэг хөзрийг сувагт солих эсвэл солихгүй үлдэх.
## Зохиомж (docs/sketches/card_select_layout.webp): зүүнд төрх, голд үнэг, дээр нь хувь, баруунд 3 суваг,
## доор бүх хөзөр, баруун доод буланд «Үргэлжлүүлэх». Хөзөр дээр дарахад дэлгэрэнгүй цонх (pop-up) гарна.
## Оролт:
##   хулгана — хөзрийг суваг руу чирэх; эсвэл хөзөр дээр дарж цонхноос суваг сонгох; дүүрсэн суваг дээр дарвал авна.
##   гар     — чиглэл: хөзөр / «Үргэлжлүүлэх», цохилт: сонгох (цонх нээгдэнэ) → зүүн/баруун суваг → цохилт: тавих,
##             хаалт: буцах (цонх хаах, сүүлийн сонголтоо авах), тусгай: төрх солих.
## Зөвхөн өөрийн дэлгэцийг харуулна: нэг дэлгэцэд 2 хүн тоглож байвал P1 дуусмагц P2-ийн ээлж.
## Сонголт: draft → {"cards": [[id, суваг] × 3], "skin": i}, ko → {"swap": [id, суваг] эсвэл [], "skin": i}.
## 3 хөзрийн нийт хувь = өөрийн эхлэх damage (унах хувь); тулаанд дайсны «Унагах» хэсэгт гарна.
## hand_mode (Roguelike): зөвхөн өөрийн хөзрүүдээс — draft = run-ы 6 хөзрөөс 3-ыг сувагт (үлдсэн нь гарт),
## ko = гарын хөзөр + амь алдсан бол шинэ 1 хөзөр (★ ШИНЭ); солигдсон хөзөр гарт буцна.

signal finished
## Онлайнд: өөрийн сонголтоо батлахад (сүлжээгээр илгээнэ).
signal local_confirmed(choice)

const Cards := preload("res://scripts/cards.gd")
const Controls := preload("res://scripts/controls.gd")
const PixelFont := preload("res://scripts/pixel_font.gd")
const Fighter := preload("res://scripts/fighter.gd")
const Game := preload("res://scripts/game.gd")
const CardEffects := preload("res://scripts/card_effects.gd")

const KO_TIME := 20.0
const DRAFT_TIME := 60.0
const AI_WAIT := 0.6
const ACCENT := Color(1.0, 0.78, 0.35)
const GOOD := Color("8fd694")
const BAD := Color("ff8a6e")
const DIM := Color(1, 1, 1, 0.55)
## Хөзрийн жагсаалт (доор): хамгийн багадаа COLS багана, олон хөзөртэй үед (Бэлтгэл) 2 мөрөнд багтаана.
const COLS := 7
const GRID_ROWS := 2
## Хөзрийн жагсаалтын гол (баруун доод буланд товчнууд байгаа тул тэднээс зүүн талд төвлөрнө).
const GRID_CX := 524.0
const TILE := Vector2(112, 118)
const GAP := 12.0
const GRID_Y := 404.0
const ART := 72.0
## Төрх (зүүн), үнэг (гол), сувгууд (баруун)
const SKIN_POS := Vector2(96, 150)
const SKIN_BOX := Vector2(64, 56)
const SKIN_COLS := 2
const FOX_FEET := Vector2(470, 352)
const FOX_SCALE := 2.0
const SLOT_POS := Vector2(680, 140)
const SLOT_BOX := Vector2(160, 196)
const SLOT_GAP := 14.0
const CONTINUE_RECT := Rect2(1040, 650, 210, 50)
## «★ Санал болгох» (зөвхөн тулааны өмнөх сонголтод): тэнцвэртэй 3 хөзрийг шууд тавина.
const RECOMMEND_RECT := Rect2(1040, 580, 210, 40)
## Санал болгох хөзөр сувгийн дарааллаар: бултах (хамгаалалт), хор (хяналт), тайз руу буцах (хөдөлгөөн).
const RECOMMENDED := ["fox", "snake", "rabbit"]
## «← Цэс» (баруун дээд): үндсэн цэс рүү буцна (мөн Esc, дэлгэрэнгүй цонх хаалттай үед).
const MENU_RECT := Rect2(1110, 18, 150, 36)
## Дэлгэрэнгүй цонх
const POPUP := Rect2(330, 96, 620, 500)
const DRAG_START := 8.0

var draft := false
## Цэс рүү буцахыг хүссэн (main биш үед, жишээ нь тестэд).
var menu_requested := false
var picks: Array = []
var time_left := KO_TIME
## Хугацааны хязгаар зөвхөн онлайнд (хоёр тал бие биенээ хүлээх тул). AI-тай, туршилт, сургалт, Roguelike-д хязгааргүй.
var timed := false
var order: Array = []
var rng: RandomNumberGenerator
## true бол зөвхөн харуулна (оролт, хугацаа, компьютерийн сонголт зогсоно). Сургалт хөзрүүдийг тайлбарлахад.
var locked := false
## Roguelike: тоглогч бүр зөвхөн өөрийн хөзрүүдээс сонгоно (start-аас өмнө тохируулна).
var hand_mode := false
## Хуучин API (сургалт): >= 0 бол тэр тоглогчийн дэлгэцийг харуулна.
var show_only := -1
## Хулгана: дарсан хөзөр, чирж байгаа эсэх, хулганы байрлал.
var press_id := ""
var press_pos := Vector2.ZERO
var dragging := false
var mouse := Vector2.ZERO
## Голын том хөрөг: цонх томсгогдоход (1.5×) nearest шүүлтүүр пикселийг жигд бус давхардуулж нүд
## эвдэрсэн мэт харагддаг тул тусдаа давхаргад гөлгөр (linear) шүүлтүүрээр зурна. Бичиг хурц хэвээр.
var fox_view: Control


## ai_player: компьютерийн тоглогчийн индекс (-1 = байхгүй). net_local: онлайнд өөрийн талын индекс (-1 = онлайн биш).
func start(fighters: Array, losers: Array, rng_: RandomNumberGenerator, ai_player: int = -1, net_local: int = -1,
		is_draft: bool = false) -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	fox_view = Control.new()
	fox_view.size = size
	fox_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fox_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fox_view.draw.connect(_draw_fox_view)
	add_child(fox_view)
	rng = rng_
	draft = is_draft
	time_left = DRAFT_TIME if draft else KO_TIME
	timed = net_local >= 0
	# Энгийн хөзрүүд + Roguelike-д нээсэн онцгой хөзрүүд (төгсгөлд)
	order = Cards.pool()
	order.sort_custom(_by_slot_cost)
	# Бэлтгэлд бүх онцгой хөзөр нээлттэй (Game.RULES)
	order.append_array(Cards.specials().filter(func(id): return Game.rules()["all_specials"] or Game.unlocked_specials().has(id)))
	for f in fighters:
		var p := {"fighter": f, "lost": losers.has(f), "cursor": 0, "done": false, "chosen": [], "pending": [],
			"choice": {}, "stage": "card", "slot": 0, "skin": f.skin,
			"ai": f.player_id - 1 == ai_player, "ai_wait": AI_WAIT,
			"remote": net_local >= 0 and f.player_id - 1 != net_local,
			"prefix": "p1_" if net_local >= 0 else f.prefix}
		if hand_mode:
			_make_pool(p, rng)
		_reset_action(p)
		picks.append(p)


## Хөзрийн дараалал: суваг, дараа нь хувь, дараа нь id.
static func _by_slot_cost(a: String, b: String) -> bool:
	var ca: Dictionary = Cards.CARDS[a]
	var cb: Dictionary = Cards.CARDS[b]
	return ca["slot"] < cb["slot"] or (ca["slot"] == cb["slot"] and (ca["cost"] < cb["cost"] or (ca["cost"] == cb["cost"] and a < b)))


## Roguelike: тоглогчийн өөрийн хөзрүүдийн жагсаалт (сувгийн дараалал, хувиар).
func _make_pool(p: Dictionary, rng_: RandomNumberGenerator) -> void:
	var f = p["fighter"]
	var cards: Array = (f.slots + f.hand) if draft else f.hand.duplicate()
	p["fresh"] = ""
	if not draft and p["lost"]:
		var fresh: Dictionary = Cards.draw_new(f, rng_)
		if not fresh.is_empty():
			cards.append(fresh)
			p["fresh"] = fresh["id"]
	var ids: Array = cards.map(func(c): return c["id"])
	ids.sort_custom(_by_slot_cost)
	p["pool"] = ids


## Тоглогчийн сонгож болох хөзрүүд (Roguelike-д өөрийн хөзрүүд, бусад үед бүх хөзөр).
func _ids(p: Dictionary) -> Array:
	return p.get("pool", order)


## Одоо дэлгэцэнд харагдах (гар, хулганаар удирдах) тоглогч: батлаагүй эхний хүн тоглогч.
func active() -> Dictionary:
	if show_only >= 0 and show_only < picks.size():
		return picks[show_only]
	for p in picks:
		if not p["ai"] and not p["remote"] and not p["done"]:
			return p
	for p in picks:
		if not p["ai"] and not p["remote"]:
			return p
	return picks[0]


func _process(delta: float) -> void:
	queue_redraw()
	if fox_view:
		fox_view.queue_redraw()
	if locked:
		return
	if timed:
		time_left -= delta
	var act := active()
	for p in picks:
		if p["done"] or p["remote"]:
			continue
		if p["ai"]:
			p["ai_wait"] -= delta
			if p["ai_wait"] <= 0.0:
				_finish(p, _ai_choice(p))
			continue
		if p == act:
			_handle_input(p)
		if timed and not p["done"] and time_left <= 0.0:
			_finish(p, _timeout_choice(p))
	if picks.all(func(p): return p["done"]):
		for p in picks:
			apply_choice(p["fighter"], p["choice"], draft)
		_avoid_same_skin()
		set_process(false)
		finished.emit()
		queue_free()


# --- Гар ---

func _handle_input(p: Dictionary) -> void:
	var pre: String = p["prefix"]
	if p["stage"] == "slot":
		_handle_slot_input(p, pre)
		return
	# Курсор: хөзрүүд (0..n-1), «Үргэлжлүүлэх» (n), draft-д «Санал болгох» (n + 1)
	var n := _ids(p).size()
	var stops := n + (2 if draft else 1)
	var c: int = p["cursor"]
	if Input.is_action_just_pressed(pre + "left"):
		c = posmod(c - 1, stops)
	if Input.is_action_just_pressed(pre + "right"):
		c = posmod(c + 1, stops)
	if Input.is_action_just_pressed(pre + "jump"):
		var cols := _cols()
		c = (n - 1 if c >= n else (c - cols if c - cols >= 0 else c))
	if Input.is_action_just_pressed(pre + "down"):
		var cols := _cols()
		c = n if c + cols >= n else c + cols
	if c != p["cursor"]:
		p["cursor"] = c
		_reset_action(p)
	if Input.is_action_just_pressed("ui_cancel"):
		request_menu()
		return
	if Input.is_action_just_pressed(pre + "special"):
		p["skin"] = posmod(p["skin"] + 1, Fighter.SKINS.size())
	if Input.is_action_just_pressed(pre + "shield"):
		_undo(p)
	if Input.is_action_just_pressed(pre + "heavy"):
		if p["cursor"] == n + 1:
			recommend(p)
		elif p["cursor"] >= n:
			_continue(p)
		else:
			open_popup(p, _ids(p)[p["cursor"]])


## Дэлгэрэнгүй цонх: зүүн/баруун = суваг, цохилт = тавих, хаалт / Esc = хаах.
func _handle_slot_input(p: Dictionary, pre: String) -> void:
	if Input.is_action_just_pressed(pre + "left"):
		p["slot"] = posmod(p["slot"] - 1, Cards.Slot.size())
	if Input.is_action_just_pressed(pre + "right"):
		p["slot"] = posmod(p["slot"] + 1, Cards.Slot.size())
	if Input.is_action_just_pressed(pre + "shield") or Input.is_action_just_pressed("ui_cancel"):
		p["stage"] = "card"
		return
	if Input.is_action_just_pressed(pre + "heavy"):
		place(p, _ids(p)[p["cursor"]], p["slot"])


## Хөзрийн дэлгэрэнгүй цонхыг нээнэ (суваг сонгох алхам). Сонгох боломжгүй хөзөр ч дэлгэрэнгүйгээ харуулна.
func open_popup(p: Dictionary, id: String) -> void:
	p["cursor"] = _ids(p).find(id)
	_reset_action(p)
	p["stage"] = "slot"


## Хөзрийг сувагт тавина (draft: тэр сувагт байсныг сольж, ko: хүлээгдэж буй солилт). Амжилттай бол true.
func place(p: Dictionary, id: String, slot: int) -> bool:
	if not _valid(p, id, slot):
		return false
	p["stage"] = "card"
	if draft:
		p["chosen"] = p["chosen"].filter(func(c): return c[1] != slot and c[0] != id)
		p["chosen"].append([id, slot])
		# 3 сонгогдвол курсор «Үргэлжлүүлэх» дээр
		if p["chosen"].size() == Cards.Slot.size():
			p["cursor"] = _ids(p).size()
	else:
		p["pending"] = [id, slot]
		p["cursor"] = _ids(p).size()
	return true


## Хаалт: цонхгүй үед сүүлийн сонголтоо буцаана.
func _undo(p: Dictionary) -> void:
	if draft and not p["chosen"].is_empty():
		p["chosen"].pop_back()
	elif not draft:
		p["pending"] = []


## Сувгийн хөзрийг авна (хулганаар дүүрсэн суваг дээр дарахад).
func _remove_slot(p: Dictionary, slot: int) -> void:
	if draft:
		p["chosen"] = p["chosen"].filter(func(c): return c[1] != slot)
	elif not p["pending"].is_empty() and p["pending"][1] == slot:
		p["pending"] = []


func can_continue(p: Dictionary) -> bool:
	return p["chosen"].size() == Cards.Slot.size() if draft else true


func _continue(p: Dictionary) -> void:
	if can_continue(p):
		_finish(p, _current_choice(p))


## Үндсэн цэс рүү (тоглолт орхино; онлайнд холболтыг хаана, Аялал хадгалагдсан хэвээр).
func request_menu() -> void:
	menu_requested = true
	var scene = get_tree().current_scene
	if scene != null and scene.has_method("_to_menu"):
		get_tree().paused = false
		scene._to_menu()


# --- Хулгана ---

func _gui_input(event: InputEvent) -> void:
	if locked or picks.is_empty():
		return
	var p := active()
	if p["done"] or p["ai"] or p["remote"]:
		return
	if event is InputEventMouseMotion:
		mouse = event.position
		if press_id != "" and not dragging and mouse.distance_to(press_pos) > DRAG_START and p["stage"] == "card":
			dragging = true
		if p["stage"] == "card" and not dragging:
			var hover := _card_at(mouse)
			if hover >= 0:
				p["cursor"] = hover
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		mouse = event.position
		if event.pressed:
			_mouse_down(p, mouse)
		else:
			_mouse_up(p, mouse)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		p["stage"] = "card"
		accept_event()


func _mouse_down(p: Dictionary, pos: Vector2) -> void:
	if p["stage"] == "slot":
		if not POPUP.has_point(pos):
			p["stage"] = "card"
			return
		for s in Cards.Slot.size():
			if _popup_slot_rect(s).has_point(pos):
				place(p, _ids(p)[p["cursor"]], s)
				return
		if _popup_close_rect().has_point(pos):
			p["stage"] = "card"
		return
	if MENU_RECT.has_point(pos):
		request_menu()
		return
	var i := _card_at(pos)
	if i >= 0:
		press_id = _ids(p)[i]
		press_pos = pos
		p["cursor"] = i
		return
	for k in Fighter.SKINS.size():
		if _skin_rect(k).has_point(pos):
			p["skin"] = k
			return
	for s in Cards.Slot.size():
		if _slot_rect(s).has_point(pos):
			_remove_slot(p, s)
			return
	if draft and RECOMMEND_RECT.has_point(pos):
		recommend(p)
		return
	if CONTINUE_RECT.has_point(pos):
		_continue(p)


func _mouse_up(p: Dictionary, pos: Vector2) -> void:
	var id := press_id
	var was_drag := dragging
	press_id = ""
	dragging = false
	if id == "":
		return
	if was_drag:
		for s in Cards.Slot.size():
			if _slot_rect(s).has_point(pos):
				place(p, id, s)
				return
		return
	if _card_at(pos) != _ids(p).find(id):
		return
	# Сувагт тавьсан хөзөр дээр нэг дарахад буцна; бусад үед дэлгэрэнгүй цонх
	var slot := _removable_slot_of(p, id)
	if slot >= 0:
		_remove_slot(p, slot)
	else:
		open_popup(p, id)


## Хөзрийг тавьсан (буцааж болох) суваг: draft-д сонгосон, ko-д хүлээгдэж буй солилт. Үгүй бол -1.
func _removable_slot_of(p: Dictionary, id: String) -> int:
	for s in Cards.Slot.size():
		if _slot_card(p, s) == id and _slot_removable(p, s):
			return s
	return -1


func _slot_removable(p: Dictionary, slot: int) -> bool:
	if draft:
		return p["chosen"].any(func(c): return c[1] == slot)
	return not p["pending"].is_empty() and p["pending"][1] == slot


func _card_at(pos: Vector2) -> int:
	for i in _ids(active()).size():
		if _tile_rect(i).has_point(pos):
			return i
	return -1


# --- Сонголтын логик ---

func _finish(p: Dictionary, choice: Dictionary) -> void:
	if hand_mode:
		choice["from_hand"] = true
	p["choice"] = choice
	p["done"] = true
	p["stage"] = "card"
	if not p["remote"] and picks.any(func(o): return o["remote"]):
		local_confirmed.emit(choice)


## Онлайн: өрсөлдөгчийн сонголт сүлжээгээр ирсэн.
func apply_remote(choice: Dictionary) -> void:
	for p in picks:
		if p["remote"] and not p["done"]:
			p["choice"] = choice
			p["done"] = true


## Өөрийн (компьютер биш, онлайн биш) батлаагүй сонголтыг шууд батална. Тестэд ашиглана.
func confirm_local_now() -> void:
	for p in picks:
		if not p["done"] and not p["remote"] and not p["ai"]:
			_finish(p, _timeout_choice(p))


func _current_choice(p: Dictionary) -> Dictionary:
	if draft:
		return {"cards": p["chosen"].duplicate(true), "skin": p["skin"]}
	return {"swap": p["pending"].duplicate(), "skin": p["skin"]}


## Хугацаа дууссан: ko → хүлээгдэж буй солилт (эсвэл солихгүй), draft → хоосон сувгийг хамгийн хямд хөзрөөр дүүргэнэ.
func _timeout_choice(p: Dictionary) -> Dictionary:
	if not draft:
		return _current_choice(p)
	var chosen: Array = p["chosen"].duplicate(true)
	for s in Cards.Slot.size():
		if chosen.any(func(c): return c[1] == s):
			continue
		var used: Array = chosen.map(func(c): return c[0])
		var home: Array = _ids(p).filter(func(id): return not used.has(id) and Cards.CARDS[id]["slot"] == s)
		var any: Array = _ids(p).filter(func(id): return not used.has(id))
		chosen.append([Cards.cheapest(home if not home.is_empty() else any), s])
	return {"cards": chosen, "skin": p["skin"]}


## Компьютер: draft — үндсэн сувагт санамсаргүй хөзөр, ko — хагас магадлалтай нэг хөзрийг үндсэн сувагт нь солино.
func _ai_choice(p: Dictionary) -> Dictionary:
	if draft:
		var deck: Array = Cards.draw_deck(rng)
		return {"cards": [[deck[0], 0], [deck[1], 1], [deck[2], 2]], "skin": p["skin"]}
	if rng.randf() < 0.5:
		return {"swap": [], "skin": p["skin"]}
	var pool: Array = _ids(p).filter(func(id): return _valid(p, id, Cards.CARDS[id]["slot"]))
	if pool.is_empty():
		return {"swap": [], "skin": p["skin"]}
	var id: String = pool[rng.randi_range(0, pool.size() - 1)]
	return {"swap": [id, Cards.CARDS[id]["slot"]], "skin": p["skin"]}


## Сонголтыг тулаанчид хэрэглэнэ.
static func apply_choice(f, choice: Dictionary, is_draft: bool) -> void:
	if choice.has("skin") and int(choice["skin"]) != f.skin:
		f.set_skin(int(choice["skin"]))
	if is_draft and choice.get("from_hand", false):
		# Roguelike: run-ы хөзрүүдээс (сайжруулалттай нь) 3 нь сувагт, үлдсэн нь гарт
		var owned: Array = f.slots + f.hand
		var chosen_ids: Array = choice.get("cards", []).map(func(c): return c[0])
		for c in choice.get("cards", []):
			f.set_slot(c[1], _owned_card(owned, c[0]))
		f.hand = owned.filter(func(c): return not chosen_ids.has(c["id"]))
		for x in [f] + f.opponents:
			x.damage = x.start_damage
		return
	if is_draft:
		for c in choice.get("cards", []):
			f.set_slot(c[1], Cards.card(c[0]))
		f.hand = []
		# Эхлэх damage нь дайсны хөзрөөс хамаарна: хоёр талыг шинэчилнэ
		for x in [f] + f.opponents:
			x.damage = x.start_damage
		return
	var swap: Array = choice.get("swap", [])
	if swap.is_empty():
		return
	if choice.get("from_hand", false):
		# Roguelike: гарын (эсвэл шинэ) хөзөр сувагт, хуучин нь гарт буцна
		var card := _owned_card(f.hand, swap[0])
		f.hand = f.hand.filter(func(c): return c["id"] != swap[0])
		if not f.slots[swap[1]].is_empty():
			f.hand.append(f.slots[swap[1]])
		f.set_slot(swap[1], card)
		return
	f.set_slot(swap[1], Cards.card(swap[0]))


## Эзэмшсэн хөзрийг (сайжруулалттай нь) id-аар; байхгүй бол шинэ хөзөр.
static func _owned_card(cards: Array, id: String) -> Dictionary:
	for c in cards:
		if c["id"] == id:
			return c
	return Cards.card(id)


## Компьютер хүний сонгосон төрхтэй ижил байвал өөр төрх авна.
func _avoid_same_skin() -> void:
	if picks.size() < 2 or picks[0]["fighter"].skin != picks[1]["fighter"].skin:
		return
	for p in picks:
		if p["ai"]:
			p["fighter"].set_skin(p["fighter"].skin + 1)
			return


## Тоглогчийн одоогийн нийт хувь (= өөрийн эхлэх damage), хүлээгдэж буй солилтыг тооцсон.
func _total(p: Dictionary) -> int:
	if draft:
		var total := 0
		for c in p["chosen"]:
			total += int(Cards.CARDS[c[0]]["cost"])
		return total
	var f = p["fighter"]
	var t := int(f.card_cost)
	if not p["pending"].is_empty():
		t += int(Cards.CARDS[p["pending"][0]]["cost"]) - int(f.slots[p["pending"][1]].get("cost", 0))
	return t


## Тэр сувагт тавьсны дараах нийт хувь.
func _total_after(p: Dictionary, id: String, slot: int) -> int:
	var cost := int(Cards.CARDS[id]["cost"])
	if draft:
		var t := cost
		for c in p["chosen"]:
			if c[1] != slot and c[0] != id:
				t += int(Cards.CARDS[c[0]]["cost"])
		return t
	var f = p["fighter"]
	return int(f.card_cost) - int(f.slots[slot].get("cost", 0)) + cost


## Сувгийн одоогийн хөзөр (draft: сонгосон, ko: хүлээгдэж буй эсвэл тоноглосон). Хоосон бол "".
func _slot_card(p: Dictionary, slot: int) -> String:
	if draft:
		for c in p["chosen"]:
			if c[1] == slot:
				return c[0]
		return ""
	if not p["pending"].is_empty() and p["pending"][1] == slot:
		return p["pending"][0]
	return p["fighter"].slots[slot].get("id", "")


## Хөзөр сонгох боломжгүй шалтгаан ("" = боломжтой): ko-д аль хэдийн тоноглосон.
func _blocked_reason(p: Dictionary, id: String) -> String:
	if not draft and p["fighter"].slots.any(func(c): return c.get("id", "") == id):
		return "Аль хэдийн сувагт байгаа"
	return ""


func _valid(p: Dictionary, id: String, slot: int) -> bool:
	if id == "" or slot < 0 or slot >= Cards.Slot.size():
		return false
	if draft:
		return true
	return not p["fighter"].slots.any(func(c): return c.get("id", "") == id)


## Хуучин API (тест, сургалт): хөзөрт боломжтой [төрөл, суваг]-ууд.
func _actions(p: Dictionary, id: String) -> Array:
	var out: Array = []
	for s in Cards.Slot.size():
		if _valid(p, id, s):
			out.append(["place" if draft else "swap", s])
	return out


## Курсор шилжихэд цонхны сувгийг үндсэн суваг руу (боломжтой бол) тавина.
func _reset_action(p: Dictionary) -> void:
	if p["cursor"] >= _ids(p).size():
		return
	var id: String = _ids(p)[p["cursor"]]
	var home: int = Cards.CARDS[id]["slot"]
	p["slot"] = home
	if not _valid(p, id, home):
		for s in Cards.Slot.size():
			if _valid(p, id, s):
				p["slot"] = s
				break


# --- Зураг ---

func _card_count() -> int:
	return _ids(active()).size() if not picks.is_empty() else order.size()


func _cols() -> int:
	return maxi(COLS, ceili(_card_count() / float(GRID_ROWS)))


func _tile_rect(i: int) -> Rect2:
	var n := _card_count()
	var cols := _cols()
	var row_count := mini(cols, n - (i / cols) * cols)
	var row_w := row_count * TILE.x + (row_count - 1) * GAP
	var x0 := GRID_CX - row_w / 2.0
	return Rect2(Vector2(x0 + (i % cols) * (TILE.x + GAP), GRID_Y + (i / cols) * (TILE.y + GAP)), TILE)


func _skin_rect(k: int) -> Rect2:
	return Rect2(SKIN_POS + Vector2((k % SKIN_COLS) * (SKIN_BOX.x + 8), (k / SKIN_COLS) * (SKIN_BOX.y + 8)), SKIN_BOX)


func _slot_rect(s: int) -> Rect2:
	return Rect2(SLOT_POS + Vector2(s * (SLOT_BOX.x + SLOT_GAP), 0), SLOT_BOX)


func _popup_slot_rect(s: int) -> Rect2:
	var w := 180.0
	return Rect2(Vector2(POPUP.position.x + 24 + s * (w + 12), POPUP.end.y - 92), Vector2(w, 60))


func _popup_close_rect() -> Rect2:
	return Rect2(POPUP.end - Vector2(44, POPUP.size.y - 12), Vector2(32, 32))


func _draw() -> void:
	var font := PixelFont.font()
	draw_rect(Rect2(Vector2(-2000, -2000), size + Vector2(4000, 4000)), Color(0.04, 0.03, 0.08))
	if picks.is_empty():
		return
	var p := active()
	var f = p["fighter"]
	var title := "Хөзрөө сонго" if draft else ("Амь алдлаа — хөзөр солих уу?" if p["lost"] else "Хөзрийн үе — солих уу?")
	var head: String = "%s   %d" % [title, ceili(maxf(time_left, 0.0))] if timed and not locked else title
	draw_string(font, Vector2(0, 44), head, HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.MEDIUM)
	draw_string(font, Vector2(24, 44), "P%d" % f.player_id, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.MEDIUM,
		Fighter.SKINS[p["skin"]]["color"])
	if p["done"]:
		draw_string(font, Vector2(0, 360), "✓ Бэлэн — өрсөлдөгчийг хүлээж байна…", HORIZONTAL_ALIGNMENT_CENTER, size.x,
			PixelFont.MEDIUM, DIM)
		return
	_draw_percent(p, font)
	_draw_skins(p, font)
	_draw_fox_backdrop(p)
	_draw_slots(p, font)
	_draw_cards(p, font)
	_draw_continue(p, font)
	if draft:
		_draw_recommend(p, font)
	_draw_hint(p, font)
	if not locked:
		var hov := MENU_RECT.has_point(mouse)
		draw_rect(MENU_RECT, Color(1, 1, 1, 0.14 if hov else 0.06))
		draw_rect(MENU_RECT, Color(1, 1, 1, 0.5 if hov else 0.25), false, 1.0)
		draw_string(font, MENU_RECT.position + Vector2(0, 24), "← Цэс (Esc)", HORIZONTAL_ALIGNMENT_CENTER, MENU_RECT.size.x,
			PixelFont.SMALL, Color(1, 1, 1, 0.85))
	if p["stage"] == "slot":
		_draw_popup(p, font)
	if dragging and press_id != "":
		var art := Cards.art(Cards.card(press_id))
		if art:
			draw_texture_rect(art, Rect2(mouse - Vector2(ART, ART) / 2.0, Vector2(ART, ART)), false, Color(1, 1, 1, 0.85))


## Үнэгний дээр: өөрийн хөзрийн нийт хувь = таны унах хувь (эхлэх damage), тулаанд дайсны «Унагах»-д гарна.
## Амь алдах үед одоогийн унагах хувийг (дайсны одоогийн damage) мөн харуулна.
func _draw_percent(p: Dictionary, font: Font) -> void:
	var total := _total(p)
	var cx := FOX_FEET.x
	draw_string(font, Vector2(cx - 200, 124), "%d%%" % total, HORIZONTAL_ALIGNMENT_CENTER, 400, PixelFont.LARGE, BAD)
	draw_string(font, Vector2(cx - 200, 148), "дайснаа унагаах хувь", HORIZONTAL_ALIGNMENT_CENTER, 400,
		PixelFont.SMALL, DIM)
	if not draft:
		var foe = p["fighter"].opponents[0] if not p["fighter"].opponents.is_empty() else p["fighter"]
		draw_string(font, Vector2(cx - 200, 382), "Одоогийн унагах хувь: %d%%" % int(round(foe.damage)),
			HORIZONTAL_ALIGNMENT_CENTER, 400, PixelFont.SMALL, GOOD)


func _draw_skins(p: Dictionary, font: Font) -> void:
	for k in Fighter.SKINS.size():
		var r := _skin_rect(k)
		var sk: Dictionary = Fighter.SKINS[k]
		var sel: bool = p["skin"] == k
		draw_rect(r, Color(1, 1, 1, 0.16 if sel else 0.06))
		var tex: Texture2D = _skin_tex(sk)
		if tex:
			var sc := minf((r.size.x - 6) / tex.get_width(), (r.size.y - 6) / tex.get_height())
			var ts := tex.get_size() * sc
			draw_texture_rect(tex, Rect2(r.get_center() - ts / 2.0, ts), false, sk["tint"])
		else:
			draw_rect(r.grow(-10), sk["color"])
		draw_rect(r, ACCENT if sel else Color(sk["color"], 0.6), false, 3.0 if sel else 1.0)
	var hint := Controls.fmt_for(p["prefix"], "{special}: солих")
	draw_string(font, SKIN_POS + Vector2(0, 3 * (SKIN_BOX.y + 8) + 14), hint, HORIZONTAL_ALIGNMENT_LEFT, 150,
		PixelFont.SMALL, DIM)


## Зургийг барьж байхгүй бол _draw дууссаны дараа устаж цагаан болдог тул энд хадгална (Cards.art-тай адил).
static var _tex_cache := {}


func _skin_tex(sk: Dictionary, kind: String = "idle") -> Texture2D:
	var path := "res://assets/fighters/%s_%s.png" % [sk["sprite"], kind]
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


## Үнэгний ард: өнгөт гэрэл ба шал (үндсэн давхаргад).
func _draw_fox_backdrop(p: Dictionary) -> void:
	var sk: Dictionary = Fighter.SKINS[p["skin"]]
	draw_circle(FOX_FEET + Vector2(0, -90), 110.0, Color(sk["color"], 0.07))
	draw_rect(Rect2(FOX_FEET + Vector2(-90, -2), Vector2(180, 6)), Color(1, 1, 1, 0.12))


## Үнэг өөрөө (fox_view давхаргад, linear шүүлтүүр). Дэлгэрэнгүй цонх нээлттэй бол нуугдана.
func _draw_fox_view() -> void:
	if picks.is_empty():
		return
	var p := active()
	if p["done"] or p["stage"] == "slot":
		return
	var sk: Dictionary = Fighter.SKINS[p["skin"]]
	# Том хөрөг байвал түүнийг, үгүй бол тулааны зургийг томсгож
	var tex := _skin_tex(sk, "portrait")
	var scale := 1.0
	if tex == null:
		tex = _skin_tex(sk)
		scale = FOX_SCALE
	if tex == null:
		fox_view.draw_rect(Rect2(FOX_FEET - Vector2(30, 120), Vector2(60, 120)), sk["color"])
		return
	var ts := tex.get_size() * scale
	var bob := sin(Time.get_ticks_msec() / 400.0) * 3.0
	fox_view.draw_texture_rect(tex, Rect2(FOX_FEET - Vector2(ts.x / 2.0, ts.y - bob), ts), false, sk["tint"])


func _draw_slots(p: Dictionary, font: Font) -> void:
	var drop_hover := -1
	if dragging:
		for s in Cards.Slot.size():
			if _slot_rect(s).has_point(mouse):
				drop_hover = s
	for s in Cards.Slot.size():
		var r := _slot_rect(s)
		var id := _slot_card(p, s)
		var pending: bool = not draft and not p["pending"].is_empty() and p["pending"][1] == s
		var ok_drop: bool = drop_hover == s and _valid(p, press_id, s)
		# Хулгана дээр нь байвал нэг дарахад буцна гэдгийг харуулна
		var hover_remove: bool = not dragging and p["stage"] == "card" and r.has_point(mouse) and _slot_removable(p, s)
		draw_rect(r, Color(1, 1, 1, 0.14 if ok_drop else 0.06))
		var border := ACCENT if pending or ok_drop else Color(1, 1, 1, 0.25)
		if drop_hover == s and not ok_drop:
			border = BAD
		draw_rect(r, border, false, 3.0 if pending or drop_hover == s else 1.0)
		# Сувгийг нэрээр биш, ашиглах товчоор нь ялгана
		draw_string(font, r.position + Vector2(0, 32), Controls.fmt_for(p["prefix"], Cards.SLOT_INPUT[s]),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, ACCENT)
		var art_rect := Rect2(r.position + Vector2((r.size.x - 88) / 2.0, 54), Vector2(88, 88))
		if id == "":
			# Хоосон суваг: загалмайтай хайрцаг
			draw_rect(art_rect, Color(1, 1, 1, 0.2), false, 2.0)
			draw_line(art_rect.position, art_rect.end, Color(1, 1, 1, 0.2), 2.0)
			draw_line(Vector2(art_rect.end.x, art_rect.position.y), Vector2(art_rect.position.x, art_rect.end.y), Color(1, 1, 1, 0.2), 2.0)
			draw_string(font, r.position + Vector2(0, 170), "хоосон", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, DIM)
			continue
		var card := Cards.card(id)
		if not draft and not pending:
			card = p["fighter"].slots[s]
		var art := Cards.art(card)
		if art:
			draw_texture_rect(art, art_rect, false)
		draw_string(font, r.position + Vector2(0, 166), Cards.display_name(card), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL)
		draw_string(font, r.position + Vector2(0, 186), ("↺ солино  " if pending else "") + "%d%%" % card["cost"],
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, ACCENT if pending else DIM)
		if hover_remove:
			draw_rect(art_rect, Color(0, 0, 0, 0.6))
			draw_string(font, art_rect.position + Vector2(0, art_rect.size.y / 2.0 + 6), "✕ буцаах", HORIZONTAL_ALIGNMENT_CENTER,
				art_rect.size.x, PixelFont.SMALL, BAD)


func _draw_cards(p: Dictionary, font: Font) -> void:
	var cur: int = p["cursor"]
	var ids := _ids(p)
	for i in ids.size():
		var r := _tile_rect(i)
		var id: String = ids[i]
		var c: Dictionary = Cards.CARDS[id]
		var usable := _blocked_reason(p, id) == ""
		var in_slot := false
		for s in Cards.Slot.size():
			if _slot_card(p, s) == id:
				in_slot = true
		var selected: bool = i == cur
		draw_rect(r, Color(1, 1, 1, 0.16 if selected else 0.06))
		if selected:
			draw_rect(r, ACCENT, false, 3.0)
		elif in_slot:
			draw_rect(r, Color(ACCENT, 0.5), false, 2.0)
		var tint := Color.WHITE if usable else Color(1, 1, 1, 0.3)
		var art := Cards.art(Cards.card(id))
		if art:
			draw_texture_rect(art, Rect2(r.position + Vector2((TILE.x - ART) / 2.0, 6), Vector2(ART, ART)), false, tint)
		# Үүргийн өнгө: хөзрийн доод ирмэгийн зураас
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - 3), Vector2(r.size.x, 3)), Color(Cards.role_color(c), 0.9 if usable else 0.3))
		draw_string(font, r.position + Vector2(0, 96), c["name"], HORIZONTAL_ALIGNMENT_CENTER, TILE.x, PixelFont.SMALL, tint)
		draw_string(font, r.position + Vector2(0, 114), "%d%%" % c["cost"], HORIZONTAL_ALIGNMENT_CENTER, TILE.x, PixelFont.SMALL,
			DIM if usable else Color(1, 1, 1, 0.25))
		if in_slot:
			draw_string(font, r.position + Vector2(6, 18), "●", HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, ACCENT)
		if Cards.is_special(c):
			draw_rect(r.grow(-1), Color(ACCENT, 0.8 if usable else 0.3), false, 1.0)
		if id == p.get("fresh", ""):
			draw_string(font, r.position + Vector2(0, -6), "★ ШИНЭ", HORIZONTAL_ALIGNMENT_CENTER, TILE.x, PixelFont.SMALL, GOOD)


func _draw_recommend(p: Dictionary, font: Font) -> void:
	var r := RECOMMEND_RECT
	var focus: bool = p["cursor"] == _ids(p).size() + 1
	draw_rect(r, Color(1, 1, 1, 0.12 if focus else 0.06))
	draw_rect(r, ACCENT if focus else Color(ACCENT, 0.6), false, 2.0)
	draw_string(font, r.position + Vector2(0, 26), "★ Санал болгох", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, ACCENT)


## Санал болгох 3 хөзрийг сувагт тавина (байхгүй бол тухайн сувгийн хамгийн хямд хөзөр). Курсор «Үргэлжлүүлэх» дээр.
func recommend(p: Dictionary) -> void:
	p["chosen"] = []
	var ids := _ids(p)
	for slot in Cards.Slot.size():
		var used: Array = p["chosen"].map(func(c): return c[0])
		var id: String = RECOMMENDED[slot]
		if not ids.has(id) or used.has(id):
			var home: Array = ids.filter(func(x): return not used.has(x) and Cards.CARDS[x]["slot"] == slot)
			var rest: Array = ids.filter(func(x): return not used.has(x))
			id = Cards.cheapest(home if not home.is_empty() else rest)
		p["chosen"].append([id, slot])
	p["stage"] = "card"
	p["cursor"] = ids.size()


func _draw_continue(p: Dictionary, font: Font) -> void:
	var ok := can_continue(p)
	var focus: bool = p["cursor"] == _ids(p).size()
	var r := CONTINUE_RECT
	draw_rect(r, Color(ACCENT, 0.9) if ok else Color(1, 1, 1, 0.08))
	if focus:
		draw_rect(r.grow(3), Color.WHITE if ok else DIM, false, 2.0)
	draw_string(font, r.position + Vector2(0, 32), "Үргэлжлүүлэх ▶", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL,
		Color(0.1, 0.08, 0.15) if ok else Color(1, 1, 1, 0.35))
	var sub := ""
	if draft and not ok:
		sub = "%d / 3 хөзөр" % p["chosen"].size()
	elif not draft and p["pending"].is_empty():
		sub = "(солихгүй)"
	if sub != "":
		draw_string(font, Vector2(r.position.x, r.position.y - 8), sub, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, DIM)


func _draw_hint(p: Dictionary, font: Font) -> void:
	var hint := "Хулгана: чирж тавь, дарж дэлгэрэнгүй; тавьсан хөзөр дээр дарвал буцна   ·   {heavy}: нээх   {shield}: буцаах"
	draw_string(font, Vector2(24, 700), Controls.fmt_for(p["prefix"], hint), HORIZONTAL_ALIGNMENT_LEFT, 1000, PixelFont.SMALL,
		Color(1, 1, 1, 0.5))


## Дэлгэрэнгүй цонх (docs/sketches/card_detail_popup.webp): дээр том зураг, баруун талд хувь,
## доор ▶ тэмдэгтэй 3 мөр, хамгийн доор аль сувагт тавих товчнууд.
func _draw_popup(p: Dictionary, font: Font) -> void:
	var id: String = _ids(p)[p["cursor"]]
	var card := Cards.card(id)
	var c: Dictionary = Cards.CARDS[id]
	draw_rect(Rect2(Vector2(-2000, -2000), size + Vector2(4000, 4000)), Color(0, 0, 0, 0.55))
	draw_rect(POPUP, Color(0.09, 0.07, 0.14))
	draw_rect(POPUP, ACCENT, false, 2.0)
	var close := _popup_close_rect()
	draw_string(font, close.position + Vector2(0, 24), "✕", HORIZONTAL_ALIGNMENT_CENTER, close.size.x, PixelFont.MEDIUM, DIM)
	var art := Cards.art(card)
	var art_rect := Rect2(Vector2(POPUP.get_center().x - 80, POPUP.position.y + 20), Vector2(160, 160))
	if art:
		draw_texture_rect(art, art_rect, false)
	# Баруун талд хувь (зураг дээрх «48»)
	var badge := Rect2(Vector2(POPUP.end.x - 150, POPUP.position.y + 70), Vector2(120, 64))
	draw_rect(badge, Color(1, 1, 1, 0.06))
	draw_rect(badge, GOOD, false, 2.0)
	draw_string(font, badge.position + Vector2(0, 44), "%d%%" % c["cost"], HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, PixelFont.MEDIUM, GOOD)
	draw_string(font, badge.position + Vector2(0, 84), "хувь", HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, PixelFont.SMALL, DIM)
	var name: String = ("★ Онцгой: " if Cards.is_special(c) else "") + c["name"]
	draw_string(font, Vector2(POPUP.position.x, POPUP.position.y + 218), name, HORIZONTAL_ALIGNMENT_CENTER, POPUP.size.x,
		PixelFont.MEDIUM, ACCENT if Cards.is_special(c) else Color.WHITE)
	var sigil: Dictionary = Cards.SIGILS[c["sigil"]]
	var before := _total(p)
	var after := _total_after(p, id, p["slot"])
	var effect: Array = Cards.pressure_text(before, after)
	var lines: Array = [
		["%s · cooldown %.1fс — %s" % [Cards.role_name(card), CardEffects.cooldown(card), Cards.move_desc(card)], Cards.role_color(card).lightened(0.3)],
		["Sigil: %s — %s" % [sigil["name"], sigil["desc"]], Color(1, 1, 1, 0.8)],
		["Таны унах хувь: %d%% → %d%%  %s" % [before, after, effect[0]], effect[1]],
	]
	var y := POPUP.position.y + 256
	var w := POPUP.size.x - 72
	for l in lines:
		draw_string(font, Vector2(POPUP.position.x + 24, y), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, ACCENT)
		draw_multiline_string(font, Vector2(POPUP.position.x + 48, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, w, PixelFont.SMALL, 2, l[1])
		y += maxf(font.get_multiline_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, w, PixelFont.SMALL, 2).y, 20.0) + 8
	var reason := _blocked_reason(p, id)
	if reason != "":
		draw_string(font, Vector2(POPUP.position.x, POPUP.end.y - 110), reason, HORIZONTAL_ALIGNMENT_CENTER, POPUP.size.x,
			PixelFont.SMALL, BAD)
	for s in Cards.Slot.size():
		var r := _popup_slot_rect(s)
		var ok := _valid(p, id, s)
		var sel: bool = p["slot"] == s
		draw_rect(r, Color(ACCENT, 0.85) if sel and ok else Color(1, 1, 1, 0.12 if ok else 0.04))
		if sel:
			draw_rect(r, ACCENT if ok else BAD, false, 2.0)
		var occupant := _slot_card(p, s)
		var text_col := Color(0.1, 0.08, 0.15) if sel and ok else Color(1, 1, 1, 0.9 if ok else 0.3)
		draw_string(font, r.position + Vector2(0, 24), "Тавих: %s" % Controls.fmt_for(p["prefix"], Cards.SLOT_INPUT[s]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x,
			PixelFont.SMALL, text_col)
		var sub := "хоосон" if occupant == "" else "солих: %s" % Cards.CARDS[occupant]["name"]
		draw_string(font, r.position + Vector2(0, 46), sub, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL,
			Color(text_col, 0.7))
	draw_string(font, Vector2(POPUP.position.x, POPUP.end.y - 10),
		Controls.fmt_for(p["prefix"], "{left}/{right}: суваг   {heavy}: тавих   {shield} / Esc / гадна дарах: хаах"),
		HORIZONTAL_ALIGNMENT_CENTER, POPUP.size.x, PixelFont.SMALL, DIM)
