extends SceneTree
## Сургалт, туршилтын горимын дэлгэцийн зураг (тест биш): godot --path . -s tests/shot_tutorial.gd --resolution 1280x720 -- <хавтас>

const Game := preload("res://scripts/game.gd")


func _initialize() -> void:
	_run.call_deferred()


func shot(path: String) -> void:
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://"
	Game.settings_path = "user://shot_tutorial.cfg"
	Game.mode = Game.Mode.TUTORIAL
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	var t = main.tutorial
	t._go(0)
	t.reveal = 999.0
	await shot(out + "/tut_cards.png")
	t._go(1)
	t.reveal = 999.0
	await shot(out + "/tut_peek.png")
	t.grid.open_popup(t.grid.picks[0], t.PEEK_CARD)
	await shot(out + "/tut_peek_open.png")
	t._go(2)
	t.reveal = 999.0
	await shot(out + "/tut_slots.png")
	t._go(4)
	t.reveal = 999.0
	await shot(out + "/tut_draft.png")
	t.grid.recommend(t.grid.picks[0])
	t.grid._continue(t.grid.picks[0])
	for i in 120:
		await process_frame
		if t.grid == null or not is_instance_valid(t.grid):
			break
	t._go(7)
	t.reveal = 999.0
	await shot(out + "/tut_knock.png")
	main.queue_free()
	paused = false
	Game.mode = Game.Mode.TRAINING
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await physics_frame
	main.training.set_dummy(true)
	main.fighters[1].global_position = Vector2(1420, 300)
	main.fighters[1].velocity = Vector2.ZERO
	await shot(out + "/training.png")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.settings_path))
	quit()
