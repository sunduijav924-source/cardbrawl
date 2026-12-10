extends SceneTree
## 5-р шат: золиослол, жинлүүр, merge.
## godot --headless --path . -s tests/test_step5.gd

const Cards := preload("res://scripts/cards.gd")
const CardPick := preload("res://scripts/card_pick.gd")

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.ai = null # P2-ыг тест удирдана
	await frames(60)
	var p1 = main.fighters[0]
	var p2 = main.fighters[1]
	p1.invuln = 0.0
	p2.invuln = 0.0
	check(p1.is_on_floor(), "p1 on floor")

	# 1. Золиослол: хаалт + тусгай 1 секунд
	var before: float = p1.damage
	Input.action_press("p1_shield")
	await frames(3)
	Input.action_press("p1_special")
	await frames(30)
	check(p1.state == 3 and p1.sacrifice_charge > 0.3, "holding shield+special charges, no special move (state %d)" % p1.state)
	await frames(40)
	Input.action_release("p1_special")
	Input.action_release("p1_shield")
	await frames(3)
	check(is_equal_approx(p1.damage, before + 15.0), "sacrifice costs 15%% (%d -> %d)" % [before, p1.damage])
	check(p1.empowered and p1.sacrifice_cooldown > 8.0, "empowered, cooldown %.1f" % p1.sacrifice_cooldown)

	# 2. Хүчирхэгжсэн цохилт: хөнгөн 4% x1.5 = 6%
	p1.facing = 1
	p2.global_position = p1.global_position + Vector2(50, 0)
	p2.velocity = Vector2.ZERO
	await frames(20)
	var p2_before: float = p2.damage
	await tap("p1_light")
	await frames(20)
	check(is_equal_approx(p2.damage - p2_before, 6.0), "empowered light deals 6%% (got %.1f)" % (p2.damage - p2_before))
	check(not p1.empowered, "empower used up")

	# 3. Cooldown үед дахин золиослох боломжгүй
	await frames(40)
	before = p1.damage
	Input.action_press("p1_shield")
	await frames(3)
	Input.action_press("p1_special")
	await frames(75)
	Input.action_release("p1_special")
	Input.action_release("p1_shield")
	await frames(3)
	check(is_equal_approx(p1.damage, before) and not p1.empowered, "sacrifice blocked during cooldown")

	# 4. Жинлүүр: BALANCE_LIMIT хүрэхэд P1 шагнал авна (хамгийн үнэтэй хөзөр 5%-аар хямдарч, damage эдгэрнэ)
	var limit: float = main.BALANCE_LIMIT
	main.balance = 0.0
	var top := 0
	for s in 3:
		if p1.slots[s]["cost"] > p1.slots[top]["cost"]:
			top = s
	var top_cost: int = p1.slots[top]["cost"]
	var start_before: float = p1.start_damage
	p1.damage = 40.0
	main._on_fighter_damaged(p2, p1, limit * 0.6)
	check(is_equal_approx(main.balance, limit * 0.6), "balance tracks P1 damage dealt (%.0f)" % main.balance)
	main._on_fighter_damaged(p1, p2, limit * 0.1)
	check(is_equal_approx(main.balance, limit * 0.5), "balance subtracts P2 damage dealt (%.0f)" % main.balance)
	main._on_fighter_damaged(p2, p1, limit * 0.5)
	check(main.balance == 0.0, "balance resets after reaching %d" % int(limit))
	check(is_equal_approx(p1.damage, 40.0 - main.BALANCE_HEAL), "reward heals the winner by %d%%" % int(main.BALANCE_HEAL))
	main.balance_enabled = false
	main._on_fighter_damaged(p2, p1, limit * 2.0)
	check(main.balance == 0.0, "balance is frozen when disabled")
	main.balance_enabled = true
	check(p1.slots[top]["cost"] == maxi(top_cost - 5, 0) and p1.slots[top].get("upgrades") == 1,
		"P1 top card upgraded %d -> %d" % [top_cost, p1.slots[top]["cost"]])
	check(is_equal_approx(p1.start_damage, start_before - (top_cost - p1.slots[top]["cost"])), "start_damage lowered")
	check(Cards.display_name(p1.slots[top]).ends_with("+"), "upgraded name shows +")

	# 5. Merge: гарын хөзрийн sigil-ийг сувгийн хөзөрт шилжүүлнэ
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var picker = CardPick.new()
	main.card_layer.add_child(picker)
	picker.start(main.fighters, [], rng)
	var pp: Dictionary = picker.picks[0]
	var source: Dictionary = pp["options"][0]
	var choices: Array = CardPick.actions(p1, source)
	check(choices[0] == -1, "first action is swap")
	for s in choices.slice(1):
		check(not Cards.has_sigil(p1.slots[s], source["sigil"]), "merge target %d lacks the sigil" % s)
	if choices.size() > 1:
		await tap("p1_right")
		check(pp["target"] == choices[1], "right arrow selects merge target (%d)" % pp["target"])
		var into: int = pp["target"]
		var into_cost: int = p1.slots[into]["cost"]
		var hand_before: int = p1.hand.size()
		await tap("p1_light")
		check(pp["done"], "merge confirmed")
		check(p1.slots[into].get("extra_sigil") == source["sigil"], "target card gains %s" % source["sigil"])
		check(p1.slots[into]["cost"] == into_cost + ceili(source["cost"] / 2.0), "merge cost +half (%d -> %d)" % [into_cost, p1.slots[into]["cost"]])
		check(p1.hand.size() == hand_before - 1, "source card consumed")
		check(p1.has_slot_sigil(source["sigil"]), "has_slot_sigil sees merged sigil")
	picker._confirm(picker.picks[1])
	await frames(3)

	# 6. Нэмэлт «агаарт» sigil: хажуу нүүдэл агаарт ажиллана
	p1.slots[1].erase("extra_sigil")
	p1.slots[1]["sigil"] = "poison"
	check(not Cards.has_sigil(p1.slots[1], "airborne"), "side card not airborne before")
	p1.slots[1]["extra_sigil"] = "airborne"
	p1.global_position = Vector2(640, 300)
	p1.velocity = Vector2.ZERO
	p1.state = 0
	await frames(2)
	Input.action_press("p1_right")
	await tap("p1_special")
	Input.action_release("p1_right")
	check(p1.attack_name == "special_side", "merged airborne lets side special fire in air (%s)" % p1.attack_name)

	print("FAILS: %d" % fails)
	quit(fails)
