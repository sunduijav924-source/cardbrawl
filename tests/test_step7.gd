extends SceneTree
## Онлайн (rollback): төлөв хадгалах/сэргээх, хоёр онлайн тоглолт хиймэл саатал, алдагдалтай
## үед ижил төлөвтэй үлдэх, мөн сааталгүй тоглолттой яг таарах.

const Game := preload("res://scripts/game.gd")
const CardGrid := preload("res://scripts/card_grid.gd")
const NetSession := preload("res://scripts/net_session.gd")
const Transport := preload("res://scripts/net_transport.gd")

const SEED := 4242
const TARGET_FRAMES := 900

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


## Тоглогч бүрийн скриптлэгдсэн оролт: 6 frame тутам өөрчлөгдөнө.
static func scripted(side: int, n: int) -> int:
	var bits: int = hash([side, n / 6, 77]) & 0xFF
	if bits & 3 == 3:
		bits &= ~1
	return bits


## Main бүрийг тусдаа physics орон зайд (World2D) байрлуулна: хоорондоо мөргөлдөхгүй.
func _view() -> SubViewport:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)
	return vp


## Сүлжээгүй main, гараар tick хийнэ (seed-ийг онлайнтай адил болгохын тулд ONLINE-аар үүсгээд net-ийг салгана).
func _offline_main():
	var pair: Array = Transport.Loopback.pair(0, 0, 0.0, 1)
	Game.mode = Game.Mode.ONLINE
	Game.net = {"transport": pair[0], "side": 0, "seed": SEED}
	var m = load("res://main.tscn").instantiate()
	_view().add_child(m)
	m.net = null
	m.set_physics_process(false)
	return m


## Онлайн тоглолтын адил: хөзрийн үед хоёр тал анхны сонголтоо (курсор 0) батална.
func _auto_events(m) -> bool:
	if m.game_over_due:
		return false
	if m.card_phase_due:
		m.card_phase_due = false
		var losers: Array = m.fighters.filter(func(o): return o.state == 4)
		# Онлайн тоглолт шиг бүх хөзрийн сонголт: хоёр тал курсорын анхны сонголтоо батална
		var picker := CardGrid.new()
		m.card_layer.add_child(picker)
		picker.start(m.fighters, losers, m.rng, -1, -1)
		picker.confirm_local_now()
		for pk in picker.picks:
			CardGrid.apply_choice(pk["fighter"], pk["choice"], false)
		picker.free()
		for o in losers:
			o.respawn(m.SPAWNS[o.player_id - 1] + Vector2(0, -120))
	return true


func _input_at(side: int, n: int) -> int:
	return scripted(side, n) if n >= NetSession.INPUT_DELAY else 0


func _run() -> void:
	# 0. Өрөөний код: IP + порт ↔ код (интернэтээр найздаа илгээх)
	var Lobby := load("res://scripts/lobby.gd")
	var round_trip := true
	for case in [["203.91.114.7", 7777], ["192.168.1.25", 7777], ["100.101.12.3", 7777], ["8.8.8.8", 40123], ["255.0.255.1", 1]]:
		var code: String = Lobby.encode_code(case[0], case[1])
		var back: Array = Lobby.decode_code(code.to_lower())
		if back != case:
			round_trip = false
			print("  code mismatch ", case, " ", code, " ", back)
	check(round_trip, "room code round-trips IP and port (%s)" % Lobby.encode_code("203.91.114.7", 7777))
	check(Lobby.decode_code("192.168.1.5") == ["192.168.1.5", 7777] and Lobby.decode_code("ZZ").is_empty(),
		"join field also accepts a plain IP, rejects junk")
	check(Lobby.is_private_ip("100.70.1.2") and Lobby.is_private_ip("192.168.0.4") and not Lobby.is_private_ip("203.91.114.7"),
		"CGNAT / home addresses are detected as private")
	# 1. Хадгалсан төлөвөөс дахин тооцоолоход ижил үр дүн
	var a = _offline_main()
	await physics_frame
	var saved := {}
	for n in 600:
		if n == 200:
			saved = a.save_state()
		a.sim_tick([_input_at(0, n), _input_at(1, n)])
		if not _auto_events(a):
			break
	var end_frame: int = a.frame
	var first: int = a.checksum()
	a.load_state(saved)
	check(a.frame == 200, "load_state restores frame")
	while a.frame < end_frame:
		var n: int = a.frame
		a.sim_tick([_input_at(0, n), _input_at(1, n)])
		if not _auto_events(a):
			break
	check(a.checksum() == first, "re-simulating from a saved state gives the same result (frame %d)" % end_frame)
	var deaths: int = 6 - a.fighters[0].stocks - a.fighters[1].stocks
	print("  (амь алдалт %d, damage %d%% / %d%%)" % [deaths, a.fighters[0].damage, a.fighters[1].damage])

	# 2. Хоёр онлайн тоглолт: саатал 4–7 frame, 15% алдагдал
	var pair: Array = Transport.Loopback.pair(4, 3, 0.15, 9)
	var mains: Array = []
	for side in 2:
		Game.mode = Game.Mode.ONLINE
		Game.net = {"transport": pair[side], "side": side, "seed": SEED, "auto_pick": true}
		var m = load("res://main.tscn").instantiate()
		_view().add_child(m)
		mains.append(m)
	for side in 2:
		var m = mains[side]
		m.net.input_source = func() -> int: return scripted(side, m.frame + NetSession.INPUT_DELAY)
		# Тулааны өмнөх хөзрийн сонголт: хоёр тал сонголтоо сүлжээгээр солилцоно
		m.net.start_draft()
	var guard := 0
	while (mains[0].frame < TARGET_FRAMES or mains[1].frame < TARGET_FRAMES) and guard < TARGET_FRAMES * 4:
		await physics_frame
		guard += 1
		if mains[0].net.ended and mains[1].net.ended:
			break
	var s0 = mains[0].net
	var s1 = mains[1].net
	check(not s0.drafting and not s1.drafting, "online draft finished on both sides")
	check(mains[0].fighters.map(func(f): return f.skin) == mains[1].fighters.map(func(f): return f.skin),
		"both peers see the same skins")
	print("  frame %d / %d, буцаалт %d / %d (дахин тооцсон %d), хүлээлт %d / %d" % [mains[0].frame, mains[1].frame,
		s0.stats["rollbacks"], s1.stats["rollbacks"], s0.stats["resimulated"] + s1.stats["resimulated"],
		s0.stats["stalls"], s1.stats["stalls"]])
	check(mains[0].frame >= TARGET_FRAMES - 20 or s0.ended, "online match progressed (frame %d)" % mains[0].frame)
	check(s0.stats["rollbacks"] > 0 and s1.stats["rollbacks"] > 0, "rollbacks happened under latency")
	check(s0.desync_frame < 0 and s1.desync_frame < 0, "no desync between peers")
	var common: Array = s0.local_checks.keys().filter(func(n): return s1.local_checks.has(n))
	check(common.size() >= 10, "peers compared %d checksums" % common.size())
	check(common.all(func(n): return s0.local_checks[n] == s1.local_checks[n]), "all compared checksums match")

	# 3. Сааталгүй тоглолттой яг таарна (ижил draft-тай)
	var ref = _offline_main()
	await physics_frame
	var d := CardGrid.new()
	ref.card_layer.add_child(d)
	d.start(ref.fighters, [], ref.rng, -1, -1, true)
	d.confirm_local_now()
	for pk in d.picks:
		CardGrid.apply_choice(pk["fighter"], pk["choice"], true)
	d.free()
	check(ref.fighters.map(func(f): return f.slots.map(func(c): return c["id"])) == \
		mains[1].fighters.map(func(f): return f.slots.map(func(c): return c["id"])), "both peers drafted the same decks")
	var ref_checks := {}
	var last: int = common.max() if not common.is_empty() else 0
	while ref.frame < last:
		var n: int = ref.frame
		ref.sim_tick([_input_at(0, n), _input_at(1, n)])
		if not _auto_events(ref):
			break
		if ref.frame % NetSession.CHECKSUM_EVERY == 0:
			ref_checks[ref.frame] = ref.checksum()
	if ref.frame % NetSession.CHECKSUM_EVERY == 0:
		ref_checks[ref.frame] = ref.checksum()
	var compared := 0
	var mismatch := -1
	for n in common:
		if ref_checks.has(n):
			compared += 1
			if ref_checks[n] != s0.local_checks[n] and (mismatch < 0 or n < mismatch):
				mismatch = n
	check(compared >= 10 and mismatch < 0, "online state equals the no-latency reference (%d frames compared, first mismatch %d)" % [compared, mismatch])

	Game.mode = Game.Mode.VERSUS_AI
	Game.net = null
	print("FAILS: %d" % fails)
	quit(fails)
