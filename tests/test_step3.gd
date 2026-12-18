extends SceneTree
## Хөзөр сонгох дэлгэц (card_grid.gd): амь алдахад солих, дурын сувагт тавих, «Үргэлжлүүлэх», хугацаа дуусах,
## компьютерийн сонголт, хулганаар чирэх / дарах, pop-up хаах, тулааны өмнөх 3 хөзөр, 30%-ийн хязгаар, төрх.

const Cards := preload("res://scripts/cards.gd")
const CardGrid := preload("res://scripts/card_grid.gd")
const Game := preload("res://scripts/game.gd")

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


func grid(main):
	for c in main.card_layer.get_children():
		if c is CardGrid:
			return c
	return null


## Курсорыг тухайн индекс рүү (хөзрүүд + «Үргэлжлүүлэх») баруун товчоор хүргэнэ.
func move_to(prefix: String, p: Dictionary, index: int) -> void:
	while p["cursor"] != index:
		await tap(prefix + "right")


## «Үргэлжлүүлэх» дээр очоод батална.
func press_continue(prefix: String, g, p: Dictionary) -> void:
	await move_to(prefix, p, g.order.size())
	await tap(prefix + "heavy")


func ko(main, f) -> Object:
	f.invuln = 0.0
	f.global_position = Vector2(-1000, 300)
	for i in 200:
		await physics_frame
		if grid(main) != null:
			break
	return grid(main)


func mouse_button(g, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	g._gui_input(ev)


func mouse_move(g, pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	g._gui_input(ev)


func click(g, pos: Vector2) -> void:
	mouse_button(g, pos, true)
	mouse_button(g, pos, false)


## Хөзрийг суваг руу чирнэ.
func drag(g, id: String, slot: int) -> void:
	var from: Vector2 = g._tile_rect(g.order.find(id)).get_center()
	var to: Vector2 = g._slot_rect(slot).get_center()
	mouse_button(g, from, true)
	mouse_move(g, from + Vector2(20, -20))
	mouse_move(g, to)
	mouse_button(g, to, false)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Нээсэн онцгой хөзөргүй тохиргоо (хэрэглэгчийн файлыг хөндөхгүй)
	Game.settings_path = "user://test_step3.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.settings_path))
	Game.mode = Game.Mode.VERSUS_AI
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.ai = null # тест нь P2-ыг гараар удирдана
	await frames(10)
	var p1 = main.fighters[0]
	var p2 = main.fighters[1]

	# 1. Амь алдахад хөзрийн дэлгэц, нэг дэлгэцэд нэг тоглогч (P1 эхлээд, дараа нь P2)
	var g = await ko(main, p2)
	check(paused and g != null, "KO pauses game and opens the card screen")
	check(g.order.size() == Cards.pool().size(), "all %d normal cards are offered" % Cards.pool().size())
	var pp1: Dictionary = g.picks[0]
	var pp2: Dictionary = g.picks[1]
	check(pp2["lost"] and not pp1["lost"], "loser is marked")
	check(g.active() == pp1, "P1's screen first")
	var p1_before: Array = p1.slots.map(func(c): return c["id"])
	await press_continue("p1_", g, pp1)
	check(pp1["done"] and pp1["choice"]["swap"].is_empty(), "«Үргэлжлүүлэх» without a pick keeps cards")
	check(g.active() == pp2, "then P2's turn")

	# 2. P2: хөзөр → pop-up → үндсэн суваг → «Үргэлжлүүлэх»
	var idx: int = g.order.find(g.order.filter(func(id): return g._valid(pp2, id, Cards.CARDS[id]["slot"]))[0])
	var pick_id: String = g.order[idx]
	var home: int = Cards.CARDS[pick_id]["slot"]
	await move_to("p2_", pp2, idx)
	await tap("p2_heavy")
	check(pp2["stage"] == "slot" and pp2["slot"] == home, "heavy opens the detail pop-up on the home slot")
	await tap("p2_heavy")
	check(pp2["pending"] == [pick_id, home] and pp2["cursor"] == g.order.size(), "placing moves the cursor to «Үргэлжлүүлэх»")
	check(not pp2["done"], "nothing is applied before «Үргэлжлүүлэх»")
	await tap("p2_heavy")
	await frames(5)
	check(not paused, "game resumes after both confirm")
	check(p2.slots[home]["id"] == pick_id and p1.slots.map(func(c): return c["id"]) == p1_before, "swap applied, keep leaves p1 as is")
	for i in 10:
		await physics_frame
	check(p2.state != 4 and is_equal_approx(p2.damage, p2.card_cost), "p2 respawned at its new card total %d" % p2.card_cost)
	check(p1.start_damage == p1.card_cost, "p1's start damage = its own cards (%d)" % p1.card_cost)

	# 3. Pop-up-д өөр суваг, хаалтаар буцах; хулганаар чирж тавих
	g = await ko(main, p1)
	pp1 = g.picks[0]
	pp2 = g.picks[1]
	idx = g.order.find(g.order.filter(func(id): return g._actions(pp1, id).size() == 3)[0])
	pick_id = g.order[idx]
	home = Cards.CARDS[pick_id]["slot"]
	await move_to("p1_", pp1, idx)
	await tap("p1_heavy")
	await tap("p1_shield")
	check(pp1["stage"] == "card" and not pp1["done"], "shield closes the pop-up")
	await tap("p1_heavy")
	await tap("p1_right")
	var other: int = pp1["slot"]
	check(other != home, "right moves to another slot (%s → slot %d)" % [pick_id, other])
	await tap("p1_heavy")
	check(pp1["pending"] == [pick_id, other], "card staged outside its home slot")
	# Хулганаар өөр хөзрийг чирж тавихад хүлээгдэж буй солилт солигдоно
	var drag_id: String = g.order.filter(func(id): return id != pick_id and g._valid(pp1, id, 0))[0]
	drag(g, drag_id, 0)
	check(pp1["pending"] == [drag_id, 0], "mouse drag stages %s into slot 0" % drag_id)
	# Хөзөр дээр дарахад pop-up, гадна дарахад хаагдана; Esc ч хаана
	click(g, g._tile_rect(g.order.find(pick_id)).get_center())
	check(pp1["stage"] == "slot" and g.order[pp1["cursor"]] == pick_id, "click on a card opens its pop-up")
	click(g, Vector2(10, 10))
	check(pp1["stage"] == "card", "click outside closes the pop-up")
	click(g, g._tile_rect(g.order.find(pick_id)).get_center())
	await tap("ui_cancel")
	check(pp1["stage"] == "card", "Esc closes the pop-up")
	click(g, g._tile_rect(g.order.find(pick_id)).get_center())
	click(g, g._popup_slot_rect(other).get_center())
	check(pp1["pending"] == [pick_id, other], "clicking a slot button in the pop-up places the card")
	click(g, g.CONTINUE_RECT.get_center())
	check(pp1["done"], "clicking «Үргэлжлүүлэх» confirms")
	await press_continue("p2_", g, pp2)
	await frames(5)
	check(p1.slots[other]["id"] == pick_id, "card placed outside its home slot")

	# 4. Компьютер өөрөө сонгоно, тоноглосон хөзөр сонгогдохгүй
	g = await ko(main, p2)
	pp2 = g.picks[1]
	check(g._actions(pp2, p2.slots[0]["id"]).is_empty(), "equipped card can't be picked again")
	g.picks[0]["ai"] = true
	pp2["ai"] = true
	var t0 := Time.get_ticks_msec()
	while grid(main) != null and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	check(grid(main) == null, "computer sides confirm on their own")

	# 5. Хугацаа дуусвал солихгүй
	g = await ko(main, p1)
	var before: Array = [p1.slots.map(func(c): return c["id"]), p2.slots.map(func(c): return c["id"])]
	g.timed = true
	g.time_left = 0.05
	var t1 := Time.get_ticks_msec()
	while grid(main) != null and Time.get_ticks_msec() - t1 < 3000:
		await process_frame
	await frames(3)
	check(not paused and [p1.slots.map(func(c): return c["id"]), p2.slots.map(func(c): return c["id"])] == before, "timeout keeps current cards")
	main.queue_free()
	await frames(2)

	# 6. Тулааны өмнө: дурын 3 хөзөр, дурын суваг, буцаах, хязгаар, «Үргэлжлүүлэх», төрх
	Game.mode = Game.Mode.TWO_PLAYER
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	p1 = main.fighters[0]
	var d := CardGrid.new()
	main.card_layer.add_child(d)
	d.start(main.fighters, [], main.rng, 1, -1, true)
	var dp: Dictionary = d.picks[0]
	check(d.draft and d.order.size() == Cards.pool().size(), "draft offers all normal cards")
	var sides: Array = d.order.filter(func(id): return Cards.CARDS[id]["slot"] == 1)
	await move_to("p1_", dp, d.order.find(sides[0]))
	await tap("p1_heavy")
	await tap("p1_heavy")
	await move_to("p1_", dp, d.order.find(sides[1]))
	await tap("p1_heavy")
	await tap("p1_right")
	await tap("p1_heavy")
	check(dp["chosen"].size() == 2 and dp["chosen"][1][1] != 1, "second side card goes to another slot (%s)" % str(dp["chosen"]))
	await tap("p1_shield")
	check(dp["chosen"].size() == 1, "shield undoes the last pick")
	drag(d, sides[1], 2)
	check(dp["chosen"].size() == 2 and dp["chosen"][1] == [sides[1], 2], "mouse drag places a card")
	# Тавьсан хөзөр дээр (доорх жагсаалтад) нэг дарахад буцна, дахин дарахад дэлгэрэнгүй
	click(d, d._tile_rect(d.order.find(sides[1])).get_center())
	check(dp["chosen"].size() == 1 and dp["stage"] == "card", "one click on a placed card returns it")
	drag(d, sides[1], 2)
	click(d, d._slot_rect(2).get_center())
	check(dp["chosen"].size() == 1, "one click on a filled slot returns its card")
	drag(d, sides[1], 2)
	check(d._actions(dp, sides[2]).size() == 3, "no cost cap: the expensive %s can still go in any slot" % sides[2])
	await press_continue("p1_", d, dp)
	check(not dp["done"] and not d.can_continue(dp), "«Үргэлжлүүлэх» is disabled before 3 cards")
	var cheap: String = Cards.cheapest(d.order.filter(func(id): return Cards.CARDS[id]["slot"] == 0))
	await move_to("p1_", dp, d.order.find(cheap))
	await tap("p1_heavy")
	await tap("p1_heavy")
	check(dp["cursor"] == d.order.size() and d.can_continue(dp), "3rd card → cursor on «Үргэлжлүүлэх»")
	await tap("p1_special")
	check(dp["skin"] == 1, "special cycles the skin")
	click(d, d._skin_rect(3).get_center())
	check(dp["skin"] == 3, "clicking a swatch picks the skin")
	await tap("p1_heavy")
	check(dp["done"], "three cards confirmed")
	# «★ Санал болгох»: шинэ сонголтод 3 хөзрийг шууд тавина
	var d2 := CardGrid.new()
	main.card_layer.add_child(d2)
	d2.start(main.fighters, [], main.rng, 1, -1, true)
	var dp2: Dictionary = d2.picks[0]
	click(d2, d2.RECOMMEND_RECT.get_center())
	check(dp2["chosen"].map(func(c): return c[0]) == d2.RECOMMENDED and d2.can_continue(dp2), "recommend fills a ready deck (%s)" % str(dp2["chosen"]))
	check(not d2.timed and d2.time_left > 0.0, "no time limit offline")
	d2.free()
	for i in 60:
		await process_frame
		if not is_instance_valid(d):
			break
	var ids: Array = p1.slots.map(func(c): return c["id"])
	check(ids.has(sides[0]) and ids.has(sides[1]) and ids.has(cheap), "picked cards fill all three slots (%s)" % str(ids))
	check(is_equal_approx(p1.damage, p1.card_cost) and p1.hand.is_empty(),
		"my start damage = my picked cards' total (%d)" % p1.card_cost)
	check(p1.skin == 3 and main.fighters[1].skin != 3, "skin applied, the computer avoids the same skin")
	main.queue_free()
	Game.mode = Game.Mode.VERSUS_AI
	print("FAILS: %d" % fails)
	quit(fails)
