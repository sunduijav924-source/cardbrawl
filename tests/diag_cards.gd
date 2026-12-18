extends SceneTree
## Оношлогоо (тест биш): хөзөр бүрийн тусгай нүүдэл тайзны голд зогссон хүүхэлдэйг хэр damage-аар
## цохиж, хэдэн хувьтай үед унагадгийг хэмжинэ. Хөзрийн зардлыг харьцуулахад хэрэглэнэ.
##   godot --headless --fixed-fps 60 --path . -s tests/diag_cards.gd

const Game := preload("res://scripts/game.gd")
const Cards := preload("res://scripts/cards.gd")
const F := preload("res://scripts/fighter.gd")

## «-- slot=N» бол бүх хөзрийг N сувагт (0 дунд, 1 хажуу, 2 дээш) туршина, үгүй бол үндсэн сувагт.
var forced_slot := -1
var main
var p1
var p2


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func reset(card_id: String, slot: int, dmg: float) -> void:
	p1.set_slot(slot, Cards.card(card_id))
	for f in [p1, p2]:
		f.state = F.State.NORMAL
		f.velocity = Vector2.ZERO
		f.invuln = 0.0
		f.hitstop = 0.0
		f.attack_name = ""
		f.empowered = false
		f.slot_cd = [0.0, 0.0, 0.0]
		f.haste_time = 0.0
		f.slam_time = 0.0
		f.poison_time = 0.0
		f.hitstun_time = 0.0
		f.heavy_hold = -1.0
		f.attack_card = {}
		f.stocks = 99
		f.visible = true
	p1.damage = 0.0
	p2.damage = dmg
	p1.global_position = Vector2(560, 500)
	p2.global_position = Vector2(625, 500)
	p1.facing = 1
	p2.facing = -1
	await frames(8)


## Нэг удаа хэрэглэнэ: буцаах нь [өгсөн damage, унасан эсэх]
func use(id: String, dmg: float, hold: int) -> Array:
	var slot: int = Cards.CARDS[id]["slot"] if forced_slot < 0 else forced_slot
	await reset(id, slot, dmg)
	if OS.get_cmdline_user_args().has("trace"):
		for i in 12:
			await physics_frame
			print("   f%d p1 st=%d dmg=%.1f pos=%s  p2 st=%d dmg=%.1f pos=%s" % [i, p1.state, p1.damage, p1.global_position, p2.state, p2.damage, p2.global_position])
	var key: String = ["", "p1_right", "p1_jump"][slot]
	if key != "":
		Input.action_press(key)
	Input.action_press("p1_special")
	await frames(hold)
	Input.action_release("p1_special")
	if key != "":
		Input.action_release(key)
	if OS.get_cmdline_user_args().has("debug"):
		print("  ", id, " paused=", paused, " cd=", p1.slot_cd, " state=", p1.state, " attack=", p1.attack_name)
	var dealt := 0.0
	var start_stocks: int = p2.stocks
	for i in 150:
		await physics_frame
		if p2.stocks < start_stocks or p2.state == F.State.DEAD:
			return [dealt, true]
		dealt = maxf(dealt, p2.damage - dmg)
	return [dealt, false]


func _run() -> void:
	Game.mode = Game.Mode.TWO_PLAYER
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	for c in main.card_layer.get_children():
		if c.has_method("confirm_local_now"):
			c.confirm_local_now()
	for i in 60:
		await process_frame
		if not paused:
			break
	p1 = main.fighters[0]
	p2 = main.fighters[1]
	main.input_hooks[1] = func() -> int: return 0
	main.input_hooks[0] = null
	main.balance_enabled = false
	main.auto_respawn = true
	print("хөзөр        зардал  damage(0%%)  KO хувь (0..240, 20-оор)")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("slot="):
			forced_slot = int(a.substr(5))
	var ids: Array = Cards.pool() + Cards.specials()
	if OS.get_cmdline_user_args().has("trace"):
		ids = ["wolf"]
	for id in ids:
		var c: Dictionary = Cards.CARDS[id]
		var holds := [3]
		if Cards.MOVES[c["move"]].get("kind", "") == "charge":
			holds = [3, 62]
		for hold in holds:
			var r := await use(id, 0.0, hold)
			var ko := -1
			for pct in range(0, 260, 20):
				var k := await use(id, float(pct), hold)
				if k[1]:
					ko = pct
					break
			print("%-12s %3d s%d %s  dmg %5.1f   KO %s" % [id, c["cost"], forced_slot if forced_slot >= 0 else int(c["slot"]), "барьсан" if hold > 3 else "       ", r[0], str(ko) + "%" if ko >= 0 else "—"])
	quit()
