extends RefCounted
## Вэб хөтөч хоорондын онлайн холболт (WebRTC, peer-to-peer). VPN, порт нээх хэрэггүй.
## Танилцуулагч сервер (server/signal, Cloudflare Worker) зөвхөн offer/answer, ICE candidate-ийг дамжуулна,
## холбогдсоны дараа WebSocket хаагдаж, тоглоомын пакет хоёр хөтчийн хооронд шууд явна.
## Lobby нь frame бүрт poll() дуудна; is_open() үнэн болбол transport-ыг NetSession-д өгнө.
## Хөтөч далд tab-ыг удаашруулдаг тул пакет хуримтлагдана: project.godot-д max_channel_in_buffer_kb-ыг томруулсан,
## хаягдсан найдвартай мессежийг net_transport.gd-ийн WebRTC дахин илгээнэ.

const Transport := preload("res://scripts/net_transport.gd")

## NAT-ын цаана байгаа гадаад хаягаа олох STUN серверүүд (үнэгүй, бүртгэлгүй).
const ICE := {"iceServers": [{"urls": ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"]}]}

var ws := WebSocketPeer.new()
var pc: WebRTCPeerConnection
var reliable: WebRTCDataChannel
var fast: WebRTCDataChannel
var hosting := false
## Танилцуулагчтай холбогдсон эсэх (host-ийн «хүлээж байна» гэдгийг харуулахад).
var signal_ready := false
## Өрсөлдөгч өрөөнд орсон (WebRTC холбогдож байна).
var peer_seen := false
## Алдааны код: "server" (танилцуулагчид хүрсэнгүй), "taken", "no_room", "full", "left", "failed"
var error := ""


func start(url: String, room: String, host: bool) -> int:
	hosting = host
	return ws.connect_to_url("%s/ws?room=%s&role=%s" % [url, room, "host" if host else "join"])


func poll() -> void:
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		signal_ready = true
		while ws.get_available_packet_count() > 0:
			var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if typeof(m) == TYPE_DICTIONARY:
				_on_signal(m)
	elif st == WebSocketPeer.STATE_CLOSED and not is_open() and error == "":
		error = "server"
	if pc != null:
		pc.poll()
		if pc.get_connection_state() == WebRTCPeerConnection.STATE_FAILED and error == "":
			error = "failed"


func _on_signal(m: Dictionary) -> void:
	match m.get("t", ""):
		"peer":
			if hosting:
				_make_pc()
				pc.create_offer()
		"offer":
			_make_pc()
			pc.set_remote_description("offer", str(m.get("sdp", "")))
		"answer":
			if pc != null:
				pc.set_remote_description("answer", str(m.get("sdp", "")))
		"cand":
			if pc != null:
				pc.add_ice_candidate(str(m.get("mid", "")), int(m.get("idx", 0)), str(m.get("name", "")))
		"left":
			# Холбогдохоос өмнө гарвал: host дараагийн хүнийг хүлээнэ, guest алдаа харуулна
			if is_open():
				return
			_drop_pc()
			if not hosting:
				error = "left"
		"error":
			error = str(m.get("msg", "server"))


## Хоёр тал ижил id-тай суваг өөрсдөө үүсгэнэ (negotiated): найдвартай (хөзөр, эхлэл) ба хурдан (оролт, алдагдаж болно).
func _make_pc() -> void:
	_drop_pc()
	peer_seen = true
	pc = WebRTCPeerConnection.new()
	pc.initialize(ICE)
	pc.session_description_created.connect(func(type: String, sdp: String):
		pc.set_local_description(type, sdp)
		_send_signal({"t": type, "sdp": sdp}))
	pc.ice_candidate_created.connect(func(mid: String, idx: int, name: String):
		_send_signal({"t": "cand", "mid": mid, "idx": idx, "name": name}))
	reliable = pc.create_data_channel("r", {"negotiated": true, "id": 1})
	fast = pc.create_data_channel("u", {"negotiated": true, "id": 2, "ordered": false, "maxRetransmits": 0})


func _drop_pc() -> void:
	if pc != null:
		pc.close()
	pc = null
	reliable = null
	fast = null
	peer_seen = false


func _send_signal(m: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(m))


func is_open() -> bool:
	return reliable != null and fast != null and reliable.get_ready_state() == WebRTCDataChannel.STATE_OPEN \
		and fast.get_ready_state() == WebRTCDataChannel.STATE_OPEN


## Холбогдсоны дараа NetSession-ий дамжуулагчийг буцаана. Танилцуулагчийг лобби мэндчилгээний дараа хаана
## (эрт хаавал нөгөө тал сувгаа нээгдээгүй байхад «left» авч магадгүй).
func take_transport():
	var t = Transport.WebRTC.new(pc, reliable, fast)
	pc = null
	return t


func close_signaling() -> void:
	ws.close()


func close() -> void:
	ws.close()
	_drop_pc()
