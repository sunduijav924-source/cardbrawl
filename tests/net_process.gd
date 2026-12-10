extends SceneTree
## Жинхэнэ ENet сүлжээгээр 2 процесс тоглуулах тест (tools/net_two_process.py ажиллуулна).
## godot --headless --path . -s tests/net_process.gd -- host|join [seed] [frames] [port]
## Хоёр тал скриптлэгдсэн оролтоор тоглож, баталгаажсан checksum-уудыг хэвлэнэ.

const Game := preload("res://scripts/game.gd")
const Transport := preload("res://scripts/net_transport.gd")
const NetSession := preload("res://scripts/net_session.gd")


static func scripted(side: int, n: int) -> int:
	var bits: int = hash([side, n / 6, 77]) & 0xFF
	if bits & 3 == 3:
		bits &= ~1
	return bits


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var host: bool = args[0] == "host"
	var seed_value := int(args[1]) if args.size() > 1 else 99
	var frames := int(args[2]) if args.size() > 2 else 900
	var port := int(args[3]) if args.size() > 3 else Game.DEFAULT_PORT
	var peer := ENetMultiplayerPeer.new()
	if host:
		peer.set_bind_ip("0.0.0.0")
	var err := peer.create_server(port, 1) if host else peer.create_client("127.0.0.1", port)
	if err != OK:
		print("ERROR create %d" % err)
		quit(1)
		return
	# Lambda нь локал хувьсагчийг утгаар хуулдаг тул Dictionary-д тэмдэглэнэ
	var flags := {"connected": false}
	peer.peer_connected.connect(func(_id): flags["connected"] = true)
	for i in 300:
		peer.poll()
		if flags["connected"]:
			break
		await create_timer(0.05).timeout
	if not flags["connected"]:
		print("ERROR not connected")
		quit(1)
		return
	var side := 0 if host else 1
	Game.mode = Game.Mode.ONLINE
	Game.net = {"transport": Transport.ENet.new(peer), "side": side, "seed": seed_value, "auto_pick": true}
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.net.input_source = func() -> int: return scripted(side, main.frame + NetSession.INPUT_DELAY)
	var guard := 0
	while main.frame < frames and not main.net.ended and not main.net.disconnected and guard < frames * 6:
		await physics_frame
		guard += 1
	# Сүүлийн checksum-ууд хүрэхийг хүлээнэ
	for i in 60:
		await physics_frame
	var s = main.net
	print("RESULT side=%d frame=%d rollbacks=%d stalls=%d desync=%d disconnected=%s" % [side, main.frame,
		s.stats["rollbacks"], s.stats["stalls"], s.desync_frame, s.disconnected])
	var keys: Array = s.local_checks.keys()
	keys.sort()
	for n in keys:
		print("CHECK %d %d" % [n, s.local_checks[n]])
	s.close()
	for i in 10:
		await process_frame
	quit(0)
