extends RefCounted
## Сүлжээний пакет дамжуулагч. NetSession нь зөвхөн send() / poll() / is_connected_to_peer() ашиглана.
##   Loopback: нэг процесс дотор хоёр талыг холбоно, хиймэл саатал, хэлбэлзэл, алдагдалтай (тест).
##   ENet: жинхэнэ сүлжээ (ENetMultiplayerPeer-ийн пакетийг шууд ашиглана, RPC-гүй).
##   WebRTC: вэб хөтөч хоорондын шууд холболт (net_rtc.gd).


class Loopback:
	extends RefCounted

	var other: Loopback
	## Саатал ба хэлбэлзэл нь physics frame-ээр (60 = 1 секунд).
	var delay := 0
	var jitter := 0
	## Найдваргүй (unreliable) пакет алдагдах магадлал.
	var loss := 0.0
	var rng := RandomNumberGenerator.new()
	var clock := 0
	var inbox: Array = []

	static func pair(delay_: int, jitter_: int, loss_: float, seed_value: int) -> Array:
		var a := Loopback.new()
		var b := Loopback.new()
		a.other = b
		b.other = a
		for i in 2:
			var t: Loopback = [a, b][i]
			t.delay = delay_
			t.jitter = jitter_
			t.loss = loss_
			t.rng.seed = seed_value + i
		return [a, b]

	func send(data: PackedByteArray, reliable: bool) -> void:
		if not reliable and rng.randf() < loss:
			return
		other.inbox.append([other.clock + delay + rng.randi_range(0, jitter), data])

	func poll() -> Array:
		clock += 1
		var out: Array = []
		var keep: Array = []
		for m in inbox:
			if m[0] <= clock:
				out.append(m[1])
			else:
				keep.append(m)
		inbox = keep
		return out

	func is_connected_to_peer() -> bool:
		return true

	func close() -> void:
		pass


class ENet:
	extends RefCounted

	var peer: ENetMultiplayerPeer
	## Сервер талын холболтын төлөв нь өрсөлдөгч гарсан ч CONNECTED хэвээр байдаг тул дохиогоор хянана.
	var lost := false

	func _init(peer_: ENetMultiplayerPeer) -> void:
		peer = peer_
		peer.peer_disconnected.connect(func(_id): lost = true)

	func send(data: PackedByteArray, reliable: bool) -> void:
		peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		peer.set_target_peer(MultiplayerPeer.TARGET_PEER_BROADCAST)
		peer.put_packet(data)

	func poll() -> Array:
		peer.poll()
		var out: Array = []
		while peer.get_available_packet_count() > 0:
			out.append(peer.get_packet())
		return out

	func is_connected_to_peer() -> bool:
		return not lost and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

	func close() -> void:
		peer.close()


## Вэб хөтөч хоорондын шууд холболт (net_rtc.gd үүсгэнэ). Найдвартай ба найдваргүй хоёр суваг.
## Godot-ийн вэб хувилбар хүлээн авах буфер нь дүүрвэл найдвартай сувгийн пакетыг ч хаядаг (хөтөч далд tab-ыг
## удаашруулах үед тохиолддог). Тиймээс найдвартай мессеж бүр дугаартай, нөгөө тал нь хүлээн авснаа (ack)
## мэдэгдэх хүртэл дахин илгээгдэнэ, давхардсаныг хасна. Пакетын эхний байт: 0 = энгийн, 1 = найдвартай (+ дугаар), 2 = ack.
class WebRTC:
	extends RefCounted

	var pc: WebRTCPeerConnection
	var reliable: WebRTCDataChannel
	var fast: WebRTCDataChannel
	## Сүүлд пакет ирснээс хойших poll-ын тоо. Далд tab-д нөгөө тал удаан уншдаг тул frame бүр илгээвэл
	## буфер нь дүүрнэ. Оролтын пакет давхардсан (өмнөх frame-үүдээ агуулдаг) тул чимээгүй үед цөөн илгээнэ.
	var silent := 0
	const SILENT_AFTER := 60
	const SILENT_EVERY := 30
	## Баталгаажаагүй найдвартай мессеж {дугаар: өгөгдөл}, дахин илгээх давтамж (poll).
	var out_seq := 0
	var unacked := {}
	var resend_timer := 0
	const RESEND_EVERY := 30
	## Хүлээн авах тал: дараагийн хүлээж буй дугаар, эрт ирсэн мессеж, ack илгээх шаардлага.
	var in_next := 1
	var early := {}
	var ack_due := false

	func _init(pc_: WebRTCPeerConnection, reliable_: WebRTCDataChannel, fast_: WebRTCDataChannel) -> void:
		pc = pc_
		reliable = reliable_
		fast = fast_

	func send(data: PackedByteArray, reliable_: bool) -> void:
		if reliable_:
			out_seq += 1
			var packet := _frame(1, out_seq, data)
			unacked[out_seq] = packet
			_put(reliable, packet)
			return
		if silent > SILENT_AFTER and silent % SILENT_EVERY != 0:
			return
		var packet := PackedByteArray([0])
		packet.append_array(data)
		_put(fast, packet)

	func poll() -> Array:
		pc.poll()
		var out: Array = []
		var got := false
		for ch in [reliable, fast]:
			while ch.get_available_packet_count() > 0:
				got = true
				_receive(ch.get_packet(), out)
		silent = 0 if got else silent + 1
		if ack_due:
			ack_due = false
			_put(fast, _frame(2, in_next - 1, PackedByteArray()))
		resend_timer += 1
		if resend_timer >= RESEND_EVERY and not unacked.is_empty():
			resend_timer = 0
			var keys := unacked.keys()
			keys.sort()
			for k in keys:
				_put(reliable, unacked[k])
		return out

	func _receive(packet: PackedByteArray, out: Array) -> void:
		if packet.is_empty():
			return
		match packet[0]:
			0:
				out.append(packet.slice(1))
			1:
				if packet.size() < 5:
					return
				var n := packet.decode_u32(1)
				ack_due = true
				if n < in_next:
					return
				early[n] = packet.slice(5)
				while early.has(in_next):
					out.append(early[in_next])
					early.erase(in_next)
					in_next += 1
			2:
				if packet.size() < 5:
					return
				var upto := packet.decode_u32(1)
				for k in unacked.keys():
					if k <= upto:
						unacked.erase(k)

	static func _frame(kind: int, n: int, data: PackedByteArray) -> PackedByteArray:
		var p := PackedByteArray([kind, 0, 0, 0, 0])
		p.encode_u32(1, n)
		p.append_array(data)
		return p

	static func _put(ch: WebRTCDataChannel, packet: PackedByteArray) -> void:
		if ch.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
			ch.put_packet(packet)

	## Түр тасалдал (DISCONNECTED) нь өөрөө сэргэж болох тул зөвхөн бүрэн тасарсныг алдаа гэж үзнэ.
	func is_connected_to_peer() -> bool:
		var st := pc.get_connection_state()
		return reliable.get_ready_state() == WebRTCDataChannel.STATE_OPEN \
			and st != WebRTCPeerConnection.STATE_FAILED and st != WebRTCPeerConnection.STATE_CLOSED

	func close() -> void:
		reliable.close()
		fast.close()
		pc.close()
