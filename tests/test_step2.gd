extends SceneTree

const Cards := preload("res://scripts/cards.gd")

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Ижил seed → ижил deck, суваг бүр зөв төрлийн хөзөртэй
	var Fighter := load("res://scripts/fighter.gd")
	var a = Fighter.new()
	var b = Fighter.new()
	var r1 := RandomNumberGenerator.new(); r1.seed = 42
	var r2 := RandomNumberGenerator.new(); r2.seed = 42
	Cards.deal(a, r1)
	Cards.deal(b, r2)
	check(a.slots.map(func(c): return c.id) == b.slots.map(func(c): return c.id), "same seed same slots")
	for s in 3:
		check(a.slots[s].slot == s, "slot %d holds right type" % s)
	check(a.hand.size() == 3, "hand has 3 cards")
	var cost := 0.0
	for c in a.slots:
		cost += c.cost
	check(a.card_cost == cost, "card_cost = sum of costs (%d)" % cost)
	a.free(); b.free()

	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.ai = null # тест нь P2-ыг гараар удирдана
	await frames(5)
	var p1 = main.fighters[0]
	var p2 = main.fighters[1]
	check(p1.damage == p1.card_cost and p2.damage == p2.card_cost and p1.damage > 0,
		"each side starts at its OWN card total (p1 %d, p2 %d)" % [p1.damage, p2.damage])

	# Хоёуланг нь ойртуулж, газарт буулгана
	await frames(60)
	check(p1.is_on_floor(), "p1 landed")
	p2.global_position = p1.global_position + Vector2(50, 0)
	p1.facing = 1
	p2.invuln = 0.0
	p1.invuln = 0.0
	await frames(2)

	# Тусгай нүүдэл бүрийг ажиллуулна
	for slot in 3:
		p1.set_slot(slot, Cards.card({0: "hedgehog", 1: "bear", 2: "wolf"}[slot]))
	var before: float = p2.damage
	Input.action_press("p1_special")
	await frames(2)
	Input.action_release("p1_special")
	check(p1.state == 1 and p1.attack_name == "special_neutral", "neutral special starts (Зараа)")
	await frames(40)
	check(p2.damage > before, "neutral special hit p2 (%d -> %d)" % [before, p2.damage])

	# Хамгаалалт эвдэх
	await frames(80)
	p1.set_slot(1, Cards.card("bull"))
	p2.global_position = p1.global_position + Vector2(60, 0)
	p2.velocity = Vector2.ZERO
	await frames(30)
	p2.state = 3 # SHIELD
	Input.action_press("p2_shield")
	Input.action_press("p1_right")
	Input.action_press("p1_special")
	await frames(2)
	Input.action_release("p1_special")
	Input.action_release("p1_right")
	check(p1.attack_name == "special_side", "side special starts (Бух)")
	await frames(30)
	Input.action_release("p2_shield")
	check(p2.state == 2 and p2.hitstun_time > 0.1, "guard_break broke shield (state %d, stun %.2f)" % [p2.state, p2.hitstun_time])

	print("FAILS: %d" % fails)
	quit(fails)
