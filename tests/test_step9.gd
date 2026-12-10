extends SceneTree
## Тохиргоо (товч солих, хадгалах, текстэд тусах) ба ялалтын анимаци.

const Game := preload("res://scripts/game.gd")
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
	swapped = Controls.set_key("p1_light", KEY_SPACE)
	check(Controls.key_of("p1_light") == KEY_SPACE and Controls.key_of("p1_jump") == KEY_J and swapped == "p1_jump",
		"rebinding to a used key swaps the two (%s)" % swapped)
	var ev := _key_event(KEY_SPACE)
	check(InputMap.event_is_action(ev, "p1_light") and not InputMap.event_is_action(ev, "p1_jump"), "InputMap follows the rebinding")
	check(InputMap.action_get_events("p1_jump").any(func(e): return e is InputEventJoypadButton), "controller binding is kept")

	# 2. Текстэд тусна
	check(Controls.fmt("{jump} + {special}") == "J + I", "fmt shows current keys (%s)" % Controls.fmt("{jump} + {special}"))
	check(Cards.slot_input(2) == "J + I", "card slot hint follows the rebinding")

	# 3. Хадгалах, ачаалах
	Controls.save_keys()
	Controls.set_key("p1_light", KEY_K)
	Controls.load_keys()
	check(Controls.key_of("p1_light") == KEY_SPACE and Controls.key_of("p1_jump") == KEY_J, "keys load back from the settings file")
	Controls.reset_keys()
	check(Controls.key_of("p1_jump") == KEY_W and Controls.key_of("p1_light") == KEY_J, "reset restores defaults")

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
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	print("FAILS: %d" % fails)
	quit(fails)
