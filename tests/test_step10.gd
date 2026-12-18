extends SceneTree
## Хөзрийн тусгай чадварууд: бултах, даш, хүч цуглуулах, үсрэлт сэргээх; cooldown; харагдах sigil-ууд
## (уур хилэн, хүчтэй шидэлт, хурдан, өргөс); хөзөр бүр (энгийн + онцгой) нүүдлээ хийж чадна; агаарт хажуугийн чадвар.

const Game := preload("res://scripts/game.gd")
const Cards := preload("res://scripts/cards.gd")
const F := preload("res://scripts/fighter.gd")
const CardEffects := preload("res://scripts/card_effects.gd")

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
		f.slot_cd = [0.0, 0.0, 0.0]
		f.haste_time = 0.0
		f.slam_time = 0.0
		f.poison_time = 0.0
		f.hitstun_time = 0.0
		f.attack_card = {}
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
	p2_bits = F.BTN_HEAVY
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
	p2.damage = 40.0
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	await frames(16)
	check(p2.damage > 40.0 and p2.velocity.y < -500.0 and absf(p2.velocity.x) < absf(p2.velocity.y) * 0.3,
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

	# 8. Энгийн хөзөр бүр давтагдашгүй sigil; онцгой хөзөр нэг нүүдэл + нэг sigil
	var sigils := {}
	for id in Cards.pool():
		sigils[Cards.CARDS[id]["sigil"]] = true
	check(sigils.size() == Cards.pool().size(), "every normal card has a unique sigil (%d / %d)" % [sigils.size(), Cards.pool().size()])
	check(Cards.specials().size() >= 4 and Cards.specials().all(func(id): return Cards.sigils(Cards.CARDS[id]).size() == 1 \
		and Cards.art(Cards.card(id)) != null), "%d special cards, one sigil each, with art" % Cards.specials().size())

	# 9. Cooldown: нэг сувгийг дахин шууд ашиглахгүй; дээш суваг агаарт буцахад cooldown үл хамаарна
	await reset("wolf", 1, Vector2(400, 500), Vector2(950, 500))
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	check(absf(p1.slot_cd[1] - CardEffects.cooldown(p1.slots[1])) < 0.2, "using a card starts its cooldown (%.1fs)" % p1.slot_cd[1])
	for i in 90:
		await physics_frame
		if p1.state == F.State.NORMAL and p1.grounded:
			break
	Input.action_press("p1_right")
	await tap("p1_special", 2)
	Input.action_release("p1_right")
	check(p1.state != F.State.ATTACK and p1.slot_cd[1] > 0.0, "card can't be used again during cooldown")
	await reset("rabbit", 2, Vector2(560, 300), Vector2(900, 500))
	p1.slot_cd[2] = 5.0
	p1.grounded = false
	Input.action_press("p1_jump")
	await tap("p1_special", 2)
	Input.action_release("p1_jump")
	check(p1.attack_name == "special_up" or p1.jumps_left >= 1, "up card still works in the air for recovery despite cooldown")
	await frames(30)

	# 9b. Cooldown-ы үед товч дарахад дохио (cooldown_denied) гарна
	var denied := [0.0]
	p1.cooldown_denied.connect(func(_f, sec): denied[0] = sec)
	await reset("fox", 0)
	p1.slot_cd[0] = 2.0
	await tap("p1_special", 2)
	await frames(2)
	check(denied[0] > 1.5 and p1.state != F.State.ATTACK, "pressing a card on cooldown shows the seconds left (%.1f)" % denied[0])

	# 9c. Шонхор: газраас өндөр нисэж гараад доош шумбана
	await reset("falcon", 0, Vector2(560, 500), Vector2(900, 500))
	var y0: float = p1.global_position.y
	await tap("p1_special", 2)
	var top := y0
	var dived := false
	for i in 60:
		await physics_frame
		top = minf(top, p1.global_position.y)
		if p1.attack_active and p1.velocity.y > 300.0:
			dived = true
	check(y0 - top > 120.0, "falcon flies high from the ground first (%d px)" % (y0 - top))
	check(dived, "then dives down with an active hitbox")
	await frames(40)

	# 10. «Уур хилэн»: цохиулсан дайсан нэмж мэдээ алдана
	var stun := []
	for card in [{}, Cards.card("bear")]:
		await reset("fox", 0)
		p1.attack_card = card
		p2.take_hit(p1, p1.moves["heavy"])
		stun.append(p2.hitstun_time)
	var expect_stun: float = minf(stun[0] + CardEffects.FURY_STUN, CardEffects.FURY_STUN_CAP)
	check(absf(stun[1] - expect_stun) < 0.01 and stun[1] > stun[0], "fury adds up to %.2fs stun, capped at %.2fs (%.2f → %.2f)" % [CardEffects.FURY_STUN, CardEffects.FURY_STUN_CAP, stun[0], stun[1]])

	# 11. «Хүчтэй шидэлт»: шидэгдсэн дайсан газар мөргөвөл нэмэлт damage
	await reset("fox", 0)
	p1.attack_card = Cards.card("deer")
	p2.take_hit(p1, p1.moves["heavy"])
	check(p2.slam_time > 0.0, "heavy launch opens the slam window")
	p2.global_position = Vector2(640, 380)
	p2.velocity = Vector2(0, 700)
	p2.state = F.State.HITSTUN
	p2.hitstun_time = 1.0
	p2.hitstop = 0.0
	p2.grounded = false
	p2.was_on_floor = false
	var before_slam: float = p2.damage
	for i in 40:
		await physics_frame
		if p2.grounded:
			break
	check(is_equal_approx(p2.damage - before_slam, CardEffects.SLAM_DAMAGE), "slamming into the stage costs +%d%% (got %.1f)" % [CardEffects.SLAM_DAMAGE, p2.damage - before_slam])

	# 12. «Хурдан»: нүүдлийн дараа хурд нэмэгдэнэ
	await reset("rabbit", 2, Vector2(560, 500), Vector2(900, 500))
	Input.action_press("p1_jump")
	await tap("p1_special", 2)
	Input.action_release("p1_jump")
	check(p1.haste_time > 0.0, "quick sigil gives a speed boost after the move (%.1fs)" % p1.haste_time)
	await frames(60)

	# 13. «Өргөс»: Зараатай тоглогчийг цохисон хүн өргөсөнд хатгуулна
	await reset("fox", 0)
	p2.set_slot(0, Cards.card("hedgehog"))
	p2.take_hit(p1, p1.moves["light"])
	check(is_equal_approx(p1.damage, 30.0 + CardEffects.THORNS_DAMAGE), "thorns hurt the attacker (+%d%%)" % CardEffects.THORNS_DAMAGE)

	# 14. Хөзөр бүр (энгийн + онцгой) үндсэн сувагтаа нүүдлээ хийж, ямар нэг нөлөө үзүүлнэ
	var keys := ["", "p1_right", "p1_jump"]
	var ok_cards := []
	for id in Cards.pool() + Cards.specials():
		var slot: int = Cards.CARDS[id]["slot"]
		await reset(id, slot, Vector2(560, 500), Vector2(625, 500))
		var x_before: float = p1.global_position.x
		if keys[slot] != "":
			Input.action_press(keys[slot])
		Input.action_press("p1_special")
		await frames(3)
		Input.action_release("p1_special")
		var fired: bool = p1.slot_cd[slot] > 0.0
		var special_seen := false
		for i in 40:
			await physics_frame
			if p1._is_shelled() or p1._is_countering():
				special_seen = true
		Input.action_release("p1_special")
		if keys[slot] != "":
			Input.action_release(keys[slot])
		var moved: bool = absf(p1.global_position.x - x_before) > 30.0 or p1.global_position.y < 440.0
		if fired and (p2.damage > 30.0 or moved or special_seen):
			ok_cards.append(id)
		else:
			print("  ", id, " fired=", fired, " dmg=", p2.damage, " moved=", moved)
		await frames(40)
	check(ok_cards.size() == Cards.CARDS.size(), "every card's move fires and does something (%d / %d)" % [ok_cards.size(), Cards.CARDS.size()])

	# 15. Агаарт хажуугийн чадвар (комбо): үсрэх товчоо тавьсны дараа A/D + тусгай = хажуу суваг, агаарт нэг удаа.
	# W + тусгай нь дээш суваг хэвээр (холилдохгүй). Газар хүрэхэд сэргэнэ.
	await reset("snake", 1, Vector2(400, 500), Vector2(1000, 500))
	p1.set_slot(2, Cards.card("wolf"))
	p1.global_position = Vector2(400, -150)
	p1.velocity = Vector2.ZERO
	p1.grounded = false
	p1.jumps_left = 1
	await frames(2)
	Input.action_press("p1_right")
	await tap("p1_special")
	check(p1.attack_name == "special_side" and p1.slot_cd[1] > 0.0 and p1.air_side_used, "in the air A/D + special uses the side card (%s)" % p1.attack_name)
	Input.action_release("p1_right")
	for i in 60:
		await physics_frame
		if p1.attack_name == "":
			break
	p1.slot_cd[1] = 0.0
	await frames(2)
	Input.action_press("p1_right")
	await tap("p1_special")
	Input.action_release("p1_right")
	check(p1.attack_name != "special_side" and not p1.grounded, "side card only once per air time (no repeat while airborne)")
	# tap() товчийг тавиад frame хүлээдэггүй: дахин «шинээр дарах» болохын тулд хүлээнэ
	await frames(2)
	Input.action_press("p1_jump")
	await tap("p1_special")
	Input.action_release("p1_jump")
	check(p1.attack_name == "special_up", "W + special in the air is still the up card (%s)" % p1.attack_name)
	for i in 240:
		await physics_frame
		if p1.grounded:
			break
	check(p1.grounded and not p1.air_side_used, "landing restores the air side card")
	# Дунд суваг агаарт «Агаарт» sigil-гүй бол ажиллахгүй хэвээр
	p1.set_slot(0, Cards.card("turtle"))
	p1.global_position = Vector2(400, -150)
	p1.velocity = Vector2.ZERO
	p1.grounded = false
	p1.slot_cd = [0.0, 0.0, 0.0]
	await frames(2)
	await tap("p1_special")
	check(p1.attack_name != "special_neutral", "neutral card still needs «Агаарт» to work in the air")

	print("FAILS: %d" % fails)
	quit(fails)
