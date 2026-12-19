extends SceneTree
## itch.io хуудасны зураг (тест биш): godot --path . -s tests/shot_store.gd --resolution 1280x720 -- <гаралтын хавтас>
## Цэс, хөзрийн дэлгэц, AI vs AI тулааны олон агшин (fight_NN.png) — сайныг нь гараар сонгоно.

const Game := preload("res://scripts/game.gd")
const Cards := preload("res://scripts/cards.gd")
const CardGrid := preload("res://scripts/card_grid.gd")
const Ai := preload("res://scripts/ai.gd")


func _initialize() -> void:
	_run.call_deferred()


func shot(path: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://"
	Game.settings_path = "user://shot_store.cfg"
	var menu = load("res://menu.tscn").instantiate()
	root.add_child(menu)
	for i in 20:
		await process_frame
	await shot(out + "/menu.png")
	menu.queue_free()
	await process_frame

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
	g.place(p, "falcon", 0)
	g.place(p, "bull", 1)
	g.place(p, "wolf", 2)
	p["cursor"] = 4
	await shot(out + "/cards.png")
	g.open_popup(p, "bear")
	await shot(out + "/cards_popup.png")
	p["stage"] = "card"
	g.place(p, "rabbit", 2)
	g._continue(p)
	g.picks[1]["ai_wait"] = 0.0
	for i in 10:
		await process_frame
	paused = false
	# Хоёр тал AI: тулааны агшингууд
	main.p1_ai = Ai.new("p1_", 4242)
	main.p1_ai.difficulty = 1.0
	main.ai.difficulty = 1.0
	var n := 0
	for i in 60 * 40:
		await physics_frame
		if paused:
			# Амь алдсаны хөзрийн үе: нэг зураг аваад AI-аар үргэлжлүүлнэ
			await shot(out + "/swap_%02d.png" % n)
			n += 1
			while paused:
				for c in main.card_layer.get_children():
					if c.has_method("recommend"):
						for q in c.picks:
							if not q["done"] and not q["ai"]:
								c.recommend(q)
								c._continue(q)
				await process_frame
		var a = main.fighters[0]
		var b = main.fighters[1]
		# Ойрхон, хоёулаа идэвхтэй үед л зураг авна (0.5 секунд тутам)
		if i % 30 == 0 and a.global_position.distance_to(b.global_position) < 260.0 and (a.state == 1 or b.state == 1 or b.state == 2 or a.state == 2):
			await shot(out + "/fight_%02d.png" % n)
			n += 1
		if main.game_over:
			await shot(out + "/gameover.png")
			break
	quit()
