extends SceneTree
## Хөзрийн тусгай чадварууд: бултах, даш, хүч цуглуулах, татах, үсрэлт сэргээх.

const Game := preload("res://scripts/game.gd")
const Cards := preload("res://scripts/cards.gd")
const F := preload("res://scripts/fighter.gd")

var fails := 0
var main
var p1
var p2
var p2_bits := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func reset(card_id: String, slot: int, p1_pos := Vector2(560, 500), p2_pos := Vector2(620, 500)) -> void:
	p1.set_slot(slot, Cards.card(card_id))
	for f in [p1, p2]:
		f.state = F.State.NORMAL
		f.velocity = Vector2.ZERO
		f.damage = 30.0
		f.invuln = 0.0
		f.hitstop = 0.0
		f.attack_name = ""
		f.empowered = false
	p1.global_position = p1_pos
	p2.global_position = p2_pos
	p1.facing = 1
	p2.facing = -1
	p2_bits = 0
	await frames(10)


func tap(action: String, hold := 3) -> void:
	Input.action_press(action)
	await frames(hold)
	Input.action_release(action)


## P2 хөнгөн цохилт (хүүхэлдэйн оролт)
func p2_attack() -> void:
	p2_bits = F.BTN_LIGHT
	await frames(2)
	p2_bits = 0


func _run() -> void:
	Game.mode = Game.Mode.TWO_PLAYER
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	p1 = main.fighters[0]
	p2 = main.fighters[1]
	main.input_hooks[1] = func() -> int: return p2_bits
	main.balance_enabled = false

	# 1. Бултах амжилттай: P2 цохиход P1 бултаж ард нь гарна
	await reset("fox", 0)
	await tap("p1_special", 2)
	await p2_attack()
	await frames(20)
	check(is_equal_approx(p1.damage, 30.0), "fox counter: no damage taken (%.0f)" % p1.damage)
	check(p2.damage > 30.0 and p1.global_position.x > p2.global_position.x, "fox counter: attacker hurt, fox ends up behind (p1 x %d, p2 x %d)" % [p1.global_position.x, p2.global_position.x])
	check(p1.empowered, "fox «revenge» sigil: next hit empowered after a counter")

	# 2. Бултах цонхыг өнгөрөөвөл цохиулна
	await reset("fox", 0)
	await tap("p1_special", 2)
	await frames(22)
	await p2_attack()
	await frames(20)
	check(p1.damage > 30.0, "fox counter: mistimed counter gets punished (%.0f)" % p1.damage)

	# 3. Чоно: урагш үсэрч дайрна
	await reset("wolf", 1, Vector2(400, 500), Vector2(950, 500))
	var x0: float = p1.global_position.x
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	await frames(14)
	check(p1.global_position.x - x0 > 80.0 and not p1.grounded, "wolf pounces forward through the air (%d px)" % (p1.global_position.x - x0))
	await frames(40)
	await reset("wolf", 1, Vector2(400, 500), Vector2(560, 500))
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	await frames(30)
	check(p2.damage > 30.0, "wolf pounce hits the enemy (%.0f)" % p2.damage)

	# 4. Буга: эвэрээр дээш хүчтэй шиднэ
	await reset("deer", 1, Vector2(560, 500), Vector2(620, 500))
	p2.damage = 60.0
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	await frames(16)
	check(p2.damage > 60.0 and p2.velocity.y < -500.0 and absf(p2.velocity.x) < absf(p2.velocity.y) * 0.3,
		"deer antlers launch straight up (vel %s)" % str(p2.velocity))
	await frames(60)

	# 5. Хүч цуглуулах: удаан барих тусам хүчтэй
	var dealt := []
	for hold in [2, 60]:
		await reset("bear", 1, Vector2(560, 500), Vector2(610, 500))
		Input.action_press("p1_right")
		await tap("p1_special", hold)
		Input.action_release("p1_right")
		await frames(40)
		dealt.append(p2.damage - 30.0)
	check(dealt[1] > dealt[0] * 1.6, "bear charge: held hit is much stronger (%.1f vs %.1f)" % [dealt[0], dealt[1]])

	# 6. Могой: хазаж хордуулна, хор цаг хугацаанд damage нэмнэ
	await reset("snake", 1, Vector2(500, 500), Vector2(610, 500))
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	await frames(10)
	var after_bite: float = p2.damage
	check(after_bite > 30.0 and p2.poison_time > 0.0, "snake bite poisons (%.0f%%, poison %.1fs)" % [after_bite, p2.poison_time])
	await frames(200)
	check(p2.damage >= after_bite + 5.0 and p2.poison_time == 0.0, "poison adds damage over time (%.0f → %.0f)" % [after_bite, p2.damage])

	# 6b. Яст мэлхий: хясаанд нуугдаж цохилт нэвтрэхгүй
	await reset("turtle", 0)
	await tap("p1_special", 2)
	await frames(4)
	check(p1._is_shelled(), "turtle hides in its shell")
	p1.take_hit(p2, p2.moves["heavy"])
	check(is_equal_approx(p1.damage, 30.0), "nothing gets through the shell")
	await frames(60)

	# 6c. Зараа: өргөстэй бөмбөлөг болж өнхөрнө
	await reset("hedgehog", 0, Vector2(400, 500), Vector2(900, 500))
	x0 = p1.global_position.x
	await tap("p1_special", 2)
	await frames(24)
	check(p1.global_position.x - x0 > 60.0, "hedgehog rolls forward (%d px)" % (p1.global_position.x - x0))
	await frames(30)

	# 7. Туулай: агаарын үсрэлт сэргэнэ
	await reset("rabbit", 2, Vector2(560, 300), Vector2(900, 500))
	p1.jumps_left = 0
	p1.grounded = false
	Input.action_press("p1_jump")
	await tap("p1_special", 2)
	Input.action_release("p1_jump")
	await frames(8)
	check(p1.jumps_left >= 1, "rabbit up special refreshes an air jump")

	# 8. Хөзөр бүр давтагдашгүй sigil
	var sigils := {}
	for id in Cards.CARDS:
		sigils[Cards.CARDS[id]["sigil"]] = true
	check(sigils.size() == Cards.CARDS.size(), "every card has a unique sigil (%d / %d)" % [sigils.size(), Cards.CARDS.size()])

	print("FAILS: %d" % fails)
	quit(fails)
