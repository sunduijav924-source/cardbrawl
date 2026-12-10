extends VBoxContainer
## Онлайн тоглоомын холболт: Host нь хүлээнэ, Join нь IP-ээр холбогдоно.
## Холбогдсоны дараа: Join → ["hello", хувилбар, өгөгдлийн hash], Host → ["start", seed] эсвэл ["reject", шалтгаан].
## Хоёр тал ижил seed-ээр main.tscn-г ONLINE горимд эхлүүлнэ (Host = P1, Join = P2).

signal closed

const PixelFont := preload("res://scripts/pixel_font.gd")
const Game := preload("res://scripts/game.gd")
const Transport := preload("res://scripts/net_transport.gd")

var peer: ENetMultiplayerPeer
var hosting := false
var status: Label
var ip_edit: LineEdit
var connect_button: Button


func setup(host: bool) -> void:
	hosting = host
	add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Онлайн: тоглоом үүсгэх (P1)" if host else "Онлайн: нэгдэх (P2)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", PixelFont.MEDIUM)
	add_child(title)
	if not host:
		ip_edit = LineEdit.new()
		ip_edit.text = "127.0.0.1"
		ip_edit.placeholder_text = "Host-ийн IP хаяг"
		ip_edit.custom_minimum_size = Vector2(360, 44)
		ip_edit.add_theme_font_size_override("font_size", PixelFont.SMALL)
		add_child(ip_edit)
		connect_button = _button("Холбогдох", _join)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(460, 0)
	add_child(status)
	_button("Буцах", _cancel)
	if host:
		_host()
	else:
		ip_edit.grab_focus()
		status.text = "Host-ийн IP-г оруулна уу. Порт %d (UDP)." % Game.DEFAULT_PORT


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 48)
	b.add_theme_font_size_override("font_size", PixelFont.SMALL)
	b.pressed.connect(action)
	add_child(b)
	return b


func _host() -> void:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(Game.DEFAULT_PORT, 1)
	if err != OK:
		status.text = "Порт %d нээж чадсангүй (алдаа %d). Өөр програм ашиглаж байж магадгүй." % [Game.DEFAULT_PORT, err]
		peer = null
		return
	status.text = "Өрсөлдөгчийг хүлээж байна...\nТаны IP: %s   Порт %d (UDP)\nИнтернэтээр бол router дээр port forward эсвэл VPN (Tailscale г.м.) хэрэгтэй." % [_local_ips(), Game.DEFAULT_PORT]


func _join() -> void:
	var ip := ip_edit.text.strip_edges()
	if ip.is_empty():
		return
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, Game.DEFAULT_PORT)
	if err != OK:
		status.text = "Холбогдож чадсангүй (алдаа %d)." % err
		peer = null
		return
	connect_button.disabled = true
	status.text = "%s руу холбогдож байна..." % ip
	peer.peer_connected.connect(func(_id): _send(["hello", Game.VERSION, _data_hash()]))


func _process(_delta: float) -> void:
	if peer == null:
		return
	peer.poll()
	if not hosting and peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		status.text = "Холбогдож чадсангүй. IP, порт, firewall-ыг шалгана уу."
		peer = null
		connect_button.disabled = false
		return
	while peer != null and peer.get_available_packet_count() > 0:
		var msg = bytes_to_var(peer.get_packet())
		if typeof(msg) != TYPE_ARRAY or msg.is_empty():
			continue
		match msg[0]:
			"hello":
				if not hosting:
					continue
				if msg[1] != Game.VERSION or msg[2] != _data_hash():
					_send(["reject", "Хувилбар зөрүүтэй (host %s, та %s). Хоёулаа ижил хувилбар ашиглана уу." % [Game.VERSION, msg[1]]])
					status.text = "Өрсөлдөгч өөр хувилбартай байна."
					continue
				var seed_value := randi()
				_send(["start", seed_value])
				_start(0, seed_value)
			"start":
				_start(1, int(msg[1]))
			"reject":
				status.text = str(msg[1])


func _send(msg: Array) -> void:
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.set_target_peer(MultiplayerPeer.TARGET_PEER_BROADCAST)
	peer.put_packet(var_to_bytes(msg))


func _start(side: int, seed_value: int) -> void:
	Game.mode = Game.Mode.ONLINE
	Game.run = null
	Game.net = {"transport": Transport.ENet.new(peer), "side": side, "seed": seed_value}
	peer = null
	get_tree().change_scene_to_file("res://main.tscn")


func _cancel() -> void:
	if peer != null:
		peer.close()
		peer = null
	closed.emit()
	queue_free()


static func _data_hash() -> int:
	return FileAccess.get_file_as_string("res://data/cards.json").hash()


static func _local_ips() -> String:
	var ips: Array = Array(IP.get_local_addresses()).filter(func(a): return a.count(".") == 3 and not a.begins_with("127."))
	# Гэрийн сүлжээний хаяг байвал зөвхөн тэдгээрийг (Docker зэрэг дотоод хаягийг нуух)
	var home: Array = ips.filter(func(a): return a.begins_with("192.168.") or a.begins_with("10."))
	if not home.is_empty():
		ips = home
	return ", ".join(ips) if not ips.is_empty() else "?"
