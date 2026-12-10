extends SceneTree
## Сургалт: бүх алхмыг бодит оролтоор (товч дарж) давж, эцсийн тулаан хүртэл хүрнэ.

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


func tap(action: String, hold := 3) -> void:
	Input.action_press(action)
	await frames(hold)
	Input.action_release(action)
	await frames(2)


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
	check(main.ai == null and p2.state == 4, "no AI, dummy hidden during intro")
	check(paused and t.grid != null and t.grid.locked, "tutorial opens with the card screen, like a real match")

	# 1–2. Танилцуулга, «Хөзөр гэж юу вэ»: Enter (эхнийх нь текстийг бүтэн гаргана)
	await tap("ui_accept")
	await tap("ui_accept")
	check(await wait_step(1), "intro continues with Enter")
	await tap("ui_accept")
	await tap("ui_accept")
	check(await wait_step(2), "card basics explained")

	# 3–12. 10 хөзөр нэг нэгээр нь: курсор тухайн хөзөр дээр, тайлбар нь хөзрийн нэртэй
	var toured := 0
	for k in 10:
		var id: String = t.grid.order[t.grid.picks[0]["cursor"]]
		if t._text().contains(Cards.CARDS[id]["name"]) and t.steps[t.step]["title"].contains(Cards.CARDS[id]["name"]):
			toured += 1
		await tap("ui_accept")
		await tap("ui_accept")
		await wait_step(3 + k)
	check(toured == 10, "all 10 cards explained one by one with the cursor on them (%d)" % toured)
	check(t.step == 12 and not t.grid.locked, "draft step unlocks the card screen")

	# 13. Хөзрөө сонгох: бодит товчоор Үнэг, Могой, Туулай
	var gp: Dictionary = t.grid.picks[0]
	for id in ["fox", "snake", "rabbit"]:
		while t.grid.order[gp["cursor"]] != id:
			await tap("p1_right")
		await tap("p1_light")
		await tap("p1_light")
	check(await wait_step(13, 300), "three cards drafted")
	check(not paused and p1.slots.map(func(c): return c["id"]) == ["fox", "snake", "rabbit"], "drafted cards are equipped (%s)" % str(p1.slots.map(func(c): return c["id"])))

	# 2. Хөдөлгөөн: бодитоор алхана
	Input.action_press("p1_right")
	for i in 240:
		if p1.global_position.x >= 880.0:
			break
		await physics_frame
	Input.action_release("p1_right")
	Input.action_press("p1_left")
	for i in 300:
		if p1.global_position.x <= 400.0:
			break
		await physics_frame
	Input.action_release("p1_left")
	check(await wait_step(14), "walking to both markers completes movement")

	# 3. Үсрэлт: тавцны доор очоод 2 удаа үсэрнэ
	place(p1, Vector2(700, 500))
	await frames(10)
	Input.action_press("p1_right")
	await tap("p1_jump")
	await frames(14)
	await tap("p1_jump")
	for i in 60:
		if p1.global_position.x > 800.0:
			break
		await physics_frame
	Input.action_release("p1_right")
	check(await wait_step(15, 300), "double jump onto the side platform")

	# 4. Доош буух: S
	await tap("p1_down")
	check(await wait_step(16, 300), "drop through with S")

	# 5–6. Хөнгөн, хүнд цохилт
	await frames(10)
	check(p2.visible and p2.state != 4, "dummy appears")
	for i in 3:
		await settle()
		place(p1, p2.global_position - Vector2(50, 0))
		await tap("p1_light")
		await frames(25)
	check(await wait_step(17, 300), "3 light hits (%s)" % str(t.hits))
	for i in 2:
		await settle()
		place(p1, p2.global_position - Vector2(55, 0))
		await tap("p1_heavy")
		await frames(45)
	check(await wait_step(18, 300), "2 heavy hits (%s)" % str(t.hits))

	# 7. Damage %: өндөр %-тай хүүхэлдэйг шиднэ
	check(p2.damage >= 60.0, "dummy damage raised for KO step")
	await settle()
	p2.damage = 250.0
	place(p1, p2.global_position - Vector2(55, 0))
	await tap("p1_heavy")
	check(await wait_step(19, 400), "knocking the dummy off stage")

	# 8. Хаалт: хүүхэлдэй довтолно
	await frames(70)
	await settle()
	place(p1, p2.global_position - Vector2(60, 0))
	Input.action_press("p1_shield")
	for i in 600:
		if t.step >= 20 or t.done_timer >= 0.0:
			break
		await physics_frame
	Input.action_release("p1_shield")
	check(await wait_step(20, 300), "blocking 3 attacks (%s)" % str(t.fx_counts))

	# 21–23. Өөрийн хөзрийн тусгай нүүдлүүд
	await settle()
	place(p1, p2.global_position - Vector2(60, 0))
	check(t._text().contains("Үнэг"), "special step names the player's own card")
	await tap("p1_special")
	check(await wait_step(21, 300), "own neutral special (fox counter)")
	await frames(40)
	await settle()
	place(p1, p2.global_position - Vector2(140, 0))
	Input.action_press("p1_right")
	await tap("p1_special")
	Input.action_release("p1_right")
	check(await wait_step(22, 300), "own side special (snake)")
	await frames(30)
	Input.action_press("p1_jump")
	await tap("p1_special")
	Input.action_release("p1_jump")
	check(await wait_step(23, 300), "own up special (rabbit)")

	# 12. Цусны зардал: тайлбар
	await frames(5)
	var total := "%d%%" % int(p1.start_damage)
	check(t._text().contains(total), "blood cost text shows this deck's total (%s)" % total)
	check(not main.balance_enabled, "scale is disabled in early tutorial steps")
	await tap("ui_accept")
	await tap("ui_accept")
	check(await wait_step(24), "blood cost explanation continues")

	# 13. Сэргэлт: тайзны гадна шидэгдсэн эсэх, дараа нь буцна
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
	check(await wait_step(25, 300), "recovering back to the stage (pos %s)" % str(p1.global_position))

	# 14. Золиослол → хүчирхэгжсэн цохилт
	await settle()
	place(p1, p2.global_position - Vector2(50, 0))
	Input.action_press("p1_shield")
	await frames(3)
	Input.action_press("p1_special")
	for i in 150:
		if p1.empowered:
			break
		await physics_frame
	Input.action_release("p1_special")
	Input.action_release("p1_shield")
	await frames(3)
	check(p1.empowered, "sacrifice empowers the next attack")
	place(p1, p2.global_position - Vector2(50, 0))
	await tap("p1_light")
	check(await wait_step(26, 300), "empowered hit after sacrifice")

	# Хөзрийн үе: бүх хөзрийн дэлгэц
	await frames(5)
	check(paused and main.card_layer.get_children().any(func(c): return c is CardGrid), "card phase shows the all-cards screen")
	await tap("p1_light")
	await tap("p1_light")
	check(await wait_step(27, 400), "card phase confirmed with J")

	# 16. Жинлүүр: хүүхэлдэйг цохиж шагнал авна
	await frames(5)
	check(main.balance_enabled and p2.visible, "balance step enables the scale and shows the dummy")
	for i in 6:
		await settle()
		place(p1, p2.global_position - Vector2(55, 0))
		await tap("p1_heavy")
		await frames(40)
		if t.rewards >= 1:
			break
	check(t.rewards >= 1, "hitting the dummy until the scale tips gives a reward (rewards %d)" % t.rewards)
	check(await wait_step(28), "balance step completes")

	# 17. Эцсийн тулаан
	await frames(5)
	check(main.ai != null and is_equal_approx(main.ai.difficulty, 0.4), "final fight against easy AI")
	check(p1.stocks == 2 and p2.stocks == 2 and not main.auto_respawn, "2 stocks each, real card phases")
	p2.stocks = 1
	p2._die()
	await frames(5)
	check(t.finished and main.game_over, "winning ends the tutorial")
	check(Game.tutorial_done(), "tutorial completion is saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	Game.mode = Game.Mode.VERSUS_AI
	print("FAILS: %d" % fails)
	quit(fails)
