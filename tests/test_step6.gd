extends SceneTree
## Roguelike горим: run төлөв, шагнал, тулааны урсгал, AI-ын хүндийн түвшин.

const Game := preload("res://scripts/game.gd")
const Run := preload("res://scripts/run.gd")
const Cards := preload("res://scripts/cards.gd")
const Ai := preload("res://scripts/ai.gd")

var fails := 0
var advanced := false


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _make_main(run):
	Game.mode = Game.Mode.RUN
	Game.run = run
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	advanced = false
	main.run_advanced.connect(func(): advanced = true)
	return main


func _run() -> void:
	# 1. Run эхлэлт
	var r = Run.start(5)
	check(r.slots.size() == 3 and r.hand.size() == 3, "run starts with 3 slots + 3 hand cards")
	var ids: Array = (r.slots + r.hand).map(func(c): return c["id"])
	var uniq := {}
	for id in ids:
		uniq[id] = true
	check(uniq.size() == 6, "6 distinct cards")
	check(Run.start(5).slots.map(func(c): return c["id"]) == r.slots.map(func(c): return c["id"]), "same seed -> same starting deck")

	# 2. Шагналын сонголт
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var opts: Array = r.offer_rewards(rng)
	check(opts.size() == 4 and opts[3].get("upgrade", false), "reward: 3 cards + upgrade (%d options)" % opts.size())
	check(opts.slice(0, 3).all(func(o): return not ids.has(o["id"])), "reward cards are not owned yet")
	var card: Dictionary = opts[0]
	var old_id: String = r.slots[card["slot"]]["id"]
	r.take_reward(card)
	check(r.slots[card["slot"]]["id"] == card["id"], "reward card equipped in its slot")
	check(r.hand.any(func(c): return c["id"] == old_id), "replaced card returned to hand")
	var t: int = r.upgrade_target()
	var before: int = r.slots[t]["cost"]
	r.take_reward({"upgrade": true})
	check(r.slots[t]["cost"] == maxi(before - Run.UPGRADE_DISCOUNT, 0) and r.slots[t].get("upgrades") == 1, "upgrade lowers top cost %d -> %d" % [before, r.slots[t]["cost"]])

	# 3. Шатлал
	var r2 = Run.start(9)
	for i in Run.STAGES.size() - 1:
		r2.finish_fight(true)
	check(not r2.finished and r2.is_boss() and r2.stage == Run.STAGES.size() - 1, "last stage is the boss")
	r2.finish_fight(true)
	check(r2.finished and r2.won and r2.wins == Run.STAGES.size(), "beating the boss wins the run")
	var r3 = Run.start(9)
	r3.finish_fight(true)
	r3.finish_fight(false)
	check(r3.finished and not r3.won and r3.wins == 1, "losing ends the run")

	# 4. AI хүндийн түвшин: 0 бол хаалт хийхгүй, 1 бол үргэлж
	var shields := [0, 0]
	for d in 2:
		var main0 = _make_main(Run.start(3))
		await frames(2)
		var a: Ai = Ai.new("p2_", 4)
		a.difficulty = float(d)
		var me = main0.fighters[1]
		var opp = main0.fighters[0]
		me.global_position = Vector2(600, 500)
		opp.global_position = Vector2(540, 500)
		await frames(20)
		for k in 40:
			opp.state = 1
			if a.think(me, opp, main0.MAIN_PLATFORM, 0.016).has("shield"):
				shields[d] += 1
			opp.state = 0
			a.think(me, opp, main0.MAIN_PLATFORM, 0.016)
		main0.queue_free()
		await frames(2)
	check(shields[0] == 0 and shields[1] == 40, "AI difficulty 0 never shields, 1 always (%d / %d of 40)" % [shields[0], shields[1]])

	# 5. Тулаан: өрсөлдөгчийн тохиргоо
	var run_a = Run.start(11)
	var main = _make_main(run_a)
	await frames(5)
	check(main.fighters[0].slots.map(func(c): return c["id"]) == run_a.slots.map(func(c): return c["id"]), "P1 fights with the run's cards")
	check(main.fighters[1].stocks == Run.STAGES[0]["stocks"], "stage 1 opponent has %d stocks" % main.fighters[1].stocks)
	check(is_equal_approx(main.ai.difficulty, Run.STAGES[0]["difficulty"]), "stage 1 AI difficulty %.2f" % main.ai.difficulty)
	check(main.run_label != null and main.run_label.text.contains("1 / 6"), "HUD shows stage")

	# 6. Ялалт → шагнал дэлгэц → дараагийн шат
	main.fighters[0].damage = 77.0
	main.fighters[1].stocks = 1
	main.fighters[1]._die()
	await frames(150)
	check(run_a.stage == 1 and run_a.wins == 1, "win advances the run (stage %d)" % run_a.stage)
	var reward = null
	for c in main.card_layer.get_children():
		if "options" in c:
			reward = c
	check(reward != null and reward.options.size() >= 3, "reward screen opened")
	var hand_before: int = run_a.hand.size()
	var pick: Dictionary = reward.options[0]
	reward.choose(0)
	await frames(2)
	check(advanced, "next fight requested after reward")
	check(run_a.slots.any(func(c): return c["id"] == pick["id"]) or run_a.hand.size() == hand_before, "reward applied to run")
	main.queue_free()
	await frames(2)

	# 7. Босс: нэмэлт sigil
	var boss_run = Run.start(21)
	boss_run.stage = Run.STAGES.size() - 1
	var bm = _make_main(boss_run)
	await frames(5)
	check(bm.fighters[1].slots.all(func(c): return c.has("extra_sigil")), "boss cards have extra sigils")
	check(bm.fighters[1].stocks == Run.STAGES[5]["stocks"], "boss has %d stocks" % bm.fighters[1].stocks)

	# 8. Ялагдал → run дуусна
	bm.fighters[0].stocks = 1
	bm.fighters[0]._die()
	await frames(150)
	check(boss_run.finished and not boss_run.won, "losing a fight ends the run")
	check(bm.awaiting_exit, "waits for Enter to return to menu")
	bm.queue_free()
	Game.mode = Game.Mode.VERSUS_AI
	Game.run = null
	print("FAILS: %d" % fails)
	quit(fails)
