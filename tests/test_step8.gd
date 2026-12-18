extends SceneTree
## Сургалт (богино): бүх алхмыг бодит оролтоор (товч дарж) давж, эцсийн тулаан хүртэл хүрнэ.
## Эцсийн тулаанд самбар хөзрийн дэлгэцийг таглахгүй (2.3-ын алдаа).

const Game := preload("res://scripts/game.gd")
const Cards := preload("res://scripts/cards.gd")
const CardGrid := preload("res://scripts/card_grid.gd")
const TEST_SETTINGS := "user://test_cardbrawl.cfg"

var fails := 0
var main
var t
var p1
var p2


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## Товч дарах: физикийн frame-ээр барьж, мөн process frame-ийг хүлээнэ (сургалт товчийг _process-д уншдаг;
## ачаалалтай үед нэг process frame-д олон физик frame гүйж, дарах/суллах хоёулаа алгасагдах боломжтой байсан).
func tap(action: String, hold := 3) -> void:
	Input.action_press(action)
	await frames(hold)
	await process_frame
	await process_frame
	Input.action_release(action)
	await frames(2)
	await process_frame
	await process_frame


## Алхам солигдохыг хүлээнэ (амжилтын 1.3 секундын завсартай).
func wait_step(n: int, limit := 900) -> bool:
	for i in limit:
		if t.step >= n:
			return true
		await physics_frame
	return false


## Хүүхэлдэй газарт буугаад тогтворжтол хүлээнэ (бодит тоглогч ч ингэнэ).
func settle() -> void:
	for i in 180:
		if p2.state == 0 and p2.grounded and absf(p2.velocity.x) < 5.0 and p2.hitstop <= 0.0:
			return
		await physics_frame


func place(f, pos: Vector2, facing := 1) -> void:
	f.global_position = pos
	f.velocity = Vector2.ZERO
	f.facing = facing
	f.state = 0


func grid():
	for c in main.card_layer.get_children():
		if c is CardGrid:
			return c
	return null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Game.settings_path = TEST_SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	check(not Game.tutorial_done(), "fresh player has not done the tutorial")
	Game.mode = Game.Mode.TUTORIAL
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	t = main.tutorial
	p1 = main.fighters[0]
	p2 = main.fighters[1]
	check(t != null and t.step == 0, "tutorial starts at step 1")
	check(t.steps.size() <= 13 and not t.steps.any(func(st): return st["title"] in ["Хөдөлгөөн", "Доош буух"]), "tutorial is short, no movement drills (%d steps)" % t.steps.size())
	check(main.ai == null and p2.state == 4, "no AI, dummy hidden during intro")
	check(paused and t.grid != null and t.grid.locked, "tutorial opens with the card screen, like a real match")

	# 1. Хөзрүүд рүү заана, Enter
	var pointed := 0
	if t.steps[0]["box"].call().has_area():
		pointed += 1
	await tap("ui_accept")
	await tap("ui_accept")
	check(await wait_step(1), "card overview continues with Enter")

	# 2. Хөзрийн дэлгэрэнгүй: заасан хөзөр (Үнэг) дээр хулганаар дарахад дэлгэрэнгүй цонх нээгдэнэ
	var peek_box: Rect2 = t.steps[1]["box"].call()
	check(peek_box == t.grid._tile_rect(t.grid.order.find(t.PEEK_CARD)), "the peek step points exactly at the %s card" % t.PEEK_CARD)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.position = peek_box.get_center()
	mb.pressed = true
	t.grid._gui_input(mb)
	var mb_up := mb.duplicate()
	mb_up.pressed = false
	t.grid._gui_input(mb_up)
	check(t.grid.picks[0]["stage"] == "slot", "clicking the pointed card opens its details")
	check(await wait_step(2, 300), "opening the details completes the step")
	check(t.grid.picks[0]["stage"] == "card" and t.grid.locked, "details close and the screen locks for the next explanations")

	# 3–4. Сувгууд, унах хувь: сумаар заана, Enter
	for k in [2, 3]:
		if t.steps[k]["box"].call().has_area():
			pointed += 1
		await tap("ui_accept")
		await tap("ui_accept")
		await wait_step(k + 1)
	check(pointed == 3, "each explanation step points at a part of the card screen (%d / 3)" % pointed)
	check(t.steps.all(func(st): return st.get("text", "").length() < 110), "every tutorial text is short (one or two lines)")
	check(await wait_step(4), "intro continues with Enter")
	check(not t.grid.locked, "draft step unlocks the card screen")

	# 2. Хөзрөө сонгох: бодит товчоор Үнэг, Могой, Туулай + «Үргэлжлүүлэх»
	var gp: Dictionary = t.grid.picks[0]
	for k in 3:
		var id: String = ["fox", "snake", "rabbit"][k]
		while t.grid.order[gp["cursor"]] != id:
			await tap("p1_right")
		await tap("p1_heavy")
		while gp["slot"] != k:
			await tap("p1_right")
		await tap("p1_heavy")
	await tap("p1_heavy")
	check(await wait_step(5, 300), "three cards drafted")
	check(not paused and p1.slots.map(func(c): return c["id"]) == ["fox", "snake", "rabbit"], "drafted cards are equipped (%s)" % str(p1.slots.map(func(c): return c["id"])))

	# 4. Товчны заавар: доорх мөр рүү заана, Enter
	check(main.key_hints != null and main.key_hints.visible, "key hint bar is shown in battle")
	var kb: Rect2 = t.steps[t.step]["box"].call()
	check(kb.get_center().y > 650.0, "keys step points at the hint bar at the bottom")
	await tap("ui_accept")
	await tap("ui_accept")
	check(await wait_step(6), "keys explanation continues with Enter")

	# 5. Цохилт: K богино = хөнгөн ×2, K барих = хүнд ×1
	await frames(10)
	check(p2.visible and p2.state != 4, "dummy appears")
	for i in 2:
		await settle()
		place(p1, p2.global_position - Vector2(50, 0))
		await tap("p1_heavy", 2)
		await frames(25)
	await settle()
	place(p1, p2.global_position - Vector2(55, 0))
	await tap("p1_heavy", 30)
	await frames(45)
	check(await wait_step(7, 300), "2 light taps + 1 held heavy (%s)" % str(t.hits))

	# 6. Damage %: өндөр %-тай хүүхэлдэйг шиднэ
	check(p2.damage >= 60.0, "dummy damage raised for KO step")
	check(main.hud_labels[0].text.contains("Унагах"), "the pointed HUD «Унагах» label is shown (%s)" % main.hud_labels[0].text)
	await settle()
	p2.damage = 250.0
	place(p1, p2.global_position - Vector2(55, 0))
	await tap("p1_heavy", 30)
	check(await wait_step(8, 400), "knocking the dummy off stage")

	# 7. Хаалт: хүүхэлдэй довтолно
	await frames(70)
	await settle()
	place(p1, p2.global_position - Vector2(60, 0))
	Input.action_press("p1_shield")
	for i in 600:
		if t.step >= 9 or t.done_timer >= 0.0:
			break
		await physics_frame
	Input.action_release("p1_shield")
	check(await wait_step(9, 300), "blocking 3 attacks (%s)" % str(t.fx_counts))

	# 8. Таны 3 хөзөр нэг алхамд
	await settle()
	check(t._text().contains("Үнэг") and t._text().contains("Могой") and t._text().contains("Туулай"), "specials step lists the player's own cards")
	place(p1, p2.global_position - Vector2(60, 0))
	await tap("p1_special")
	await frames(40)
	await settle()
	place(p1, p2.global_position - Vector2(140, 0))
	Input.action_press("p1_right")
	await tap("p1_special")
	Input.action_release("p1_right")
	await frames(40)
	Input.action_press("p1_jump")
	await tap("p1_special")
	Input.action_release("p1_jump")
	check(await wait_step(10, 300), "all three own specials used (%s)" % str(t.specials_used.keys()))

	# 9. Сэргэлт: тайзны гадна шидэгдсэн эсэх, дараа нь буцна
	await frames(2)
	check(p1.global_position.x < main.MAIN_PLATFORM.position.x, "player launched off stage")
	Input.action_press("p1_right")
	await frames(4)
	await tap("p1_jump")
	await frames(16)
	await tap("p1_jump")
	await frames(16)
	Input.action_press("p1_jump")
	await tap("p1_special")
	Input.action_release("p1_jump")
	for i in 120:
		if p1.grounded:
			break
		await physics_frame
	Input.action_release("p1_right")
	check(await wait_step(11, 300), "recovering back to the stage (pos %s)" % str(p1.global_position))

	# 10. Хөзрийн үе: шинэ дэлгэц, солихгүй → «Үргэлжлүүлэх»
	await frames(5)
	var g = grid()
	check(paused and g != null, "card phase shows the card screen")
	while g.picks[0]["cursor"] != g.order.size():
		await tap("p1_right")
	await tap("p1_heavy")
	check(await wait_step(12, 400), "card phase confirmed with «Үргэлжлүүлэх»")

	# 11. Эцсийн тулаан: самбар хөзрийн дэлгэцийг таглахгүй
	await frames(5)
	check(main.ai != null and is_equal_approx(main.ai.difficulty, 0.4), "final fight against easy AI")
	check(p1.stocks == 2 and p2.stocks == 2 and not main.auto_respawn, "2 stocks each, real card phases")
	check(main.balance_enabled, "balance scale is on in the final fight")
	check(not t.panel_visible(), "no tutorial panel over the final fight")
	p2.invuln = 0.0
	p2.global_position = Vector2(-1000, 300)
	for i in 200:
		await physics_frame
		if grid() != null:
			break
	check(grid() != null and t._card_screen_open(), "KO in the final fight opens the card screen")
	check(not t.panel_visible(), "tutorial panel is hidden while the card screen is open")
	grid().confirm_local_now()
	for i in 240:
		await process_frame
		if grid() == null:
			break
	await frames(30)
	p2.stocks = 1
	p2._die()
	await frames(5)
	check(t.finished and main.game_over, "winning ends the tutorial")
	check(Game.tutorial_done(), "tutorial completion is saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	Game.mode = Game.Mode.VERSUS_AI
	print("FAILS: %d" % fails)
	quit(fails)
