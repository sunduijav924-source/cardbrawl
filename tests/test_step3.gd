extends SceneTree
## Бүх хөзрөөс сонгох дэлгэц (card_grid.gd): амь алдахад хоёр тал сонгоно, дурын сувагт тавих, нэгтгэх,
## «Солихгүй», хугацаа дуусах, компьютерийн сонголт, тулааны өмнөх 3 хөзрийн сонголт.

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


## Курсорыг тухайн индекс рүү баруун товчоор хүргэнэ.
func move_to(prefix: String, p: Dictionary, index: int) -> void:
	while p["cursor"] != index:
		await tap(prefix + "right")


func ko(main, f) -> Object:
	f.invuln = 0.0
	f.global_position = Vector2(-1000, 300)
	for i in 200:
		await physics_frame
		if grid(main) != null:
			break
	return grid(main)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Game.mode = Game.Mode.VERSUS_AI
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.ai = null # тест нь P2-ыг гараар удирдана
	await frames(10)
	var p1 = main.fighters[0]
	var p2 = main.fighters[1]

	# 1. Амь алдахад бүх хөзрийн дэлгэц
	var g = await ko(main, p2)
	check(paused and g != null, "KO pauses game and opens the all-cards screen")
	check(g.order.size() == Cards.CARDS.size() + 1 and g.order[-1] == "", "all %d cards + «keep» are offered" % Cards.CARDS.size())
	var pp1: Dictionary = g.picks[0]
	var pp2: Dictionary = g.picks[1]
	check(pp2["lost"] and not pp1["lost"], "both players choose, loser is marked")

	# 2. P2: эзэмшээгүй хөзрийг үндсэн сувагт нь солино. P1: Солихгүй
	var equipped: Array = p2.slots.map(func(c): return c["id"])
	var idx: int = g.order.find(g.order.filter(func(id): return id != "" and not equipped.has(id))[0])
	var pick_id: String = g.order[idx]
	var home: int = Cards.CARDS[pick_id]["slot"]
	var expect: float = p2.start_damage - p2.slots[home]["cost"] + Cards.CARDS[pick_id]["cost"]
	await move_to("p2_", pp2, idx)
	await tap("p2_light")
	check(pp2["stage"] == "slot" and pp2["slot"] == home and pp2["row"] == 0, "picking a card moves to the slot step (home slot, «swap» row)")
	await tap("p2_light")
	check(pp2["done"] and pp2["choice"] == [pick_id, "swap", home], "p2 picked %s into its home slot" % pick_id)
	var p1_before: Array = p1.slots.map(func(c): return c["id"])
	await move_to("p1_", pp1, g.order.size() - 1)
	await tap("p1_light")
	await frames(5)
	check(not paused, "game resumes after both confirm")
	check(p2.slots[home]["id"] == pick_id and p1.slots.map(func(c): return c["id"]) == p1_before, "swap applied, keep leaves p1 as is")
	for i in 10:
		await physics_frame
	check(p2.state != 4 and is_equal_approx(p2.damage, expect), "p2 respawned at the new start damage %d" % expect)

	# 3. Суваг сонгох алхамд өөр суваг: дурын хөзрийг дурын сувагт
	g = await ko(main, p1)
	pp1 = g.picks[0]
	pp2 = g.picks[1]
	equipped = p1.slots.map(func(c): return c["id"])
	idx = g.order.find(g.order.filter(func(id): return id != "" and not equipped.has(id))[0])
	pick_id = g.order[idx]
	home = Cards.CARDS[pick_id]["slot"]
	await move_to("p1_", pp1, idx)
	await tap("p1_light")
	await tap("p1_shield")
	check(pp1["stage"] == "card" and not pp1["done"], "shield goes back from the slot step")
	await tap("p1_light")
	await tap("p1_right")
	var act: Array = g._selected(pp1)
	check(act[0] == "swap" and act[1] != home, "right moves to another slot (%s → slot %d)" % [pick_id, act[1]])
	await tap("p1_light")
	await move_to("p2_", pp2, g.order.size() - 1)
	await tap("p2_light")
	await frames(5)
	check(p1.slots[act[1]]["id"] == pick_id, "card placed outside its home slot")

	# 4. Нэгтгэх: sigil нэмэгдэнэ
	g = await ko(main, p2)
	pp1 = g.picks[0]
	pp2 = g.picks[1]
	var merge_found := false
	for i in g.order.size() - 1:
		var a: Array = g._actions(pp2, g.order[i])
		var m: Array = a.filter(func(x): return x[0] == "merge")
		if not m.is_empty():
			await move_to("p2_", pp2, i)
			await tap("p2_light")
			if pp2["row"] != 1:
				await tap("p2_down")
			check(pp2["row"] == 1, "slot step can select the «merge» row")
			while not g._valid(pp2, g._selected(pp2)):
				await tap("p2_right")
			var target: int = pp2["slot"]
			var sigil: String = Cards.CARDS[g.order[i]]["sigil"]
			var cost_before: int = p2.slots[target]["cost"]
			await tap("p2_light")
			pp1["ai"] = true
			var t0 := Time.get_ticks_msec()
			while grid(main) != null and Time.get_ticks_msec() - t0 < 3000:
				await process_frame
			check(p2.slots[target].get("extra_sigil", "") == sigil and p2.slots[target]["cost"] > cost_before,
				"merge adds «%s» to slot %d and raises its cost" % [sigil, target])
			merge_found = true
			break
	check(merge_found, "a merge option exists")
	check(grid(main) == null, "computer side confirms on its own")

	# 5. Хугацаа дуусвал «Солихгүй»
	g = await ko(main, p1)
	var before: Array = [p1.slots.map(func(c): return c["id"]), p2.slots.map(func(c): return c["id"])]
	g.time_left = 0.05
	var t1 := Time.get_ticks_msec()
	while grid(main) != null and Time.get_ticks_msec() - t1 < 3000:
		await process_frame
	await frames(3)
	check(not paused and [p1.slots.map(func(c): return c["id"]), p2.slots.map(func(c): return c["id"])] == before, "timeout keeps current cards")
	main.queue_free()
	await frames(2)

	# 6. Тулааны өмнө: дурын 3 хөзөр, дурын суваг, буцаах
	Game.mode = Game.Mode.TWO_PLAYER
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	p1 = main.fighters[0]
	var d := CardGrid.new()
	main.card_layer.add_child(d)
	d.start(main.fighters, [], main.rng, 1, -1, true)
	var dp: Dictionary = d.picks[0]
	check(d.draft and d.order.size() == Cards.CARDS.size(), "draft offers all cards")
	var sides: Array = d.order.filter(func(id): return Cards.CARDS[id]["slot"] == 1)
	await move_to("p1_", dp, d.order.find(sides[0]))
	await tap("p1_light")
	await tap("p1_light")
	await move_to("p1_", dp, d.order.find(sides[1]))
	await tap("p1_light")
	await tap("p1_light")
	check(dp["chosen"].size() == 2 and dp["chosen"][1][1] != 1, "second side card goes to a free slot (%s)" % str(dp["chosen"]))
	await tap("p1_shield")
	check(dp["chosen"].size() == 1, "shield undoes the last pick")
	await move_to("p1_", dp, d.order.find(sides[1]))
	await tap("p1_light")
	await tap("p1_light")
	await move_to("p1_", dp, d.order.find(sides[2]))
	await tap("p1_light")
	await tap("p1_light")
	check(dp["done"], "three cards picked")
	for i in 60:
		await process_frame
		if not is_instance_valid(d):
			break
	var ids: Array = p1.slots.map(func(c): return c["id"])
	check(ids.has(sides[0]) and ids.has(sides[1]) and ids.has(sides[2]), "three side cards fill all three slots (%s)" % str(ids))
	check(is_equal_approx(p1.damage, p1.start_damage) and p1.hand.is_empty(), "start damage = picked cards' cost")
	main.queue_free()
	Game.mode = Game.Mode.VERSUS_AI
	print("FAILS: %d" % fails)
	quit(fails)
