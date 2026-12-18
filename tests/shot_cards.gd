extends SceneTree
## Хөзрийн дэлгэцийн зураг авах (тест биш): godot --path . -s tests/shot_cards.gd --resolution 1280x720 -- <гаралтын хавтас>

const Game := preload("res://scripts/game.gd")
const CardGrid := preload("res://scripts/card_grid.gd")


func _initialize() -> void:
	_run.call_deferred()


func shot(path: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://"
	Game.mode = Game.Mode.VERSUS_AI
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	paused = true
	var g := CardGrid.new()
	main.card_layer.add_child(g)
	g.start(main.fighters, [], main.rng, 1, -1, true)
	g.picks[1]["ai_wait"] = 999.0
	var p: Dictionary = g.picks[0]
	g.place(p, "wolf", 2)
	g.place(p, "snake", 1)
	p["cursor"] = 3
	p["skin"] = 2
	await shot(out + "/cards_draft.png")
	g.open_popup(p, "bear")
	await shot(out + "/cards_popup.png")
	p["stage"] = "card"
	g.place(p, "fox", 0)
	await shot(out + "/cards_ready.png")
	g._continue(p)
	g.picks[1]["ai_wait"] = 0.0
	for i in 10:
		await process_frame
	paused = false
	for i in 60:
		await process_frame
	await shot(out + "/fight_start.png")
	# Тусгай нүүдэл: хөзрийн нэр, HUD-ийн cooldown
	var f0 = main.fighters[0]
	f0.global_position = Vector2(560, 480)
	f0.state = 0
	f0._try_special(true)
	f0.slot_cd[1] = 1.7
	for i in 12:
		await physics_frame
	await shot(out + "/fight_skill.png")
	main.fighters[1].invuln = 0.0
	main.fighters[1].global_position = Vector2(-1000, 300)
	for i in 120:
		await physics_frame
	await shot(out + "/cards_ko.png")
	main.queue_free()
	paused = false
	# Сургалт: хөзрийн дэлгэц дээрх самбар, онцгой хөзөр нээгдсэн үеийн pop-up
	Game.settings_path = "user://shot_cards.cfg"
	Game.unlock_special("griffin")
	Game.mode = Game.Mode.TUTORIAL
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	main.tutorial._go(1)
	await shot(out + "/tutorial_draft.png")
	var tg = main.tutorial.grid
	tg.open_popup(tg.picks[0], "griffin")
	await shot(out + "/popup_special.png")
	main.queue_free()
	paused = false
	# Roguelike: амь алдах үеийн дэлгэц (гарын хөзөр + ★ ШИНЭ)
	Game.mode = Game.Mode.RUN
	Game.run = load("res://scripts/run.gd").start(11)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	paused = true
	var kg = main.new_picker()
	main.card_layer.add_child(kg)
	kg.start(main.fighters, [main.fighters[0]], main.rng, 1, -1)
	kg.picks[1]["ai_wait"] = 999.0
	await shot(out + "/run_ko.png")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.settings_path))
	quit()
