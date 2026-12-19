extends VBoxContainer
## Онлайн тоглоомын холболт: Host нь хүлээнэ, Join нь өрөөний код (эсвэл IP)-оор холбогдоно.
## Интернэтээр: Host нь UPnP-ээр router-т порт нээж (thread дээр), гадаад IP-гаа олоод өрөөний код болгоно.
## Router UPnP зөвшөөрөхгүй эсвэл CGNAT бол VPN (Tailscale, Radmin VPN)-ий хаягийн код ашиглана.
## Холбогдсоны дараа: Join → ["hello", хувилбар, өгөгдлийн hash], Host → ["start", seed] эсвэл ["reject", шалтгаан].
## Хоёр тал ижил seed-ээр main.tscn-г ONLINE горимд эхлүүлнэ (Host = P1, Join = P2).
## Вэб хөтөч дээр ENet ажиллахгүй тул WebRTC (net_rtc.gd): 6 тэмдэгт өрөөний код, танилцуулагч сервер (Game.signal_url()).

signal closed

const PixelFont := preload("res://scripts/pixel_font.gd")
const Game := preload("res://scripts/game.gd")
const Transport := preload("res://scripts/net_transport.gd")
const NetRtc := preload("res://scripts/net_rtc.gd")

var peer: ENetMultiplayerPeer
var hosting := false
var status: Label
var ip_edit: LineEdit
var connect_button: Button
var upnp_thread: Thread
## UPnP-ийн үр дүн (thread-ээс): {"ok": bool, "ip": гадаад IP, "upnp": UPNP}
var upnp_result := {}
var upnp_mapped: UPNP
## Өрөөний кодын үсэг (андуурагдах 0/O, 1/I хасагдсан, 32 тэмдэгт).
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const UPNP_LEASE := 7200
## false бол router-т UPnP-ээр порт нээх оролдлого хийхгүй (дотоод сүлжээний туршилт: tests/diag_lan.gd).
static var use_upnp := true
## Вэб онлайн (WebRTC): танилцуулагч, холбогдсоны дараах дамжуулагч, өрөөний код.
var rtc: NetRtc
var link
var room := ""
## Вэб онлайны өрөөний код томоор (найздаа хэлэх, бичихэд амар).
var code_label: Label
## Өрсөлдөгч орж ирээд шууд холболт тогтоох хүлээлт (секунд); хэтэрвэл холбогдож чадсангүй гэнэ.
var rtc_wait := 0.0
const RTC_TIMEOUT := 25.0
const ROOM_LEN := 6


static func web_online() -> bool:
	return OS.has_feature("web")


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
		ip_edit.text = ""
		ip_edit.placeholder_text = "Өрөөний код (6 тэмдэгт)" if web_online() else "Өрөөний код (жишээ K7QM-2XPA) эсвэл IP"
		ip_edit.custom_minimum_size = Vector2(360, 44)
		ip_edit.add_theme_font_size_override("font_size", PixelFont.SMALL)
		ip_edit.text_submitted.connect(func(_t): if not connect_button.disabled: _join())
		add_child(ip_edit)
		connect_button = _button("Холбогдох", _join)
	code_label = Label.new()
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_label.add_theme_font_size_override("font_size", PixelFont.LARGE)
	code_label.add_theme_color_override("font_color", Color("ffd27f"))
	code_label.visible = false
	add_child(code_label)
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
		status.text = "Найзынхаа илгээсэн өрөөний кодыг оруулна уу." if web_online() \
			else "Найзынхаа илгээсэн өрөөний кодыг (эсвэл IP-г) оруулна уу."


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 48)
	b.add_theme_font_size_override("font_size", PixelFont.SMALL)
	b.pressed.connect(action)
	add_child(b)
	return b


func _host() -> void:
	if web_online():
		_rtc_start(_new_room())
		return
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(Game.DEFAULT_PORT, 1)
	if err != OK:
		status.text = "Порт %d нээж чадсангүй (алдаа %d). Өөр програм ашиглаж байж магадгүй." % [Game.DEFAULT_PORT, err]
		peer = null
		return
	status.text = "Өрсөлдөгчийг хүлээж байна...\n" + _local_text() + "\n\nИнтернэтийн код хайж байна (router-т порт нээж байна)..."
	if not use_upnp:
		_upnp_done({"ok": false, "ip": "", "upnp": null})
		return
	upnp_thread = Thread.new()
	upnp_thread.start(_upnp_open.bind(Game.DEFAULT_PORT))


## Thread дээр: router-ийг олж UDP порт нээгээд гадаад IP-г авна (хэдэн секунд блоклодог).
func _upnp_open(port: int) -> void:
	var upnp := UPNP.new()
	var result := {"ok": false, "ip": "", "upnp": upnp}
	if upnp.discover(2000, 2) == UPNP.UPNP_RESULT_SUCCESS and upnp.get_gateway() != null and upnp.get_gateway().is_valid_gateway():
		# Тоглолтын үеэр нээлттэй байх ёстой тул 2 цагийн хугацаатай (router дэмжихгүй бол хугацаагүй)
		var mapped := upnp.add_port_mapping(port, port, "CardBrawl", "UDP", UPNP_LEASE) == UPNP.UPNP_RESULT_SUCCESS \
			or upnp.add_port_mapping(port, port, "CardBrawl", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS
		var ip := upnp.query_external_address()
		result = {"ok": mapped and ip != "", "ip": ip, "upnp": upnp if mapped else null}
	call_deferred("_upnp_done", result)


func _upnp_done(result: Dictionary) -> void:
	upnp_result = result
	if upnp_thread != null:
		upnp_thread.wait_to_finish()
		upnp_thread = null
	if result.get("upnp") != null:
		upnp_mapped = result["upnp"]
	if peer == null or not hosting:
		return
	# Нэг Wi-Fi / дотоод сүлжээний код эхэнд (хамгийн найдвартай), интернэтийнх дараа нь
	var text := "Өрсөлдөгчийг хүлээж байна...\n" + _local_text() + "\n\n"
	var ip: String = result.get("ip", "")
	if result.get("ok", false) and not is_private_ip(ip):
		text += "Интернэтийн код:  %s\n(найздаа илгээ)\n" % encode_code(ip, Game.DEFAULT_PORT)
	elif ip != "" and is_private_ip(ip):
		text += "Таны интернэт үйлчилгээ шууд холболт зөвшөөрөхгүй (CGNAT).\nTailscale эсвэл Radmin VPN суулгаад доорх VPN кодыг ашиглаарай.\n"
	else:
		text += "Интернэтээр: router автоматаар порт нээсэнгүй (UPnP унтраалттай).\nRouter-т UDP %d порт нээх, эсвэл Tailscale / Radmin VPN ашиглаарай.\n" % Game.DEFAULT_PORT
	status.text = text


## Нэг сүлжээ / VPN-ий хаягийн кодууд.
func _local_text() -> String:
	var lines: Array = []
	for ip in _local_ip_list():
		var kind := "VPN" if ip.begins_with("100.") or ip.begins_with("26.") or ip.begins_with("25.") else "Нэг Wi-Fi"
		lines.append("%s код:  %s" % [kind, encode_code(ip, Game.DEFAULT_PORT)])
	return "\n".join(lines)


## IPv4 + порт → «XXXX-XXXX-XX» код (6 байт = 48 бит → 10 тэмдэгт, 32-тын тоолол). Анхдагч порт бол сүүлийн 2 тэмдэгт хасагдана.
static func encode_code(ip: String, port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ip
	var n: int = 0
	for p in parts:
		n = (n << 8) | (int(p) & 255)
	var with_port: bool = port != Game.DEFAULT_PORT
	if with_port:
		n = (n << 16) | (port & 0xFFFF)
	var digits := 10 if with_port else 7
	var out := ""
	for i in digits:
		out = CODE_CHARS[n & 31] + out
		n >>= 5
	return out.substr(0, 4) + "-" + out.substr(4)


## Код эсвэл IP → [ip, порт]. Буруу бол [].
static func decode_code(text: String) -> Array:
	var t := text.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if t.count(".") == 3:
		return [text.strip_edges(), Game.DEFAULT_PORT]
	if t.length() != 7 and t.length() != 10:
		return []
	var n: int = 0
	for ch in t:
		var v := CODE_CHARS.find(ch)
		if v < 0:
			return []
		n = (n << 5) | v
	var port := Game.DEFAULT_PORT
	if t.length() == 10:
		port = n & 0xFFFF
		n >>= 16
	var ip := "%d.%d.%d.%d" % [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255]
	return [ip, port]


## Дотоод / CGNAT хаяг (интернэтээс шууд хүрэхгүй).
static func is_private_ip(ip: String) -> bool:
	var p := ip.split(".")
	if p.size() != 4:
		return true
	var a := int(p[0])
	var b := int(p[1])
	return a == 10 or a == 127 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 100 and b >= 64 and b <= 127)


func _join() -> void:
	if web_online():
		var code := ip_edit.text.strip_edges().to_upper().replace("-", "").replace(" ", "")
		if code.length() != ROOM_LEN or not _code_ok(code):
			status.text = "Код буруу байна. Найзынхаа дэлгэц дээрх 6 тэмдэгтийг оруулна уу."
			return
		_rtc_start(code)
		return
	var target := decode_code(ip_edit.text)
	if target.is_empty():
		status.text = "Код буруу байна. Жишээ: K7QM-2XPA (эсвэл 192.168.1.5 гэх мэт IP)."
		return
	var ip: String = target[0]
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, target[1])
	if err != OK:
		status.text = "Холбогдож чадсангүй (алдаа %d)." % err
		peer = null
		return
	connect_button.disabled = true
	status.text = "%s руу холбогдож байна..." % ip
	peer.peer_connected.connect(func(_id): _send(["hello", Game.VERSION, _data_hash()]))


func _process(delta: float) -> void:
	if rtc != null:
		_poll_rtc(delta)
		return
	if peer == null:
		return
	peer.poll()
	if not hosting and peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		status.text = "Холбогдож чадсангүй. Код зөв эсэх, найзын тоглоом «тоглоом үүсгэх» дээр хүлээж байгаа эсэхийг шалгана уу."
		peer = null
		connect_button.disabled = false
		return
	while peer != null and peer.get_available_packet_count() > 0:
		_handle(bytes_to_var(peer.get_packet()))


## Мэндчилгээ: Join → hello, Host → start / reject (ENet ба WebRTC адил).
func _handle(msg) -> void:
	if typeof(msg) != TYPE_ARRAY or msg.is_empty():
		return
	match msg[0]:
		"hello":
			if not hosting or msg.size() < 3:
				return
			if msg[1] != Game.VERSION or msg[2] != _data_hash():
				_send(["reject", "Хувилбар зөрүүтэй (host %s, та %s). Хоёулаа ижил хувилбар ашиглана уу." % [Game.VERSION, msg[1]]])
				status.text = "Өрсөлдөгч өөр хувилбартай байна."
				return
			var seed_value := randi()
			_send(["start", seed_value])
			_start(0, seed_value)
		"start":
			if not hosting and msg.size() >= 2:
				_start(1, int(msg[1]))
		"reject":
			status.text = str(msg[1])


func _new_room() -> String:
	var out := ""
	for i in ROOM_LEN:
		out += CODE_CHARS[randi() % CODE_CHARS.length()]
	return out


static func _code_ok(code: String) -> bool:
	for ch in code:
		if CODE_CHARS.find(ch) < 0:
			return false
	return true


func _rtc_start(code: String) -> void:
	var url := Game.signal_url()
	if url == "":
		status.text = "Онлайн сервер тохируулагдаагүй байна (Game.SIGNAL_URL)."
		return
	room = code
	rtc = NetRtc.new()
	rtc_wait = 0.0
	if rtc.start(url, room, hosting) != OK:
		rtc = null
		status.text = "Онлайн серверт холбогдож чадсангүй."
		return
	if connect_button != null:
		connect_button.disabled = true
	status.text = "Онлайн серверт холбогдож байна..."


func _poll_rtc(delta: float) -> void:
	rtc.poll()
	if link != null:
		for data in link.poll():
			_handle(bytes_to_var(data))
		if link != null and not link.is_connected_to_peer():
			_rtc_fail("Өрсөлдөгчтэй холболт тасарлаа.")
		return
	if rtc.error == "taken" and hosting:
		# Санамсаргүй код давхацсан: шинэ код
		rtc.close()
		_rtc_start(_new_room())
		return
	if rtc.error != "":
		_rtc_fail(_rtc_error_text(rtc.error))
		return
	if rtc.is_open():
		link = rtc.take_transport()
		status.text = "Холбогдлоо! Тоглоом эхэлж байна..."
		if not hosting:
			_send(["hello", Game.VERSION, _data_hash()])
		return
	if rtc.peer_seen:
		rtc_wait += delta
		if rtc_wait > RTC_TIMEOUT:
			_rtc_fail(_rtc_error_text("failed"))
			return
		status.text = "Өрсөлдөгчтэй шууд холбогдож байна..."
	else:
		rtc_wait = 0.0
		if rtc.signal_ready:
			code_label.text = room
			code_label.visible = hosting
			status.text = "Энэ өрөөний кодыг найздаа илгээ. Найз тань «Онлайн → Нэгдэх» дээр оруулна.\n\nӨрсөлдөгчийг хүлээж байна..." \
				if hosting else "Өрөө хайж байна..."


func _rtc_error_text(code: String) -> String:
	match code:
		"no_room":
			return "Ийм өрөө олдсонгүй. Кодоо шалгана уу (найз тань «Тоглоом үүсгэх» дээр хүлээж байх ёстой)."
		"full":
			return "Энэ өрөөнд аль хэдийн 2 тоглогч байна."
		"left":
			return "Өрсөлдөгч гарчихлаа."
		"failed":
			return "Шууд холбогдож чадсангүй (сүлжээ тань хаалттай байж магадгүй). Өөр сүлжээгээр (жишээ нь гар утасны интернэт) дахин оролдоно уу."
	return "Онлайн серверт холбогдож чадсангүй. Интернэтээ шалгаад дахин оролдоно уу."


func _rtc_fail(text: String) -> void:
	if link != null:
		link.close()
		link = null
	if rtc != null:
		rtc.close()
		rtc = null
	status.text = text
	if connect_button != null:
		connect_button.disabled = false


func _send(msg: Array) -> void:
	if link != null:
		link.send(var_to_bytes(msg), true)
		return
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.set_target_peer(MultiplayerPeer.TARGET_PEER_BROADCAST)
	peer.put_packet(var_to_bytes(msg))


func _start(side: int, seed_value: int) -> void:
	# Нээсэн порт тоглолтын үеэр хэрэгтэй тул хаахгүй (UPNP_LEASE-ийн дараа өөрөө хаагдана)
	if upnp_thread != null:
		upnp_thread.wait_to_finish()
		upnp_thread = null
	Game.mode = Game.Mode.ONLINE
	Game.run = null
	var transport = link if link != null else Transport.ENet.new(peer)
	if rtc != null:
		rtc.close_signaling()
	rtc = null
	link = null
	Game.net = {"transport": transport, "side": side, "seed": seed_value}
	peer = null
	get_tree().change_scene_to_file("res://main.tscn")


func _cancel() -> void:
	if link != null:
		link.close()
		link = null
	if rtc != null:
		rtc.close()
		rtc = null
	if peer != null:
		peer.close()
		peer = null
	_close_upnp()
	closed.emit()
	queue_free()


static func _data_hash() -> int:
	return FileAccess.get_file_as_string("res://data/cards.json").hash()


## Router-т нээсэн портыг хаана (лоббиос гарах, тоглолт эхлэх үед).
func _close_upnp() -> void:
	if upnp_thread != null:
		upnp_thread.wait_to_finish()
		upnp_thread = null
	if upnp_mapped != null:
		upnp_mapped.delete_port_mapping(Game.DEFAULT_PORT, "UDP")
		upnp_mapped = null


## Гэрийн сүлжээ ба VPN (Tailscale 100.x, Radmin 26.x/25.x) хаягууд. Docker зэрэг дотоод хаягийг нууна.
## Виртуал сүлжээний карт (Docker, WSL/Hyper-V, VirtualBox, VMware): найз тэдгээрээр холбогдох боломжгүй тул код харуулахгүй.
const VIRTUAL_IFACES := ["docker", "br-", "veth", "virbr", "vmnet", "vboxnet", "vethernet"]


static func _local_ip_list() -> Array:
	var ips: Array = []
	for iface in IP.get_local_interfaces():
		var name := (str(iface.get("name", "")) + " " + str(iface.get("friendly", ""))).to_lower()
		if VIRTUAL_IFACES.any(func(v): return name.begins_with(v) or name.contains(" " + v)):
			continue
		for a in iface.get("addresses", []):
			# 192.168.x, 10.x, 172.16–31.x (зарим router, iPhone hotspot 172.20.10.x), VPN (Tailscale 100.x, Radmin 26.x / 25.x)
			if a.count(".") == 3 and not a.begins_with("127.") and (is_private_ip(a) or a.begins_with("26.") or a.begins_with("25.")) \
					and not ips.has(a):
				ips.append(a)
	return ips