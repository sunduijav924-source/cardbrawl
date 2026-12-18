extends SceneTree
## Дотоод сүлжээний онлайн туршилт (тест биш): хоёр тусдаа процесс жинхэнэ ENet-ээр холбогдож тоглоно.
## Лоббиг жинхэнэ хэрэглэгч шиг ашиглана (өрөөний код), router-т UPnP-ээр хүрэхгүй.
##   godot --headless --path . -s tests/diag_lan.gd -- host
##   godot --headless --path . -s tests/diag_lan.gd -- join <IP эсвэл өрөөний код>
## Хоёр тал санамсаргүй товч дарж PLAY_FRAMES frame тоглоод төлөв зөрсөн эсэхийг (desync) хэвлэнэ.

const Game := preload("res://scripts/game.gd")
const Lobby := preload("res://scripts/lobby.gd")

const PLAY_FRAMES := 2400
const TIMEOUT_SEC := 120.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var host: bool = args[0] == "host"
	Game.settings_path = "user://test_lan_%s.cfg" % args[0]
	Lobby.use_upnp = false
	var lobby = Lobby.new()
	root.add_child(lobby)
	lobby.setup(host)
	if host:
		print("HOST codes: ", lobby._local_text().replace("\n", " | "))
	else:
		lobby.ip_edit.text = args[1]
		lobby._join()
	var t0 := Time.get_ticks_msec()
	var main = null
	var was_phase := false
	var rng := RandomNumberGenerator.new()
	rng.seed = 1 if host else 2
	while (Time.get_ticks_msec() - t0) / 1000.0 < TIMEOUT_SEC:
		await process_frame
		# Хөзрийн дэлгэц: хүн «Үргэлжлүүлэх» дарсан мэт шууд батална (хугацаа дуустал хүлээхгүй)
		if main != null and main.net.picker != null and is_instance_valid(main.net.picker):
			main.net.picker.confirm_local_now()
		if main == null and current_scene != null and "net" in current_scene and current_scene.net != null:
			main = current_scene
			var me = main.fighters[main.net.side]
			var foe = main.fighters[1 - main.net.side]
			# Өрсөлдөгч рүү алхаж, санамсаргүй цохих / тусгай / үсрэх / хаах (хоёр тал өөр seed-тэй)
			main.net.input_source = func() -> int:
				var bits := 2 if foe.global_position.x > me.global_position.x else 1
				var r := rng.randf()
				if r < 0.12:
					bits |= 32
				elif r < 0.17:
					bits |= 128
				elif r < 0.21:
					bits |= 4
				elif r < 0.25:
					bits = 64
				return bits
			print("CONNECTED side=%d seed=%d" % [main.net.side, Game.net["seed"]])
		# Хөзрийн үе дууссаны дараа: хоёр тал хоёулаа хөзрийн нийлбэрээсээ эхлэх ёстой (main.new_round)
		if main != null:
			if was_phase and not main.net.in_card_phase:
				print("ROUND frame=%d  P1 %.1f/%d  P2 %.1f/%d" % [main.frame, main.fighters[0].damage, main.fighters[0].start_damage,
					main.fighters[1].damage, main.fighters[1].start_damage])
			was_phase = main.net.in_card_phase
		if main != null and Engine.get_process_frames() % 600 == 0:
			print("  t=%.0fs frame=%d card_phase=%s drafting=%s paused=%s picker=%s" % [(Time.get_ticks_msec() - t0) / 1000.0, main.frame,
				main.net.in_card_phase, main.net.drafting, paused, main.net.picker != null])
		if main != null and (main.frame >= PLAY_FRAMES or main.game_over or main.net.disconnected):
			break
	if main == null:
		print("RESULT no connection (status: %s)" % (lobby.status.text if is_instance_valid(lobby) else "?"))
		quit(1)
		return
	var n = main.net
	var st := ""
	for f in main.fighters:
		st += "P%d dmg=%.1f stocks=%d  " % [f.player_id, f.damage, f.stocks]
	print("RESULT frame=%d confirmed=%d desync=%d disconnected=%s game_over=%s rollbacks=%d stalls=%d  %s" % [
		main.frame, n.remote_confirmed, n.desync_frame, n.disconnected, main.game_over, n.stats["rollbacks"], n.stats["stalls"], st])
	quit(0 if n.desync_frame < 0 else 2)
