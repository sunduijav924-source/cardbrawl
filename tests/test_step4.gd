extends SceneTree

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(30)
	var p1 = main.fighters[0]
	var p2 = main.fighters[1]
	check(main.ai != null, "AI created for P2")
	# p1 унахгүй: хөзрийн үе нээгдэж тоглоом pause болвол physics зогсдог тул энийг саржуулна
	p1.invuln = 1e9

	# 1. AI тулаанд орж, довтолдог
	var attacks := 0
	var was_attack := false
	var shields := 0
	for i in 120:
		await physics_frame
		var now: bool = p2.state == 1
		if now and not was_attack:
			attacks += 1
		was_attack = now
		if p2.state == 3:
			shields += 1
		if p1.state == 0 and p1.global_position.x > 0:
			pass
	check(attacks >= 1, "AI attacks within 2s (%d attacks)" % attacks)
	check(p1.damage > 0.0 or p2.damage > 0.0, "fight happened")

	# 2. Тайзнаас гарвал буцаж ордог
	p2.invuln = 0.0
	# AI тайзнаас гадуур довтолдоггүй. Зөөхөөс өмнө довтолгоо дуусахыг хүлээнэ.
	main.ai.cooldown = 99.0
	for i in 120:
		if p2.state == 0:
			break
		await physics_frame
	await frames(4) # барьсан цохилтын товч суллагдтал
	for i in 120:
		if p2.state == 0:
			break
		await physics_frame
	p2.global_position = Vector2(230, 450)
	p2.velocity = Vector2.ZERO
	p2.jumps_left = 2
	# Зөөхөөс өмнө агаарт дээш нүүдэл ашигласан байж болох тул тэглэнэ (тест санамсаргүй унахгүйн тулд)
	p2.air_up_used = false
	p2.state = 0
	p2.slot_cd = [0.0, 0.0, 0.0]
	p2.heavy_hold = -1.0
	var back := false
	for i in 300:
		await physics_frame
		if p2.is_on_floor() and p2.global_position.x > 290 and p2.global_position.x < 990:
			back = true
			break
	check(back, "AI recovers onto the stage from off-stage (p2 st=%d pos=(%d,%d) paused=%s picker=%d)" % [p2.state, p2.global_position.x, p2.global_position.y, paused, main.card_layer.get_child_count()])

	# 2b. Тайзны доор (ирмэгийн дотор тал) орвол эхлээд гадна гарч буцна; доороос «телепорт»-оор гарахгүй
	var plat: Rect2 = main.MAIN_PLATFORM
	p2.global_position = Vector2(plat.position.x + 50.0, plat.end.y + 50.0)
	p2.velocity = Vector2.ZERO
	p2.jumps_left = 2
	p2.air_up_used = false
	p2.state = 0
	p2.heavy_hold = -1.0
	p2.slot_cd = [0.0, 0.0, 0.0]
	var prev_pos: Vector2 = p2.global_position
	var jump_max := 0.0
	var went_outside := false
	var recovered := false
	for i in 300:
		await physics_frame
		if p2.state == 4:
			break
		# Тайзны доор (ирмэгийн дотор тал, гадаргаас доош) байсан frame-ээс шууд үсрэн шилжих эсэх
		var was_under: bool = prev_pos.x > plat.position.x and prev_pos.x < plat.end.x \
			and prev_pos.y + 32.0 > plat.position.y
		if was_under:
			jump_max = maxf(jump_max, p2.global_position.distance_to(prev_pos))
		prev_pos = p2.global_position
		if p2.global_position.x < plat.position.x:
			went_outside = true
		if p2.is_on_floor() and p2.global_position.y < plat.position.y:
			recovered = true
			break
	check(jump_max < 30.0, "no teleport up through the stage from under it (largest step %.0f px)" % jump_max)
	check(not recovered or went_outside, "AI under the stage goes out past the edge before climbing back (recovered %s)" % recovered)


	# 2c. Ирмэг барих байхгүй: ирмэгийн хажууд, гадаргаас доор байгаа хүн тайзан дээр автоматаар гарахгүй, унана
	main.ai.cooldown = 99.0
	var hook_saved = main.input_hooks[1]
	main.input_hooks[1] = func() -> int: return 0
	p2.global_position = Vector2(plat.position.x - 20.0, plat.position.y + 30.0)
	p2.velocity = Vector2(120, -200)
	p2.state = 0
	p2.grounded = false
	var prev2: Vector2 = p2.global_position
	var step_max := 0.0
	var on_stage := false
	for i in 60:
		await physics_frame
		step_max = maxf(step_max, p2.global_position.distance_to(prev2))
		prev2 = p2.global_position
		if p2.grounded and p2.global_position.y < plat.position.y:
			on_stage = true
	check(not on_stage and p2.global_position.y > plat.position.y, "no ledge snap: fighter below the edge is not lifted onto the stage (pos %s)" % str(p2.global_position))
	check(step_max < 20.0, "no single-frame teleport near the edge (largest step %.0f px)" % step_max)
	main.input_hooks[1] = hook_saved

	# 3. Үсрэлтгүй унаж байвал дээш тусгай нүүдэл сонгоно
	p2.global_position = Vector2(230, 450)
	p2.velocity = Vector2(0, 300)
	p2.jumps_left = 0
	p2.state = 0
	var w: Array = main.ai.think(p2, p1, main.MAIN_PLATFORM, 0.016)
	check(w.has("jump") and w.has("special"), "no jumps left: AI picks up special (%s)" % str(w))

	print("FAILS: %d" % fails)
	quit(fails)
