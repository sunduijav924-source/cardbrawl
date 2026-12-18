extends SceneTree
## 5-р шат: K дарах/барих цохилт, жинлүүр, нэгтгэх байхгүй, «агаарт» sigil.
## godot --headless --path . -s tests/test_step5.gd

const Cards := preload("res://scripts/cards.gd")
const CardGrid := preload("res://scripts/card_grid.gd")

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

	# 1. K богино дарах = хөнгөн цохилт (4%)
	main.balance_enabled = false
	p1.facing = 1
	p2.global_position = p1.global_position + Vector2(50, 0)
	p2.velocity = Vector2.ZERO
	await frames(20)
	var p2_before: float = p2.damage
	await tap("p1_heavy")
	await frames(5)
	check(p1.attack_name == "light", "short K press = light attack (%s)" % p1.attack_name)
	await frames(20)
	check(is_equal_approx(p2.damage - p2_before, 4.0), "light deals 4%% (got %.1f)" % (p2.damage - p2_before))

	# 2. K барих = хүнд цохилт, хүч = барьсан секунд × 1.5
	await frames(40)
	p2.global_position = p1.global_position + Vector2(55, 0)
	p2.velocity = Vector2.ZERO
	p2.damage = 0.0
	Input.action_press("p1_heavy")
	await frames(30)
	check(p1.heavy_hold > 0.4 and p1.state == 0, "holding K charges, still standing (%.2f s)" % p1.heavy_hold)
	Input.action_release("p1_heavy")
	await frames(2)
	check(p1.attack_name == "heavy" and absf(p1.attack_power - 0.75) < 0.06, "0.5 s hold → heavy ×0.75 (%.2f)" % p1.attack_power)
	await frames(30)
	var base: float = p1.moves["heavy"]["damage"]
	check(absf(p2.damage - base * p1.attack_power) < 0.5, "heavy damage scales with hold (%.1f vs %.1f)" % [p2.damage, base * p1.attack_power])
	await frames(40)
	p2.global_position = p1.global_position + Vector2(55, 0)
	p2.velocity = Vector2.ZERO
	p2.damage = 0.0
	Input.action_press("p1_heavy")
	await frames(140)
	Input.action_release("p1_heavy")
	await frames(2)
	check(is_equal_approx(p1.attack_power, 2.0), "hold is capped at ~1.33 s → ×2 (%.2f)" % p1.attack_power)
	await frames(60)

	main.balance_enabled = true
	# 4. Жинлүүр: BALANCE_LIMIT хүрэхэд P1 шагнал авна (хамгийн үнэтэй хөзөр 5%-аар хямдарч, damage эдгэрнэ)
	var limit: float = main.BALANCE_LIMIT
	main.balance = 0.0
	var top := 0
	for s in 3:
		if p1.slots[s]["cost"] > p1.slots[top]["cost"]:
			top = s
	var top_cost: int = p1.slots[top]["cost"]
	var start_before: float = p2.start_damage
	var base_dmg: float = Cards.MOVES[p1.slots[top]["move"]].get("damage", 0.0)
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
	check(p1.slots[top]["cost"] == top_cost and p1.slots[top].get("upgrades") == 1, "P1 top card upgraded, cost kept (%d)" % top_cost)
	var up_dmg: float = p1.moves[Cards.SLOT_MOVES[top]].get("damage", 0.0)
	check(is_equal_approx(up_dmg, base_dmg * (1.0 + p1.UPGRADE_POWER)), "upgraded move hits harder (%.1f -> %.1f)" % [base_dmg, up_dmg])
	check(is_equal_approx(p2.start_damage, start_before), "enemy start damage unchanged by upgrade")
	check(Cards.display_name(p1.slots[top]).ends_with("+"), "upgraded name shows +")

	# 5. Нэгтгэх байхгүй: нэг хөзөр = нэг механик
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var picker = CardGrid.new()
	main.card_layer.add_child(picker)
	picker.start(main.fighters, [], rng)
	var some: String = picker.order.filter(func(id): return not picker._actions(picker.picks[0], id).is_empty())[0]
	check(picker._actions(picker.picks[0], some).all(func(a): return a[0] == "swap"), "card phase offers only swap (no merge)")
	check(not p1.has_method("merge"), "Fighter.merge removed")
	picker.free()
	await frames(3)

	# 6. «Агаарт» sigil: хажуу нүүдэл агаарт ажиллана, бусад sigil-тэй бол үгүй
	p1.slots[1]["sigil"] = "poison"
	check(not Cards.has_sigil(p1.slots[1], "airborne"), "side card not airborne before")
	p1.slots[1]["sigil"] = "airborne"
	p1.global_position = Vector2(640, 300)
	p1.velocity = Vector2.ZERO
	p1.state = 0
	await frames(2)
	Input.action_press("p1_right")
	await tap("p1_special")
	Input.action_release("p1_right")
	check(p1.attack_name == "special_side", "airborne sigil lets side special fire in air (%s)" % p1.attack_name)

	print("FAILS: %d" % fails)
	quit(fails)
