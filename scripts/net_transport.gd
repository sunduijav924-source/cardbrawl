extends RefCounted
## Сүлжээний пакет дамжуулагч. NetSession нь зөвхөн send() / poll() / is_connected_to_peer() ашиглана.
##   Loopback: нэг процесс дотор хоёр талыг холбоно, хиймэл саатал, хэлбэлзэл, алдагдалтай (тест).
##   ENet: жинхэнэ сүлжээ (ENetMultiplayerPeer-ийн пакетийг шууд ашиглана, RPC-гүй).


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
