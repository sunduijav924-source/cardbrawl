extends RefCounted
## Rollback netcode. Хоёр компьютер ижил seed, ижил оролтоор ижил симуляц хийнэ.
##
## Frame бүрт: өөрийн оролтыг INPUT_DELAY frame-ийн дараах frame-д бичиж өрсөлдөгч рүү илгээнэ.
## Өрсөлдөгчийн оролт ирээгүй бол сүүлд мэдэгдсэн оролтоор таамаглаж урагшилна. Жинхэнэ оролт
## таамгаас өөр ирвэл тэр frame-ийн хадгалсан төлөв рүү буцаж (load_state) дахин тооцоолно.
##
## Хөзрийн үе, тоглоомын төгсгөл: зөвхөн хоёр талын оролт бүрэн мэдэгдсэн (баталгаажсан) frame дээр эхэлнэ.
## Тэр хүртэл хүлээнэ. Хөзрийн үед симуляц зогсож, хоёр тал сонголтоо сүлжээгээр солилцоно.
##
## Пакет: var_to_bytes(Array).
##   ["i", эхний frame, [оролтууд], ack]  ack = бид өрсөлдөгчийн оролтыг хэдэн frame хүртэл авсан
##   ["c", frame, checksum]              баталгаажсан төлөвийн checksum (desync илрүүлэх)
##   ["p", cursor, target]               хөзрийн үеийн сонголт
##   ["bye"]                             гарч байна

const FighterScript := preload("res://scripts/fighter.gd")
const CardPick := preload("res://scripts/card_pick.gd")

## Өөрийн оролт хэдэн frame-ийн дараа хэрэгжих вэ (rollback-ийг цөөлнө, 2 frame ≈ 33 мс).
const INPUT_DELAY := 2
## Өрсөлдөгчөөс хамгийн ихдээ хэдэн frame урагш таамаглах вэ. Хэтэрвэл хүлээнэ.
const MAX_PREDICTION := 8
## Нэг пакетэд илгээх хамгийн олон оролт.
const MAX_SEND := 64
const CHECKSUM_EVERY := 30

var main
var transport
## 0 = P1 (host), 1 = P2.
var side: int
## Өөрийн оролтыг уншина (анхдагч: P1-ийн товч). Тестэд солино.
var input_source: Callable = func() -> int: return FighterScript.read_local("p1_")
## Тестэд: хөзрийн үед өөрийн сонголтыг шууд батална.
var auto_pick := false

## frame → оролт. Tick n нь inputs[n]-ийг хэрэглэж main.frame-ийг n-ээс n+1 болгоно.
var local_inputs := {}
var remote_inputs := {}
## Таамагласан өрсөлдөгчийн оролт (жинхэнэ нь ирээгүй frame-үүд).
var predicted := {}
## Өрсөлдөгчийн оролт 0..remote_confirmed-1 бүгд мэдэгдсэн.
var remote_confirmed := 0
## Өрсөлдөгч бидний оролтыг хэд хүртэл авсан (ack).
var peer_ack := 0
var rollback_to := -1
## frame → тэр frame-ийн эхний төлөв (save_state).
var states := {}
var local_checks := {}
var remote_checks := {}
## Төлөв зөрсөн анхны frame. -1 бол зөрөөгүй.
var desync_frame := -1
var in_card_phase := false
var pending_pick = null
## Тулааны өмнөх хөзрийн сонголт: хоёр тал сонгож дуустал симуляц эхлэхгүй.
var drafting := false
var pending_draft = null
var picker = null
var ended := false
var disconnected := false
var stats := {"rollbacks": 0, "resimulated": 0, "stalls": 0}


func _init(main_, transport_, side_: int) -> void:
	main = main_
	transport = transport_
	side = side_
	for t in INPUT_DELAY:
		local_inputs[t] = 0


## main.gd-ийн _physics_process-оос frame бүрт дуудна.
func update() -> void:
	_receive()
	if not transport.is_connected_to_peer():
		disconnected = true
	if ended or disconnected or in_card_phase or drafting:
		_send_inputs()
		return
	_rollback_if_needed()
	_check_sync()
	if main.card_phase_due or main.game_over_due:
		# Төлөв бүрэн баталгаажсан үед л эхэлнэ (таамгаар эхэлбэл буцаах боломжгүй).
		if remote_confirmed >= main.frame:
			_start_event()
		else:
			stats["stalls"] += 1
			_send_inputs()
		return
	if main.frame - remote_confirmed >= MAX_PREDICTION:
		stats["stalls"] += 1
		_send_inputs()
		return
	# Rollback-ийн дараа нэг frame-д дахин ирж болно: аль хэдийн илгээсэн оролтыг өөрчлөхгүй.
	if not local_inputs.has(main.frame + INPUT_DELAY):
		local_inputs[main.frame + INPUT_DELAY] = input_source.call()
	_send_inputs()
	_simulate_tick()


func _simulate_tick() -> void:
	var n: int = main.frame
	states[n] = main.save_state()
	var mine: int = local_inputs.get(n, 0)
	var theirs: int
	if remote_inputs.has(n):
		theirs = remote_inputs[n]
		predicted.erase(n)
	else:
		theirs = remote_inputs.get(remote_confirmed - 1, 0)
		predicted[n] = theirs
	main.sim_tick([mine, theirs] if side == 0 else [theirs, mine])


func _rollback_if_needed() -> void:
	if rollback_to < 0:
		return
	var target: int = main.frame
	if rollback_to < target and states.has(rollback_to):
		main.load_state(states[rollback_to])
		FighterScript.silent = true
		# Засагдсан түүхэнд амь алдалт (хөзрийн үе) эсвэл төгсгөл гарвал тэнд зогсоно: цааших таамаг хүчингүй.
		while main.frame < target and not main.card_phase_due and not main.game_over_due:
			_simulate_tick()
			stats["resimulated"] += 1
		FighterScript.silent = false
		if main.frame < target:
			# Хуучин (буруу) түүхийн цааших төлөв, таамгийг устгана
			for n in predicted.keys():
				if n >= main.frame:
					predicted.erase(n)
			for n in states.keys():
				if n > main.frame:
					states.erase(n)
		stats["rollbacks"] += 1
	rollback_to = -1


func _receive() -> void:
	for data in transport.poll():
		var msg = bytes_to_var(data)
		if typeof(msg) != TYPE_ARRAY or msg.is_empty():
			continue
		match msg[0]:
			"i":
				var start: int = msg[1]
				var bits: Array = msg[2]
				peer_ack = maxi(peer_ack, int(msg[3]))
				for k in bits.size():
					var t: int = start + k
					if t < remote_confirmed or remote_inputs.has(t):
						continue
					remote_inputs[t] = bits[k]
					if predicted.has(t):
						if predicted[t] != bits[k] and (rollback_to < 0 or t < rollback_to):
							rollback_to = t
						predicted.erase(t)
				while remote_inputs.has(remote_confirmed):
					remote_confirmed += 1
			"c":
				remote_checks[msg[1]] = msg[2]
				_compare_check(msg[1])
			"p":
				pending_pick = msg[1]
				_apply_pending_pick()
			"d":
				pending_draft = msg[1]
				_apply_pending_draft()
			"bye":
				disconnected = true


func _send_inputs() -> void:
	var newest: int = main.frame + INPUT_DELAY
	var start: int = maxi(peer_ack, newest - MAX_SEND + 1)
	var bits: Array = []
	for t in range(start, newest + 1):
		if not local_inputs.has(t):
			break
		bits.append(local_inputs[t])
	transport.send(var_to_bytes(["i", start, bits, remote_confirmed]), false)


## Баталгаажсан frame-үүдийн checksum-ийг тооцож илгээнэ, хуучин төлөвийг устгана.
func _check_sync() -> void:
	var last := mini(remote_confirmed, main.frame)
	for n in states.keys():
		# states[n] нь n < main.frame үед л одоогийн түүхийнх (бусад нь дараа нь дахин бичигдэнэ)
		if n % CHECKSUM_EVERY == 0 and n <= last and n < main.frame and not local_checks.has(n):
			_record_check(n, hash(states[n]))
	# Хөзрийн үе эхлэх гэж байгаа frame-ийн төлөв хөзрийн үеийн дараа өөрчлөгдөнө (states-ээс тооцно).
	if last == main.frame and last % CHECKSUM_EVERY == 0 and not local_checks.has(last) \
			and not main.card_phase_due and not main.game_over_due:
		_record_check(last, main.checksum())
	# Симуляц хараахан хүрээгүй frame-ийн оролтыг устгахгүй (өрсөлдөгч урагш явж байж болно).
	var horizon: int = mini(remote_confirmed, main.frame) - 1
	for n in states.keys():
		if n < horizon:
			states.erase(n)
	for n in local_inputs.keys():
		if n < mini(peer_ack - 1, horizon):
			local_inputs.erase(n)
	for n in remote_inputs.keys():
		if n < horizon:
			remote_inputs.erase(n)


func _record_check(n: int, value: int) -> void:
	local_checks[n] = value
	transport.send(var_to_bytes(["c", n, value]), true)
	_compare_check(n)


func _compare_check(n: int) -> void:
	if local_checks.has(n) and remote_checks.has(n) and local_checks[n] != remote_checks[n]:
		if desync_frame < 0 or n < desync_frame:
			desync_frame = n
			push_warning("Онлайн төлөв зөрлөө (desync) frame %d" % n)


func _start_event() -> void:
	if main.game_over_due:
		ended = true
		main._end_game()
		return
	main.card_phase_due = false
	_card_phase()


func _card_phase() -> void:
	in_card_phase = true
	var losers: Array = main.fighters.filter(func(o): return o.state == FighterScript.State.DEAD)
	picker = main.new_picker()
	main.card_layer.add_child(picker)
	picker.start(main.fighters, losers, main.rng, -1, side)
	picker.local_confirmed.connect(func(choice):
		transport.send(var_to_bytes(["p", choice]), true))
	_apply_pending_pick()
	if auto_pick:
		picker.confirm_local_now()
	await picker.finished
	picker = null
	for o in losers:
		o.respawn(main.SPAWNS[o.player_id - 1] + Vector2(0, -120))
	in_card_phase = false


func _apply_pending_pick() -> void:
	if picker != null and pending_pick != null and not drafting:
		picker.apply_remote(pending_pick)
		pending_pick = null


## Тулааны өмнө хоёр тал хөзрөө сонгоно (сонголтоо солилцоно), дараа нь frame 0-оос эхэлнэ.
func start_draft() -> void:
	drafting = true
	picker = main.new_picker()
	main.card_layer.add_child(picker)
	picker.start(main.fighters, [], main.rng, -1, side, true)
	picker.local_confirmed.connect(func(choice):
		transport.send(var_to_bytes(["d", choice]), true))
	_apply_pending_draft()
	if auto_pick:
		picker.confirm_local_now()
	await picker.finished
	picker = null
	drafting = false


func _apply_pending_draft() -> void:
	if drafting and picker != null and pending_draft != null:
		picker.apply_remote(pending_draft)
		pending_draft = null


func close() -> void:
	transport.send(var_to_bytes(["bye"]), true)
	transport.close()
