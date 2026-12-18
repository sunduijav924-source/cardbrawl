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


func _grid(main):
	for c in main.card_layer.get_children():
		if "picks" in c:
			return c
	return null


func _make_main(run):
	Game.mode = Game.Mode.RUN
	Game.run = run
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	advanced = false
	main.run_advanced.connect(func(): advanced = true)
	return main


func _run() -> void:
	# Хэрэглэгчийн жинхэнэ тохиргоог бохирдуулахгүй
	Game.settings_path = "user://test_step6.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.settings_path))
	# 1. Run эхлэлт
	var r = Run.start(5)
	check(r.slots.size() == 3 and r.hand.size() == 3, "run starts with 3 slots + 3 hand cards")
	var ids: Array = (r.slots + r.hand).map(func(c): return c["id"])
	var uniq := {}
	for id in ids:
		uniq[id] = true
	check(uniq.size() == 6, "6 distinct cards")
	check(ids.all(func(id): return not Cards.is_special(Cards.CARDS[id])), "starting deck has no special cards")
	check(Run.start(5).slots.map(func(c): return c["id"]) == r.slots.map(func(c): return c["id"]), "same seed -> same starting deck")

	# 2. Шагналын сонголт
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var opts: Array = r.offer_rewards(rng)
	check(opts.size() == 4 and opts[3].get("upgrade", false), "reward: 3 cards + upgrade (%d options)" % opts.size())
	check(opts.slice(0, 3).all(func(o): return not ids.has(o["id"])), "reward cards are not owned yet")
	var card: Dictionary = opts[0]
	check(Cards.is_special(card) and opts.slice(1, 3).all(func(o): return not Cards.is_special(o)),
		"one special card (%s) + normal cards offered" % card.get("name", ""))
	check(not Game.unlocked_specials().has(card["id"]), "special not unlocked before taking it")
	var old_id: String = r.slots[card["slot"]]["id"]
	r.take_reward(card)
	check(r.slots[card["slot"]]["id"] == card["id"], "reward card equipped in its slot")
	check(Game.unlocked_specials().has(card["id"]), "taking a special unlocks it for good (saved in the settings file)")
	var g = load("res://scripts/card_grid.gd").new()
	var tmp_rng := RandomNumberGenerator.new()
	g.start([], [], tmp_rng, -1, -1, true)
	check(g.order.has(card["id"]) and not g.order.has(Cards.specials().filter(func(id): return id != card["id"])[0]),
		"unlocked special appears in the card screen, locked ones don't")
	g.free()
	check(r.hand.any(func(c): return c["id"] == old_id), "replaced card returned to hand")
	var t: int = r.upgrade_target()
	var before: int = r.slots[t]["cost"]
	r.take_reward({"upgrade": true})
	check(r.slots[t]["cost"] == before and r.slots[t].get("upgrades") == 1, "upgrade keeps cost, marks card +")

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

	# 5б. Run-ы эхэнд: шинэ хөзрийн дэлгэц, зөвхөн run-ы 6 хөзрөөс 3 + төрх
	main._run_draft()
	await frames(2)
	var dg = _grid(main)
	check(dg != null and dg.hand_mode and dg.picks.size() == 1, "run draft opens the new card screen for the player only")
	var dp: Dictionary = dg.picks[0]
	var own: Array = (run_a.slots + run_a.hand).map(func(c): return c["id"])
	check(dg._ids(dp).size() == 6 and dg._ids(dp).all(func(id): return own.has(id)), "only the run's 6 cards are offered")
	var picked: Array = []
	for slot in 3:
		var id: String = dg._ids(dp).filter(func(x): return not picked.has(x) and dg._valid(dp, x, slot))[0]
		dg.place(dp, id, slot)
		picked.append(id)
	dp["skin"] = 4
	dg._continue(dp)
	await frames(5)
	var f1 = main.fighters[0]
	check(run_a.drafted and f1.slots.map(func(c): return c["id"]) == picked and f1.hand.size() == 3 \
		and f1.hand.all(func(c): return not picked.has(c["id"])), "3 picked cards in slots, the other 3 in hand (%s)" % str(picked))
	check(run_a.skin == 4 and f1.skin == 4 and main.fighters[1].skin != 4, "chosen skin kept by the run, opponent differs")
	check(run_a.slots.map(func(c): return c["id"]) == picked, "run remembers the drafted slots")

	# 5в. Амь алдахад: гарын хөзөр + шинэ 1, солигдсон нь гарт буцна
	var kg = main.new_picker()
	main.card_layer.add_child(kg)
	kg.start(main.fighters, [f1], main.rng, 1, -1)
	var kp: Dictionary = kg.picks[0]
	var hand_ids: Array = f1.hand.map(func(c): return c["id"])
	check(kg._ids(kp).size() == 4 and kp["fresh"] != "" and not hand_ids.has(kp["fresh"]) and not picked.has(kp["fresh"]),
		"loser chooses from hand + one new card (%s)" % str(kg._ids(kp)))
	var swap_in := ""
	var swap_slot := -1
	for id in hand_ids:
		for slot in 3:
			if swap_in == "" and kg._valid(kp, id, slot):
				swap_in = id
				swap_slot = slot
	var out_id: String = f1.slots[swap_slot]["id"]
	kg.place(kp, swap_in, swap_slot)
	kg._continue(kp)
	for i in 120:
		await process_frame
		if _grid(main) == null:
			break
	check(f1.slots[swap_slot]["id"] == swap_in and f1.hand.any(func(c): return c["id"] == out_id) \
		and not f1.hand.any(func(c): return c["id"] == swap_in), "hand card swapped in, old card back to hand")
	check(main.fighters[1].hand.size() >= 3, "opponent keeps its own hand")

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

	# 7. Босс: нэг онцгой хөзөр
	var boss_run = Run.start(21)
	boss_run.stage = Run.STAGES.size() - 1
	var bm = _make_main(boss_run)
	await frames(5)
	check(bm.fighters[1].slots.all(func(c): return Cards.sigils(c).size() == 1), "boss cards keep one sigil each")
	check(bm.fighters[1].slots.any(func(c): return Cards.is_special(c)),
		"boss carries a special card")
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
