extends Control
## Бүх хөзрөөс сонгох дэлгэц (AI-тай, 2 тоглогч, онлайн):
##   draft — тулааны өмнө дурын 3 хөзрийг дурын сувагт тавина.
##   ko    — амь алдах бүрд хоёр тал бүх хөзрөөс нэгийг сонгож солих / нэгтгэх, эсвэл «Солихгүй».
## Хоёр алхам (тоглогч бүр өөрийн товчоор):
##   1. хөзөр: чиглэлээр хөзөр сонгоод хөнгөн цохилт.
##   2. суваг: зүүн/баруун = суваг, дээш/доош = «Солих» / «Нэгтгэх» (draft-д «Тавих»), хөнгөн цохилт = батлах,
##      хаалт = буцах. draft-ийн 1-р алхамд хаалт = сүүлийн сонголтоо буцаах.
## Онлайнд өөрийн талыг P1-ийн товчоор удирдана.
## Сонголт: ko → [id, "swap"/"merge"/"keep", суваг], draft → [[id, суваг] × 3].

signal finished
## Онлайнд: өөрийн сонголтоо батлахад (сүлжээгээр илгээнэ).
signal local_confirmed(choice)

const Cards := preload("res://scripts/cards.gd")
const Controls := preload("res://scripts/controls.gd")
const PixelFont := preload("res://scripts/pixel_font.gd")

const KO_TIME := 15.0
const DRAFT_TIME := 45.0
const COLS := 5
const TILE := Vector2(100, 118)
const GAP := 10.0
const COLUMN_X := [40.0, 680.0]
const GRID_Y := 124.0
const ART := 64.0
const AI_WAIT := 0.6
const ACCENT := Color(1.0, 0.78, 0.35)
const SLOT_Y := 588.0
const SLOT_BOX := Vector2(176, 62)

var draft := false
var picks: Array = []
var time_left := KO_TIME
var order: Array = []
var rng: RandomNumberGenerator
## true бол зөвхөн харуулна (оролт, хугацаа, компьютерийн сонголт зогсоно). Сургалт хөзрүүдийг тайлбарлахад.
var locked := false
## >= 0 бол зөвхөн тэр тоглогчийн баганыг голд нь харуулна (сургалтын хүүхэлдэйг нуух).
var show_only := -1


## ai_player: компьютерийн тоглогчийн индекс (-1 = байхгүй). net_local: онлайнд өөрийн талын индекс (-1 = онлайн биш).
func start(fighters: Array, losers: Array, rng_: RandomNumberGenerator, ai_player: int = -1, net_local: int = -1,
		is_draft: bool = false) -> void:
	size = Vector2(1280, 720)
	rng = rng_
	draft = is_draft
	time_left = DRAFT_TIME if draft else KO_TIME
	order = Cards.CARDS.keys()
	order.sort_custom(func(a, b):
		var ca: Dictionary = Cards.CARDS[a]
		var cb: Dictionary = Cards.CARDS[b]
		return ca["slot"] < cb["slot"] or (ca["slot"] == cb["slot"] and (ca["cost"] < cb["cost"] or (ca["cost"] == cb["cost"] and a < b))))
	if not draft:
		order.append("")
	for f in fighters:
		var p := {"fighter": f, "lost": losers.has(f), "cursor": 0, "action": 0, "done": false, "chosen": [], "choice": [],
			"stage": "card", "slot": 0, "row": 0,
			"ai": f.player_id - 1 == ai_player, "ai_wait": AI_WAIT,
			"remote": net_local >= 0 and f.player_id - 1 != net_local,
			"prefix": "p1_" if net_local >= 0 else f.prefix}
		_reset_action(p)
		picks.append(p)


func _process(delta: float) -> void:
	if locked:
		queue_redraw()
		return
	time_left -= delta
	for p in picks:
		if p["done"] or p["remote"]:
			continue
		if p["ai"]:
			p["ai_wait"] -= delta
			if p["ai_wait"] <= 0.0:
				_finish(p, _ai_choice(p))
			continue
		_handle_input(p)
		if not p["done"] and time_left <= 0.0:
			_finish(p, _timeout_choice(p))
	queue_redraw()
	if picks.all(func(p): return p["done"]):
		for p in picks:
			apply_choice(p["fighter"], p["choice"], draft)
		set_process(false)
		finished.emit()
		queue_free()


func _handle_input(p: Dictionary) -> void:
	var pre: String = p["prefix"]
	if p["stage"] == "slot":
		_handle_slot_input(p, pre)
		return
	var n := order.size()
	var c: int = p["cursor"]
	if Input.is_action_just_pressed(pre + "left"):
		c = posmod(c - 1, n)
	if Input.is_action_just_pressed(pre + "right"):
		c = posmod(c + 1, n)
	if Input.is_action_just_pressed(pre + "jump"):
		c = c - COLS if c - COLS >= 0 else c
	if Input.is_action_just_pressed(pre + "down"):
		c = mini(c + COLS, n - 1)
	if c != p["cursor"]:
		p["cursor"] = c
		_reset_action(p)
	if draft and Input.is_action_just_pressed(pre + "shield") and not p["chosen"].is_empty():
		p["chosen"].pop_back()
		_reset_action(p)
	if Input.is_action_just_pressed(pre + "light"):
		var id: String = order[p["cursor"]]
		if id == "":
			_finish(p, ["", "keep", -1])
		elif not _actions(p, id).is_empty():
			_reset_action(p)
			p["stage"] = "slot"


## 2-р алхам: суваг ба «Солих» / «Нэгтгэх».
func _handle_slot_input(p: Dictionary, pre: String) -> void:
	if Input.is_action_just_pressed(pre + "left"):
		p["slot"] = posmod(p["slot"] - 1, Cards.Slot.size())
	if Input.is_action_just_pressed(pre + "right"):
		p["slot"] = posmod(p["slot"] + 1, Cards.Slot.size())
	if not draft and (Input.is_action_just_pressed(pre + "jump") or Input.is_action_just_pressed(pre + "down")):
		p["row"] = 1 - p["row"]
	if Input.is_action_just_pressed(pre + "shield"):
		p["stage"] = "card"
		return
	if Input.is_action_just_pressed(pre + "light"):
		var act := _selected(p)
		if not _valid(p, act):
			return
		var id: String = order[p["cursor"]]
		p["stage"] = "card"
		if draft:
			p["chosen"].append([id, act[1]])
			_reset_action(p)
			if p["chosen"].size() == 3:
				_finish(p, p["chosen"].duplicate(true))
		else:
			_finish(p, [id, act[0], act[1]])


## 2-р алхмын одоогийн сонголт [төрөл, суваг].
func _selected(p: Dictionary) -> Array:
	var kind := "place" if draft else ("swap" if p["row"] == 0 else "merge")
	return [kind, p["slot"]]


func _valid(p: Dictionary, act: Array) -> bool:
	return _actions(p, order[p["cursor"]]).has(act)


func _finish(p: Dictionary, choice: Array) -> void:
	p["choice"] = choice
	p["done"] = true
	if not p["remote"] and picks.any(func(o): return o["remote"]):
		local_confirmed.emit(choice)


## Онлайн: өрсөлдөгчийн сонголт сүлжээгээр ирсэн.
func apply_remote(choice: Array) -> void:
	for p in picks:
		if p["remote"] and not p["done"]:
			p["choice"] = choice
			p["done"] = true


## Өөрийн (компьютер биш, онлайн биш) батлаагүй сонголтыг одоогийн курсороор шууд батална. Тестэд ашиглана.
func confirm_local_now() -> void:
	for p in picks:
		if not p["done"] and not p["remote"] and not p["ai"]:
			_finish(p, _timeout_choice(p) if draft else _current_choice(p))


func _current_choice(p: Dictionary) -> Array:
	var acts := _actions(p, order[p["cursor"]])
	if acts.is_empty():
		return ["", "keep", -1]
	var act: Array = acts[mini(p["action"], acts.size() - 1)]
	return [order[p["cursor"]], act[0], act[1]]


## Хугацаа дууссан: ko → «Солихгүй», draft → хоосон сувгийг үндсэн сувгийн эхний хөзрөөр дүүргэнэ.
func _timeout_choice(p: Dictionary) -> Array:
	if not draft:
		return ["", "keep", -1]
	var chosen: Array = p["chosen"].duplicate(true)
	for s in Cards.Slot.size():
		if chosen.any(func(c): return c[1] == s):
			continue
		var used: Array = chosen.map(func(c): return c[0])
		var home: Array = order.filter(func(id): return not used.has(id) and Cards.CARDS[id]["slot"] == s)
		var any: Array = order.filter(func(id): return not used.has(id))
		chosen.append([home[0] if not home.is_empty() else any[0], s])
	return chosen


## Компьютер: draft — үндсэн сувагт санамсаргүй хөзөр, ko — хагас магадлалтай нэг хөзрийг үндсэн сувагт нь солино.
func _ai_choice(p: Dictionary) -> Array:
	var f = p["fighter"]
	if draft:
		var deck: Array = Cards.draw_deck(rng)
		return [[deck[0], 0], [deck[1], 1], [deck[2], 2]]
	if rng.randf() < 0.5:
		return ["", "keep", -1]
	var equipped: Array = f.slots.map(func(c): return c.get("id", ""))
	var pool: Array = order.filter(func(id): return id != "" and not equipped.has(id))
	var id: String = pool[rng.randi_range(0, pool.size() - 1)]
	return [id, "swap", Cards.CARDS[id]["slot"]]


## Сонголтыг тулаанчид хэрэглэнэ.
static func apply_choice(f, choice: Array, is_draft: bool) -> void:
	if is_draft:
		for c in choice:
			f.set_slot(c[1], Cards.card(c[0]))
		f.hand = []
		f.damage = f.start_damage
		return
	match choice[1]:
		"swap":
			f.set_slot(choice[2], Cards.card(choice[0]))
		"merge":
			f.merge(Cards.card(choice[0]), choice[2])


## Хөзөрт боломжтой үйлдлүүд [төрөл, суваг]. Хоосон бол сонгох боломжгүй.
func _actions(p: Dictionary, id: String) -> Array:
	var f = p["fighter"]
	if id == "":
		return [["keep", -1]]
	if draft:
		var used: Array = p["chosen"].map(func(c): return c[0])
		if used.has(id):
			return []
		var taken: Array = p["chosen"].map(func(c): return c[1])
		var out: Array = []
		for s in Cards.Slot.size():
			if not taken.has(s):
				out.append(["place", s])
		return out
	var equipped: Array = f.slots.map(func(c): return c.get("id", ""))
	var out: Array = []
	if not equipped.has(id):
		for s in Cards.Slot.size():
			out.append(["swap", s])
	var sigil: String = Cards.CARDS[id]["sigil"]
	for s in Cards.Slot.size():
		var t: Dictionary = f.slots[s]
		if not t.is_empty() and t["id"] != id and not Cards.has_sigil(t, sigil):
			out.append(["merge", s])
	return out


## Курсор шилжихэд үйлдлийг үндсэн суваг руу (боломжтой бол) тавина. 2-р алхмын суваг, мөрийг ч тааруулна.
func _reset_action(p: Dictionary) -> void:
	p["action"] = 0
	var id: String = order[p["cursor"]] if not order.is_empty() else ""
	if id == "":
		return
	var acts := _actions(p, id)
	for i in acts.size():
		if acts[i][0] != "merge" and acts[i][1] == Cards.CARDS[id]["slot"]:
			p["action"] = i
			break
	if not acts.is_empty():
		var act: Array = acts[p["action"]]
		p["slot"] = act[1]
		p["row"] = 1 if act[0] == "merge" else 0


# --- Зураг ---

func _draw() -> void:
	var font := PixelFont.font()
	draw_rect(Rect2(Vector2(-2000, -2000), size + Vector2(4000, 4000)), Color(0.04, 0.03, 0.08, 0.97))
	var title := "Хөзрөө сонго" if draft else "Хөзрийн үе"
	var head: String = title if locked else "%s   %d" % [title, ceili(maxf(time_left, 0.0))]
	draw_string(font, Vector2(0, 56), head, HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.MEDIUM)
	if show_only >= 0:
		_draw_pick(picks[show_only], (size.x - 560.0) / 2.0, font)
		return
	for i in picks.size():
		_draw_pick(picks[i], COLUMN_X[i], font)


func _draw_pick(p: Dictionary, x: float, font: Font) -> void:
	var f = p["fighter"]
	var head := "P%d   " % f.player_id
	if draft:
		head += "хөзөр %d / 3" % p["chosen"].size()
	else:
		head += "амь алдсан" if p["lost"] else "хөзөр солих уу?"
	if p["done"]:
		head += "   ✓ Бэлэн"
	elif p["remote"]:
		head += "   …хүлээж байна"
	draw_string(font, Vector2(x, 104), head, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, f.body_color.lightened(0.2))
	var hide: bool = p["remote"] and not p["done"]
	for i in order.size():
		var r := _tile_rect(i, x)
		var id: String = order[i]
		var selected: bool = i == p["cursor"] and not p["done"] and not hide
		var picked: bool = selected and p["stage"] == "slot"
		var usable := not _actions(p, id).is_empty()
		draw_rect(r, Color(1, 1, 1, 0.16 if selected else 0.06))
		if selected:
			draw_rect(r, ACCENT if picked else f.body_color, false, 4.0 if picked else 3.0)
		if id == "":
			draw_string(font, r.position + Vector2(0, 26), "Солихгүй", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL)
			continue
		var c: Dictionary = Cards.CARDS[id]
		var tint := Color.WHITE if usable else Color(1, 1, 1, 0.3)
		var art := Cards.art(Cards.card(id))
		if art:
			draw_texture_rect(art, Rect2(r.position + Vector2((TILE.x - ART) / 2.0, 6), Vector2(ART, ART)), false, tint)
		draw_string(font, r.position + Vector2(0, 90), c["name"], HORIZONTAL_ALIGNMENT_CENTER, TILE.x, PixelFont.SMALL, tint)
		draw_string(font, r.position + Vector2(0, 110), "%d%%" % c["cost"], HORIZONTAL_ALIGNMENT_CENTER, TILE.x, PixelFont.SMALL,
			Color(1, 1, 1, 0.6) if usable else Color(1, 1, 1, 0.25))
		if f.slots.any(func(s): return s.get("id", "") == id) and not draft:
			draw_string(font, r.position + Vector2(6, 18), "●", HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL, ACCENT)
	if not hide:
		_draw_detail(p, x, font)
	_draw_slots(p, x, font)
	var hint := "{left}/{right}/{jump}/{down}: хөзөр   {light}: сонгох" + ("   {shield}: буцаах" if draft else "")
	if p["stage"] == "slot":
		hint = "{left}/{right}: суваг   " + ("" if draft else "{jump}/{down}: солих ↔ нэгтгэх   ") + "{light}: батлах   {shield}: буцах"
	draw_string(font, Vector2(x, 708), Controls.fmt_for(p["prefix"], hint), HORIZONTAL_ALIGNMENT_LEFT, 600, PixelFont.SMALL,
		Color(1, 1, 1, 0.55))


func _tile_rect(i: int, x: float) -> Rect2:
	if order[i] == "":
		return Rect2(Vector2(x, GRID_Y + 2 * (TILE.y + 8)), Vector2(2 * TILE.x + GAP, 40))
	return Rect2(Vector2(x + (i % COLS) * (TILE.x + GAP), GRID_Y + (i / COLS) * (TILE.y + 8)), TILE)


func _start_damage(p: Dictionary) -> int:
	if draft:
		var total := 0
		for c in p["chosen"]:
			total += int(Cards.CARDS[c[0]]["cost"])
		return total
	return int(p["fighter"].start_damage)


func _draw_detail(p: Dictionary, x: float, font: Font) -> void:
	var y := GRID_Y + 2 * (TILE.y + 8) + 64
	var id: String = order[p["cursor"]]
	var grey := Color(1, 1, 1, 0.78)
	var lines: Array = []
	var before := _start_damage(p)
	if id == "":
		lines = [["Солихгүй: одоогийн хөзрүүдээ үлдээнэ", Color.WHITE], ["Эхлэх damage %d%% хэвээр" % before, grey]]
	else:
		var c: Dictionary = Cards.CARDS[id]
		var sigil: Dictionary = Cards.SIGILS[c["sigil"]]
		lines.append(["%s   ·   %d%%   ·   үндсэн суваг: %s" % [c["name"], c["cost"], Cards.SLOT_NAMES[c["slot"]]], Color.WHITE])
		lines.append([Cards.MOVES[c["move"]].get("desc", ""), grey])
		lines.append(["Sigil: %s — %s" % [sigil["name"], sigil["desc"]], grey])
		var acts := _actions(p, id)
		if acts.is_empty():
			lines.append(["Аль хэдийн сонгосон", Color(1, 1, 1, 0.5)])
		elif p["stage"] == "card":
			lines.append([Controls.fmt_for(p["prefix"], "{light}: энэ хөзрийг сонгоод доор суваг сонгоно"), ACCENT])
		else:
			var act := _selected(p)
			var slot_text := "%s (%s)" % [Cards.SLOT_NAMES[act[1]], Controls.fmt_for(p["prefix"], Cards.SLOT_INPUT[act[1]])]
			var after := before
			var text := ""
			var cur: Dictionary = p["fighter"].slots[act[1]] if not draft else {}
			match act[0]:
				"place":
					text = "Тавих → %s" % slot_text
					after = before + int(c["cost"])
				"swap":
					text = "Солих: %s → %s  (%s)" % [cur.get("name", "—"), c["name"], slot_text]
					after = before - int(cur.get("cost", 0)) + int(c["cost"])
				"merge":
					text = "Нэгтгэх: %s-д «%s» sigil нэмнэ (%s хэвээр)" % [Cards.display_name(cur), sigil["name"], cur.get("name", "")]
					after = before + ceili(float(c["cost"]) / 2.0)
			if not _valid(p, act):
				lines.append([text + "  — боломжгүй", Color(1, 1, 1, 0.4)])
			else:
				lines.append([text, ACCENT])
				var risk: Array = Cards.risk_text(before, after)
				lines.append(["Эхлэх %d%% → %d%% %s" % [before, after, risk[0]], risk[1]])
	for l in lines.size():
		draw_string(font, Vector2(x, y + l * 20), lines[l][0], HORIZONTAL_ALIGNMENT_LEFT, 600, PixelFont.SMALL, lines[l][1])


## Доод мөрөнд 3 суваг (draft-д сонгосон, ko-д одоогийн хөзрүүд). 2-р алхамд сонгосон суваг тодорч,
## доор нь «Солих» / «Нэгтгэх» (draft-д «Тавих») товч гарна.
func _draw_slots(p: Dictionary, x: float, font: Font) -> void:
	var stage_slot: bool = p["stage"] == "slot" and not p["done"]
	for s in Cards.Slot.size():
		var r := Rect2(Vector2(x + s * 186, SLOT_Y), SLOT_BOX)
		var focus: bool = stage_slot and p["slot"] == s
		draw_rect(r, Color(1, 1, 1, 0.14 if focus else 0.05))
		draw_rect(r, ACCENT if focus else Color(1, 1, 1, 0.15), false, 3.0 if focus else 1.0)
		var id := ""
		if draft:
			for c in p["chosen"]:
				if c[1] == s:
					id = c[0]
		else:
			id = p["fighter"].slots[s].get("id", "")
		draw_string(font, r.position + Vector2(8, 18), Cards.SLOT_NAMES[s], HORIZONTAL_ALIGNMENT_LEFT, 170, PixelFont.SMALL, Color(1, 1, 1, 0.55))
		if id != "" and not (p["remote"] and not p["done"]):
			var art := Cards.art(Cards.card(id))
			if art:
				draw_texture_rect(art, Rect2(r.position + Vector2(8, 22), Vector2(36, 36)), false)
			draw_string(font, r.position + Vector2(52, 46), Cards.CARDS[id]["name"], HORIZONTAL_ALIGNMENT_LEFT, 120, PixelFont.SMALL)
		if not stage_slot:
			continue
		var rows: Array = [["place", "Тавих"]] if draft else [["swap", "Солих"], ["merge", "Нэгтгэх"]]
		var bw: float = SLOT_BOX.x / rows.size() - 4.0
		for k in rows.size():
			var b := Rect2(Vector2(r.position.x + k * (bw + 4.0), r.end.y + 4), Vector2(bw, 24))
			var ok := _valid(p, [rows[k][0], s])
			var sel: bool = focus and (draft or p["row"] == k)
			draw_rect(b, Color(ACCENT, 0.85) if sel and ok else Color(1, 1, 1, 0.12 if ok else 0.04))
			if sel:
				draw_rect(b, ACCENT, false, 2.0)
			draw_string(font, b.position + Vector2(0, 18), rows[k][1], HORIZONTAL_ALIGNMENT_CENTER, bw, PixelFont.SMALL,
				Color(0.1, 0.08, 0.15) if sel and ok else Color(1, 1, 1, 0.85 if ok else 0.3))
