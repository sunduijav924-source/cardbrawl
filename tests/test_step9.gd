extends SceneTree
## Тохиргоо (товч солих, хадгалах, текстэд тусах) ба ялалтын анимаци.

const Game := preload("res://scripts/game.gd")
const CardGridScript := preload("res://scripts/card_grid.gd")
const Controls := preload("res://scripts/controls.gd")
const Settings := preload("res://scripts/settings.gd")
const Cards := preload("res://scripts/cards.gd")
const TEST_SETTINGS := "user://test_settings.cfg"

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	_run.call_deferred()


func _key_event(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


func _run() -> void:
	Game.settings_path = TEST_SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	Controls.setup()
	Controls.reset_keys()
	check(Controls.key_of("p1_jump") == KEY_W, "default jump is W")

	# 1. Товч солих, давхцвал солилцоно
	var swapped := Controls.set_key("p1_jump", KEY_SPACE)
	check(Controls.key_of("p1_jump") == KEY_SPACE and swapped == "", "jump rebound to Space")
	swapped = Controls.set_key("p1_heavy", KEY_SPACE)
	check(Controls.key_of("p1_heavy") == KEY_SPACE and Controls.key_of("p1_jump") == KEY_K and swapped == "p1_jump",
		"rebinding to a used key swaps the two (%s)" % swapped)
	var ev := _key_event(KEY_SPACE)
	check(InputMap.event_is_action(ev, "p1_heavy") and not InputMap.event_is_action(ev, "p1_jump"), "InputMap follows the rebinding")
	check(InputMap.action_get_events("p1_jump").any(func(e): return e is InputEventJoypadButton), "controller binding is kept")

	# 2. Текстэд тусна
	check(Controls.fmt("{jump} + {special}") == "K + I", "fmt shows current keys (%s)" % Controls.fmt("{jump} + {special}"))
	check(Cards.slot_input(2) == "K + I", "card slot hint follows the rebinding")

	# 3. Хадгалах, ачаалах
	Controls.save_keys()
	Controls.set_key("p1_heavy", KEY_L)
	Controls.load_keys()
	check(Controls.key_of("p1_heavy") == KEY_SPACE and Controls.key_of("p1_jump") == KEY_K, "keys load back from the settings file")
	Controls.reset_keys()
	check(Controls.key_of("p1_jump") == KEY_W and Controls.key_of("p1_heavy") == KEY_K, "reset restores defaults")

	# 4. Тохиргооны дэлгэц: товч сонгоод шинэ товч дарна
	var panel := Settings.new()
	root.add_child(panel)
	panel.setup()
	await frames(2)
	panel.buttons["p2_heavy"].pressed.emit()
	check(panel.waiting == "p2_heavy", "pressing a key cell waits for a key")
	Input.parse_input_event(_key_event(KEY_H))
	await frames(2)
	check(panel.waiting == "" and Controls.key_of("p2_heavy") == KEY_H, "next key press is assigned (%s)" % Controls.key_name("p2_heavy"))
	check(panel.buttons["p2_heavy"].text == Controls.key_name("p2_heavy"), "cell shows the new key")
	panel.buttons["p2_heavy"].pressed.emit()
	Input.parse_input_event(_key_event(KEY_ESCAPE))
	await frames(2)
	check(Controls.key_of("p2_heavy") == KEY_H, "Esc cancels without changing")
	panel.queue_free()
	Controls.reset_keys()

	# 5. Ялалтын анимаци
	Game.mode = Game.Mode.VERSUS_AI
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	var p1 = main.fighters[0]
	var p2 = main.fighters[1]
	# KO (сүүлийн амь биш): голд оноо гарна
	p2._die()
	await frames(2)
	check(main.score_overlay.visible and main.score_overlay.stocks == [3, 2] and main.score_overlay.lost == 1,
		"KO shows the score in the center (%s)" % str(main.score_overlay.stocks))
	main.card_phase_due = false
	main.respawn_timer = 0
	p2.respawn(main.SPAWNS[1])
	var t_end := Time.get_ticks_msec() + 2500
	while main.score_overlay.visible and Time.get_ticks_msec() < t_end:
		await process_frame
	check(not main.score_overlay.visible, "score hides after a moment")
	p2.stocks = 1
	p2._die()
	for i in 10:
		await physics_frame
	check(main.game_over and p1.celebrating and not p2.celebrating, "winner celebrates")
	check(not main.score_overlay.visible, "final KO shows the victory, not the score")
	check(Engine.time_scale < 1.0, "final KO plays in slow motion")
	check(main.msg_label.text.contains("P1"), "victory text names the winner")
	check(main.effects.focus_zoom > 1.0, "camera zooms toward the winner")
	var started := Time.get_ticks_msec()
	while Engine.time_scale < 1.0 and Time.get_ticks_msec() - started < 3000:
		await process_frame
	check(is_equal_approx(Engine.time_scale, 1.0), "slow motion ends")
	check(main._local_input(0) == 0, "no input after the match ends")
	main.queue_free()
	await process_frame

	# Товчны заавар: H товчоор нууж/харуулна, сонголт хадгалагдана
	Game.mode = Game.Mode.VERSUS_AI
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	check(main.key_hints.visible, "key hint bar shown by default")
	var hk := InputEventKey.new()
	hk.physical_keycode = KEY_H
	hk.pressed = true
	main._unhandled_input(hk)
	check(not main.key_hints.visible and not Game.key_hints_on(), "H hides the hints and remembers it")
	main._unhandled_input(hk)
	check(main.key_hints.visible and Game.key_hints_on(), "H shows them again")
	main.queue_free()
	await process_frame

	# Бэлтгэл: цэснээс «AI хөдөлгөөнгүй» сонговол P2 эхнээсээ хүүхэлдэй
	Game.mode = Game.Mode.TRAINING
	Game.training_dummy = true
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	check(main.training.dummy and main._local_input(1) == 0, "training: the still-AI option makes P2 a dummy from the start")
	main.queue_free()
	await process_frame
	Game.training_dummy = false

	# 2 тоглогч (нэг компьютер): AI байхгүй, хоёр тал хүн хөзрөө сонгоно, амь RULES-ээс
	Game.mode = Game.Mode.TWO_PLAYER
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	check(main.ai == null and main.fighters.all(func(f): return f.stocks == Game.RULES[Game.Mode.TWO_PLAYER]["stocks"]), "two players: no AI, stocks from the shared rules")
	var g2 = CardGridScript.new()
	main.card_layer.add_child(g2)
	g2.start(main.fighters, [], main.rng, -1, -1, true)
	check(g2.picks.all(func(pk): return not pk["ai"] and not pk["remote"]), "two players: both pick their own cards")
	check(g2.active()["fighter"] == main.fighters[0], "two players: P1 picks first")
	g2._finish(g2.picks[0], g2._timeout_choice(g2.picks[0]))
	check(g2.active()["fighter"] == main.fighters[1], "two players: then P2 picks")
	# «← Цэс»: хулганаар дарахад цэс рүү буцах хүсэлт
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = g2.MENU_RECT.get_center()
	g2._gui_input(mb)
	check(g2.menu_requested, "card screen: «← Цэс» returns to the main menu")
	g2.queue_free()
	main.queue_free()
	await process_frame

	# Бэлтгэл (туршилтын горим): хязгааргүй амь, хялбар AI, хүүхэлдэй, хувь тэглэх, cooldown унтраах, бүх онцгой хөзөр
	Game.mode = Game.Mode.TRAINING
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tr = main.training
	check(tr != null and main.fighters.all(func(f): return f.stocks == 99) and not main.auto_respawn, "training: endless stocks, KO opens the card screen")
	check(main.ai != null and main.ai.difficulty < 0.5, "training: easy AI (%.2f)" % main.ai.difficulty)
	var key := func(code):
		var kev := InputEventKey.new()
		kev.physical_keycode = code
		kev.pressed = true
		tr._unhandled_input(kev)
	key.call(KEY_1)
	check(tr.dummy and main._local_input(1) == 0, "1 turns the opponent into a still dummy")
	main.fighters[1].damage = 120.0
	key.call(KEY_2)
	check(is_equal_approx(main.fighters[1].damage, main.fighters[1].start_damage), "2 resets damage")
	key.call(KEY_3)
	main.fighters[0].slot_cd = [3.0, 3.0, 3.0]
	await process_frame
	check(tr.no_cooldown and main.fighters[0].slot_cd == [0.0, 0.0, 0.0], "3 turns cooldowns off")
	var hk2 := InputEventKey.new()
	hk2.physical_keycode = KEY_H
	hk2.pressed = true
	main._unhandled_input(hk2)
	check(not main.key_hints.visible and not tr.hints_visible(), "training: H hides the training key bar too")
	main._unhandled_input(hk2)
	check(main.key_hints.visible and tr.hints_visible(), "training: H shows it again")
	var tg = load("res://scripts/card_grid.gd").new()
	tg.start(main.fighters, [], main.rng, 1, -1, true)
	check(Cards.specials().all(func(id): return tg.order.has(id)), "all special cards are available in training")
	tg.free()
	# Тулааны өмнөх сонголтыг дуусгаад P1-ийг унагана: хөзрийн цэс нээгдэнэ, бүх хөзөр 2 мөрөнд, товчнуудтай давхцахгүй
	var find_grid := func():
		for c in main.card_layer.get_children():
			if c is CardGridScript and not c.is_queued_for_deletion():
				return c
		return null
	var dg = find_grid.call()
	if dg != null:
		dg.confirm_local_now()
	for i in 120:
		await process_frame
		if not paused:
			break
	var f0 = main.fighters[0]
	var f1 = main.fighters[1]
	f1.damage = 87.0
	f0.invuln = 0.0
	f0.global_position = Vector2(-1000, 300)
	var kg = null
	for i in 240:
		await physics_frame
		kg = find_grid.call()
		if kg != null:
			break
	check(kg != null and paused, "training: falling opens the card swap screen")
	if kg != null:
		var n: int = kg._ids(kg.active()).size()
		var rects: Array = range(n).map(func(i): return kg._tile_rect(i))
		check(n >= 15 and rects.all(func(r): return r.position.y < kg.GRID_Y + 2 * kg.TILE.y), "training: all %d cards fit in 2 rows" % n)
		check(rects.all(func(r): return r.end.x < kg.RECOMMEND_RECT.position.x and r.position.x > 0), "training: cards do not overlap the buttons")
		kg.confirm_local_now()
		for i in 120:
			await process_frame
			if not paused:
				break
		check(not paused and f0.state != 4 and f0.stocks == 98, "training: after the card screen the fighter respawns")
		check(is_equal_approx(f0.damage, f0.start_damage) and is_equal_approx(f1.damage, f1.start_damage),
			"after a KO both sides restart from their card totals (P1 %.0f/%d, survivor P2 %.0f/%d)" % [f0.damage, f0.start_damage, f1.damage, f1.start_damage])
		f1.damage = 70.0
		main.new_round([])
		check(is_equal_approx(f1.damage, 70.0), "a new round with nobody fallen changes nothing (%.0f)" % f1.damage)
	main.queue_free()
	Game.mode = Game.Mode.VERSUS_AI
	await process_frame

	# Цэс: Тоглох, Онлайн, Удирдлага, Тохиргоо, Гарах; нэр асуух; Тоглох, Онлайн дэд хуудсууд; аяллын хадгалалт
	var menu = load("res://menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var labels := func(): return menu.buttons.get_children().filter(func(c): return c is Button).map(func(b): return b.text)
	check(labels.call() == ["Тоглох", "Онлайн", "Удирдлага", "Тохиргоо", "Гарах"], "main menu: %s" % str(labels.call()))
	menu._show_page("online")
	await process_frame
	check(labels.call() == ["Тоглоом үүсгэх", "Нэгдэх", "Буцах"], "online page: %s" % str(labels.call()))
	menu._show_page("main")
	check(Game.player_name() == "", "no name yet")
	menu._on_start()
	await process_frame
	check(menu.page == "name" and menu.name_edit != null, "Тоглох asks for the player's name first")
	menu._submit_name()
	check(menu.page == "name", "empty name is not accepted")
	menu.name_edit.text = "  Бат-Эрдэнэ  "
	Game.set_tutorial_done()
	menu._submit_name()
	await process_frame
	check(Game.player_name() == "Бат-Эрдэнэ", "name is trimmed and saved (%s)" % Game.player_name())
	check(not labels.call().has("Нэр солих"), "play page no longer has «Нэр солих» (moved to settings)")
	var sp = Settings.new()
	root.add_child(sp)
	sp.setup()
	check(sp.name_edit.text == "Бат-Эрдэнэ", "settings shows the current name")
	sp.name_edit.text = "   "
	sp.save_name()
	check(Game.player_name() == "Бат-Эрдэнэ", "settings: empty name is not saved")
	sp.name_edit.text = " Сараа "
	sp.save_name()
	check(Game.player_name() == "Сараа", "settings: name change is saved (%s)" % Game.player_name())
	sp.free()
	Game.set_player_name("Бат-Эрдэнэ")
	check(menu.page == "play" and labels.call()[0].begins_with("Аялал") and labels.call().has("Нэг удаагын тулаан") \
		and labels.call().has("Бэлтгэл") and labels.call().has("Сургалт") and labels.call().any(func(t): return t.begins_with("2 тоглогч")),
		"play page uses the new names: %s" % str(labels.call()))
	menu._show_page("training")
	await process_frame
	check(labels.call() == ["AI хөдөлгөөнтэй (хялбар)", "AI хөдөлгөөнгүй (хүүхэлдэй)", "Буцах"], "training page: moving or still AI (%s)" % str(labels.call()))
	var esc_tr := InputEventAction.new()
	esc_tr.action = "ui_cancel"
	esc_tr.pressed = true
	menu._unhandled_input(esc_tr)
	await process_frame
	check(menu.page == "play", "Esc on the training page goes back to the play page")
	check(not labels.call().any(func(t): return t.contains("Roguelike") or t.contains("AI-тай") or t.contains("Туршилт")), "old names are gone")
	check(menu.buttons.get_child(0).text.contains("Бат-Эрдэнэ"), "play page shows the player's name")
	# Аялал: хадгалаад үргэлжлүүлнэ
	var Run := load("res://scripts/run.gd")
	var jr = Run.start(77)
	jr.stage = 2
	jr.wins = 2
	jr.drafted = true
	Game.save_journey(jr)
	menu._show_page("play")
	await process_frame
	check(labels.call()[0].begins_with("Аялал үргэлжлүүлэх") and labels.call()[1] == "Шинэ аялал", "a saved journey offers to continue: %s" % str(labels.call()))
	var back = Run.from_dict(Game.journey_save())
	check(back.stage == 2 and back.wins == 2 and back.drafted and back.seed_value == 77 \
		and back.slots.map(func(c): return c["id"]) == jr.slots.map(func(c): return c["id"])
		and back.hand.size() == 3, "journey round-trips through the settings file")
	Game.record_journey(false, 3)
	Game.record_journey(true, 6)
	Game.clear_journey_save()
	var st := Game.journey_stats()
	check(st["runs"] == 2 and st["wins"] == 1 and st["best"] == 6 and st["history"].size() == 2 and st["history"][0]["won"], "journey history: %s" % str(st))
	check(Game.journey_save().is_empty(), "finished journey clears the save")
	for k in 6:
		Game.record_journey(false, 1)
	check(Game.journey_stats()["history"].size() == Game.HISTORY_MAX, "history keeps the last %d journeys" % Game.HISTORY_MAX)
	menu._show_page("play")
	await process_frame
	check(menu.buttons.get_children().any(func(c): return c is Label and c.text.contains("хамгийн алс 6")), "play page shows the journey summary")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	menu._unhandled_input(esc)
	check(menu.page == "main", "Esc goes back to the main page")
	menu.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	print("FAILS: %d" % fails)
	quit(fails)
