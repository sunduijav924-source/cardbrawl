extends CharacterBody2D
## Нэг тулаанч: хөдөлгөөн, хөнгөн/хүнд цохилт, хаалт, damage %, stock.
## Бүх цохилтыг `moves` толь (Dictionary) тодорхойлно. Хөзрийн 3 суваг тусгай нүүдлүүдийг бичнэ.

signal died(fighter)
## Цохилт тусах бүрт (жинлүүрт): хэн, хэнээс, хэдэн %.
signal damaged(fighter, attacker, amount)
## Харагдах/сонсогдох эффект (effects.gd хүлээн авна): kind, байрлал, чиглэл, хүч 0..1, өнгө.
signal fx(kind, pos, dir, strength, color)
## Тусгай нүүдэл эхлэхэд болон амжилттай үйлчлэхэд гарах дүрслэл.
signal skill_used(fighter, card)
signal skill_impact(card, pos, dir)
## Cooldown-ы үед тусгай товч дарахад (үлдсэн секунд). Зөвхөн харагдах зүйл.
signal cooldown_denied(fighter, seconds)

const Cards := preload("res://scripts/cards.gd")
const CardEffects := preload("res://scripts/card_effects.gd")

enum State { NORMAL, ATTACK, HITSTUN, SHIELD, DEAD }

const RUN_SPEED := 340.0
const GROUND_ACCEL := 2800.0
const AIR_ACCEL := 1500.0
const GROUND_FRICTION := 2400.0
const AIR_FRICTION := 500.0
const GRAVITY := 1900.0
const MAX_FALL := 760.0
const FAST_FALL := 1050.0
const JUMP_VELOCITY := -640.0
const DOUBLE_JUMP_VELOCITY := -580.0
const MAX_JUMPS := 2
const HURT_SIZE := Vector2(36, 64)
const ONE_WAY_LAYER := 3
## Цохилтын хайрцгийг харуулах (тэнцвэр тааруулахад).
const SHOW_HITBOXES := false
const SPRITE_ACTIONS := ["idle", "run", "jump", "attack", "hurt", "shield"]
const RUN_SPRITE_SPEED := 40.0
const SHIELD_BREAK_STUN := 0.8
const DOUBLE_GAP := 0.05
## Цохилтын товч (heavy): TAP_TIME-ээс богино дарвал хөнгөн цохилт, удаан барьж тавибал хүнд цохилт.
## Хүнд цохилтын хүч = барьсан секунд × HOLD_POWER_PER_SEC (0.5с → ×0.75, 1с → ×1.5), HOLD_MAX (≈1.33с, ×2) хүртэл барина.
## Дээд хязгаар ×2: түүнээс их бол тусгай нүүдлээс хүчтэй болж хөзөр ач холбогдолгүй болдог.
## Шидэлт нь хүчний өсөлтийн HOLD_KB_SHARE-ийг л авна (×3 цохилт тайзны голоос шууд KO хийхгүйн тулд).
const TAP_TIME := 0.15
const HOLD_POWER_PER_SEC := 1.5
const HOLD_MAX := 2.0 / 1.5
const HOLD_KB_SHARE := 0.5
## «Өшөө» sigil-ээр хүчирхэгжсэн цохилт.
const EMPOWER_DAMAGE := 1.5
const EMPOWER_KB := 1.3
## Шидэлт = base_kb * KB_BASE + damage * kb_scale * KB_GROWTH * (1 + damage / KB_CURVE). Бага %-д сул, өндөр %-д хүчтэй
## байх тусам damage % (тэгэхээр хөзрийн хувь) илүү чухал болно.
## Хөзрийн тусгай чадварууд (data/cards.json-ийн move "kind"):
##   counter — бултах: цонхонд цохиулбал бултаж дайсны ард гарна, дайсан ухаан алдана
##   shell — хясаанд нуугдах: active хугацаанд ямар ч цохилт нэвтрэхгүй, цохисон хүн ухарна
##   charge — товчийг барьж хүч цуглуулах (max_charge секунд, хүч 2 дахин хүртэл)
## Бусад туг: refresh_jump — агаарын үсрэлтийг сэргээнэ, armor — нүүдлийн үед шидэгдэхгүй,
## up_vel — дээш сувагт тавигдсан үеийн хурд (vel-ийн оронд).
## ground_rise + rise_time — газраас хэрэглэвэл эхлээд энэ хурдаар өндөр нисэж гараад (rise_time секунд), дараа нь
## нүүдэл эхэлнэ (Шонхор: нисэж гараад доош шумбаж цавчина). Агаарт бол шууд нүүдэл.
## Sigil-ийн бүх нөлөө: scripts/card_effects.gd.
const COUNTER_DAMAGE := 8.0
const COUNTER_STUN := 0.6
const SHELL_PUSH := 280.0
## Цохилт тусахад хоёр талыг богино хугацаанд царцаана (хүч их байх тусам урт).
const HITSTOP_MIN := 0.04
const HITSTOP_MAX := 0.13
const KB_BASE := 0.4
const KB_GROWTH := 1.3
## Хувь өсөх тусам шидэлт хурдсан өснө: хувийн хэсэг × (1 + хувь / KB_CURVE). 50% → ×1.4, 100% → ×1.8, 150% → ×2.2.
## Ингэснээр бага хувьд бараг нисэхгүй, өндөр хувьд мэдэгдэхүйц хол нисдэг (хувь тоглоомын гол утга болно).
const KB_CURVE := 125.0
## Шидэгдсэний дараах мэдээ алдалт (юу ч хийж чадахгүй): kb / HITSTUN_DIV, HITSTUN_MIN..HITSTUN_MAX.
## Өмнө нь 0.7с (+ уур хилэн 0.35с) байсан тул дунд %-д ч хариу үйлдэлгүй тайзнаас нисдэг байв.
const HITSTUN_DIV := 1000.0
const HITSTUN_MIN := 0.15
const HITSTUN_MAX := 0.5
## Жинлүүрийн «+20%» сайжруулалт нэг хөзөрт хамгийн ихдээ хэд хуримтлагдах (хожиж яваа тал хэт хүчтэй болохгүйн тулд).
const MAX_UPGRADES := 2
## Хоёр тулаанч давхарлахгүйн тулд бие биеэсээ зөөлөн түлхэнэ.
const PUSH_DISTANCE := 36.0
const PUSH_SPEED := 150.0
## Сайжруулалт бүр хөзрийн нүүдлийн damage-ийг хэдэн хувиар нэмэх вэ (зардал нь хэвээр).
const UPGRADE_POWER := 0.2

var moves: Dictionary = {
	"light": {
		"startup": 0.07, "active": 0.12, "recovery": 0.14,
		"damage": 4.0, "base_kb": 230.0, "kb_scale": 3.2, "angle": -30.0,
		"size": Vector2(48, 36), "offset": Vector2(40, -4),
	},
	"heavy": {
		"startup": 0.24, "active": 0.12, "recovery": 0.32,
		"damage": 12.0, "base_kb": 380.0, "kb_scale": 6.5, "angle": -42.0,
		"size": Vector2(64, 52), "offset": Vector2(48, -2),
	},
}

## Нэг frame-ийн оролт битээр (rollback-д хадгалж, сүлжээгээр илгээхэд хялбар).
const BTN_LEFT := 1
const BTN_RIGHT := 2
const BTN_JUMP := 4
const BTN_DOWN := 8
const BTN_HEAVY := 32
const BTN_SHIELD := 64
const BTN_SPECIAL := 128
const BUTTONS := {"left": BTN_LEFT, "right": BTN_RIGHT, "jump": BTN_JUMP, "down": BTN_DOWN,
	"heavy": BTN_HEAVY, "shield": BTN_SHIELD, "special": BTN_SPECIAL}

## true үед эффект (fx) гаргахгүй: rollback-ийн дахин тооцоолол дээр давхар эффект гарахгүйн тулд.
static var silent := false

var player_id: int = 1
## Цохилтын дараалал: нэг tick дотор тусах цохилтыг хоёр тал зэрэг цохивол боловсруулах дарааллаас
## хамаарахгүйн тулд дараагийн tick-ийн эхэнд (`resolve_hits`) бүгдийг зэрэг хэрэглэнэ. main.gd өгнө.
var hit_queue: Array = []
## Энэ frame-ийн ба өмнөх frame-ийн оролт (BTN_* битүүд).
var input_bits: int = 0
var prev_bits: int = 0
## Газар дээр байгаа эсэх (move_and_slide-ийн дараа). Rollback-д хадгалагдана.
var grounded: bool = false

var prefix: String = "p1_"
var body_color: Color = Color.CORNFLOWER_BLUE
## assets/fighters/<sprite_name>_<action>.png. Зураг байхгүй бол өнгөт тэгш өнцөгт зурна.
var sprite_name: String = "p1"
var sprites: Dictionary = {}
## Төрх (SKINS-ийн индекс): зураг, өнгөний modulate, UI-ийн өнгө. Зөвхөн харагдах зүйл.
var skin: int = 0
var skin_tint: Color = Color.WHITE
var blast_rect: Rect2 = Rect2(-250, -350, 1780, 1350)
var opponents: Array = []

var damage: float = 0.0
## Өөрийн сувгийн 3 хөзрийн нийт хувь («үнэ»). Энэ нь **өөрийн** эхлэх damage (унах хувь) болно:
## үнэтэй хөзөр = эхнээсээ эмзэг. HUD-д энэ damage дайсны «Унагах» хэсэгт гарна.
var card_cost: float = 0.0
## Амь бүрийн эхлэх damage = өөрийн хөзрийн нийт хувь.
var start_damage: float:
	get:
		return card_cost
var stocks: int = 3
var facing: int = 1
var state: State = State.NORMAL

var jumps_left: int = MAX_JUMPS
## Агаарт дээш нүүдэл ашигласан эсэх. Газарт буух эсвэл цохиулах хүртэл дахин ашиглахгүй.
var air_up_used: bool = false
## Агаарт хажуугийн тусгай чадвар (A/D + тусгай) ашигласан эсэх: үсэрсний дараа комбо болгон агаарт нэг удаа.
## Газарт буух, цохиулах, дахин төрөх үед сэргэнэ (Туулай зэрэг дээш үсэрдэг хөзрийг хажуу сувагт тавьж агаарт
## дахин дахин дээш гарахаас сэргийлнэ).
var air_side_used: bool = false
var fast_fall: bool = false
var invuln: float = 0.0
## Цохилтын түр зогсолтын үлдсэн хугацаа. > 0 үед тулаанч царцана.
var hitstop: float = 0.0
var was_on_floor: bool = true
## Тулаан дууссаны дараа ялагч баярлана (зөвхөн харагдах байдал, симуляцид нөлөөгүй).
var celebrating := false
var anim_clock: float = 0.0
var hit_flash: float = 0.0
var hitstun_time: float = 0.0
var drop_timer: float = 0.0
var attack_name: String = ""
var attack_time: float = 0.0
var attack_active: bool = false
var attack_card: Dictionary = {}
var attack_passes: int = 1
var hit_targets: Array = []
## Цохилтын товчийг барьж буй хугацаа (-1 = бариагүй) ба одоогийн цохилтын хүч (1 = энгийн).
var heavy_hold: float = -1.0
var attack_power: float = 1.0
## ground_rise нүүдлийн өмнөх нисэлтийн үлдсэн хугацаа.
var attack_rise: float = 0.0
## «Өшөө» sigil-ээр (амжилттай бултсаны дараа) дараагийн нүүдэл хүчтэй. attack_empowered = одоогийн нүүдэл хүчтэй эсэх.
var empowered: bool = false
var attack_empowered: bool = false
## Хүч цуглуулсан хугацаа (charge нүүдэл).
var charge_time: float = 0.0
## Хорын үлдсэн хугацаа ба дараагийн хор хүртэлх хуримтлал.
var poison_time: float = 0.0
var poison_acc: float = 0.0
## Сувгийн тусгай нүүдлийн хүлээх хугацаа (CardEffects.cooldown). Дээш суваг агаарт буцахад нэг удаа хамаарахгүй.
var slot_cd: Array = [0.0, 0.0, 0.0]
## «Хурдан»: гүйлт хурдан байх үлдсэн хугацаа. «Хүчтэй шидэлт»: газар мөргөвөл damage авах цонх.
var haste_time: float = 0.0
var slam_time: float = 0.0

## Cards.Slot индексээр (дунд, хажуу, дээш). hand = deck-ийн сувагт ороогүй хөзрүүд.
var slots: Array = [{}, {}, {}]
var hand: Array = []


## Хөзрийг сувагт тавьж, түүний нүүдлийг `moves`-д бичээд нийт хувийг дахин тооцно.
func set_slot(slot: int, card: Dictionary) -> void:
	slots[slot] = card
	var move: Dictionary = Cards.MOVES[card["move"]]
	var ups := int(card.get("upgrades", 0))
	if ups > 0 and move.has("damage"):
		move = move.duplicate()
		move["damage"] = float(move["damage"]) * (1.0 + UPGRADE_POWER * ups)
	moves[Cards.SLOT_MOVES[slot]] = move
	card_cost = float(Cards.total_cost(slots))


## Гараас (эсвэл шинээр) авсан хөзрийг төрлийн сувагт нь тавьж, хуучныг гарт буцаана.
func swap_in(card: Dictionary) -> void:
	var slot: int = card["slot"]
	var old: Dictionary = slots[slot]
	hand = hand.filter(func(c): return c["id"] != card["id"])
	if not old.is_empty():
		hand.append(old)
	set_slot(slot, card)


## Жинлүүрийн шагнал: хамгийн үнэтэй сувгийн хөзрийн нүүдлийг UPGRADE_POWER-оор хүчтэй болгоно. Хөзөр байхгүй бол {}.
func upgrade_card() -> Dictionary:
	var best := -1
	for i in slots.size():
		if int(slots[i].get("cost", 0)) > 0 and int(slots[i].get("upgrades", 0)) < MAX_UPGRADES \
				and (best < 0 or slots[i]["cost"] > slots[best]["cost"]):
			best = i
	if best < 0:
		return {}
	var card: Dictionary = slots[best]
	card["upgrades"] = int(card.get("upgrades", 0)) + 1
	set_slot(best, card)
	return card


## Rollback: симуляцид нөлөөлөх бүх төлөв. Харагдах зүйлс (зураг, эффект) орохгүй.
func save_state() -> Dictionary:
	return {
		"pos": global_position, "vel": velocity, "grounded": grounded, "was_on_floor": was_on_floor,
		"damage": damage, "stocks": stocks, "facing": facing, "state": state, "visible": visible,
		"jumps": jumps_left, "air_up": air_up_used, "air_side": air_side_used, "fast_fall": fast_fall,
		"invuln": invuln, "hitstop": hitstop, "hit_flash": hit_flash, "hitstun": hitstun_time,
		"drop": drop_timer, "drop_mask": get_collision_mask_value(ONE_WAY_LAYER),
		"attack": attack_name, "attack_t": attack_time, "attack_on": attack_active,
		"attack_card": attack_card.duplicate(true), "passes": attack_passes,
		"targets": hit_targets.map(func(o): return o.player_id),
		"charge": charge_time, "poison": poison_time, "poison_acc": poison_acc,
		"heavy_hold": heavy_hold, "attack_power": attack_power, "empowered": empowered, "attack_emp": attack_empowered,
		"slot_cd": slot_cd.duplicate(), "haste": haste_time, "slam": slam_time, "rise": attack_rise,
		"slots": slots.duplicate(true), "hand": hand.duplicate(true), "bits": input_bits, "prev_bits": prev_bits,
	}


func load_state(st: Dictionary) -> void:
	global_position = st["pos"]
	velocity = st["vel"]
	grounded = st["grounded"]
	was_on_floor = st["was_on_floor"]
	damage = st["damage"]
	stocks = st["stocks"]
	facing = st["facing"]
	state = st["state"]
	visible = st["visible"]
	jumps_left = st["jumps"]
	air_up_used = st["air_up"]
	air_side_used = st["air_side"]
	fast_fall = st["fast_fall"]
	invuln = st["invuln"]
	hitstop = st["hitstop"]
	hit_flash = st["hit_flash"]
	hitstun_time = st["hitstun"]
	drop_timer = st["drop"]
	set_collision_mask_value(ONE_WAY_LAYER, st["drop_mask"])
	attack_name = st["attack"]
	attack_time = st["attack_t"]
	attack_active = st["attack_on"]
	attack_card = st["attack_card"].duplicate(true)
	attack_passes = st["passes"]
	hit_targets = opponents.filter(func(o): return st["targets"].has(o.player_id))
	charge_time = st["charge"]
	poison_time = st["poison"]
	poison_acc = st["poison_acc"]
	heavy_hold = st["heavy_hold"]
	attack_power = st["attack_power"]
	empowered = st["empowered"]
	attack_empowered = st["attack_emp"]
	slot_cd = st["slot_cd"].duplicate()
	haste_time = st["haste"]
	slam_time = st["slam"]
	attack_rise = st["rise"]
	var saved_slots: Array = st["slots"].duplicate(true)
	for i in saved_slots.size():
		if not saved_slots[i].is_empty():
			set_slot(i, saved_slots[i])
	hand = st["hand"].duplicate(true)
	input_bits = st["bits"]
	prev_bits = st["prev_bits"]


func has_slot_sigil(sigil: String) -> bool:
	return slots.any(func(c): return Cards.has_sigil(c, sigil))


## Хөзрийн дэлгэц дээр сонгох төрхүүд: assets/fighters/skin<N>_<action>.png (tools/slice_skins.py-ээр
## «Зургаан үнэгэн дайчны пиксел арт хүснэгт»-ээс хэрчсэн), skin<N>_portrait.png = хөзрийн дэлгэцийн том зураг.
## color: HUD, эффектийн өнгө. tint: зурагт үржүүлэх өнгө (шинэ зургууд өөрсдөө өнгөтэй тул цагаан).
const SKINS := [
	{"name": "Баатар", "sprite": "skin1", "tint": Color(1, 1, 1), "color": Color("e8593c")},
	{"name": "Сүүдэр алуурчин", "sprite": "skin2", "tint": Color(1, 1, 1), "color": Color("b05ce0")},
	{"name": "Мөсөн хамгаалагч", "sprite": "skin3", "tint": Color(1, 1, 1), "color": Color("4fa3e8")},
	{"name": "Хааны баатар", "sprite": "skin4", "tint": Color(1, 1, 1), "color": Color("e8b93c")},
	{"name": "Ойн анчин", "sprite": "skin5", "tint": Color(1, 1, 1), "color": Color("6fae4a")},
	{"name": "Лаавын дайчин", "sprite": "skin6", "tint": Color(1, 1, 1), "color": Color("ff8a1a")},
]
## Анхдагч төрх: P1 = Баатар, P2 = Мөсөн хамгаалагч.
const DEFAULT_SKINS := [0, 2]


func set_skin(i: int) -> void:
	skin = posmod(i, SKINS.size())
	var s: Dictionary = SKINS[skin]
	sprite_name = s["sprite"]
	skin_tint = s["tint"]
	body_color = s["color"]
	_load_sprites()
	queue_redraw()


func _load_sprites() -> void:
	sprites = {}
	for a in SPRITE_ACTIONS:
		var path := "res://assets/fighters/%s_%s.png" % [sprite_name, a]
		if ResourceLoader.exists(path):
			sprites[a] = load(path)


func _ready() -> void:
	# Газрын «snap» нь өмнөх frame-ийн далд төлөвөөс хамаардаг тул rollback-д унтраана (тайз тэгш тул хэрэггүй).
	floor_snap_length = 0.0
	collision_layer = 2
	collision_mask = 1 | 4
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = HURT_SIZE
	shape.shape = rect
	add_child(shape)
	_load_sprites()


## Тухайн frame-ийн оролтыг өгнө (main.gd нь sim_step-ийн өмнө дуудна).
func set_input(bits: int) -> void:
	prev_bits = input_bits
	input_bits = bits


func _held(btn: int) -> bool:
	return input_bits & btn != 0


func _tapped(btn: int) -> bool:
	return input_bits & btn != 0 and prev_bits & btn == 0


func _axis() -> float:
	return float(_held(BTN_RIGHT)) - float(_held(BTN_LEFT))


## Гараас (эсвэл controller-оос) уншсан оролт: prefix = "p1_" эсвэл "p2_".
static func read_local(input_prefix: String) -> int:
	var bits := 0
	for name in BUTTONS:
		if Input.is_action_pressed(input_prefix + name):
			bits |= BUTTONS[name]
	return bits


## Нэг frame-ийн симуляц. main.gd дуудна (Node-ийн _physics_process биш), тиймээс rollback-ийн үед
## нэг physics frame дотор олон удаа дуудаж болно.
func sim_step(delta: float) -> void:
	if state == State.DEAD:
		return
	if hitstop > 0.0:
		hitstop -= delta
		return
	var fall_speed := velocity.y
	invuln = maxf(invuln - delta, 0.0)
	hit_flash = maxf(hit_flash - delta, 0.0)
	_tick_poison(delta)
	for i in slot_cd.size():
		slot_cd[i] = maxf(slot_cd[i] - delta, 0.0)
	haste_time = maxf(haste_time - delta, 0.0)
	slam_time = maxf(slam_time - delta, 0.0)
	_update_drop_through(delta)
	match state:
		State.NORMAL:
			_state_normal(delta)
		State.ATTACK:
			_state_attack(delta)
		State.HITSTUN:
			_state_hitstun(delta)
		State.SHIELD:
			_state_shield(delta)
	_push_apart(delta)
	move_and_slide()
	grounded = is_on_floor()
	if grounded and not was_on_floor:
		CardEffects.on_land(self, fall_speed)
	if grounded and not was_on_floor and fall_speed > 250.0:
		_fx("land", _feet(), 0.0, clampf(fall_speed / MAX_FALL, 0.0, 1.0), Color.WHITE)
	was_on_floor = grounded
	if grounded:
		jumps_left = MAX_JUMPS
		fast_fall = false
		air_up_used = false
		air_side_used = false
	if not blast_rect.has_point(global_position):
		_die()


func _process(_delta: float) -> void:
	queue_redraw()


func _apply_gravity(delta: float) -> void:
	var cap := FAST_FALL if fast_fall else MAX_FALL
	velocity.y = minf(velocity.y + GRAVITY * delta, cap)


func _update_drop_through(delta: float) -> void:
	if drop_timer > 0.0:
		drop_timer -= delta
		if drop_timer <= 0.0:
			set_collision_mask_value(ONE_WAY_LAYER, true)


func _state_normal(delta: float) -> void:
	# Цохилтын товч: барьж байх үед хөдлөхгүй (хүч цуглуулна), тавихад цохино
	if heavy_hold < 0.0 and _tapped(BTN_HEAVY):
		heavy_hold = 0.0
	if heavy_hold >= 0.0:
		if _held(BTN_HEAVY) and heavy_hold < HOLD_MAX:
			heavy_hold = minf(heavy_hold + delta, HOLD_MAX)
		else:
			var held := heavy_hold
			heavy_hold = -1.0
			if held < TAP_TIME:
				_start_attack("light")
			else:
				_start_attack("heavy")
				attack_power = held * HOLD_POWER_PER_SEC
			_apply_gravity(delta)
			return
	var charging := heavy_hold >= TAP_TIME
	var dir: float = 0.0 if charging else _axis()
	var on_floor := grounded
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1
		var accel := GROUND_ACCEL if on_floor else AIR_ACCEL
		var speed := RUN_SPEED * (CardEffects.HASTE_SPEED if haste_time > 0.0 else 1.0)
		velocity.x = move_toward(velocity.x, dir * speed, accel * delta)
	else:
		var fr := GROUND_FRICTION if on_floor else AIR_FRICTION
		velocity.x = move_toward(velocity.x, 0.0, fr * delta)

	# Тусгай нүүдлийг үсрэлтээс өмнө шалгана: үсрэх + тусгай = дээш нүүдэл.
	if not charging and _tapped(BTN_SPECIAL) and not _held(BTN_SHIELD) \
			and _try_special(on_floor):
		_apply_gravity(delta)
		return

	if _tapped(BTN_JUMP):
		# Ирмэгээс алхаж унасан бол газрын үсрэлтийг алдсан гэж үзнэ
		if not on_floor and jumps_left == MAX_JUMPS:
			jumps_left = MAX_JUMPS - 1
		if jumps_left > 0:
			velocity.y = JUMP_VELOCITY if on_floor else DOUBLE_JUMP_VELOCITY
			jumps_left -= 1
			_fx("jump", _feet(), 0.0, 0.6 if on_floor else 0.3, Color.WHITE)
			fast_fall = false

	if _tapped(BTN_DOWN):
		if on_floor:
			drop_timer = 0.2
			set_collision_mask_value(ONE_WAY_LAYER, false)
		elif velocity.y > 0.0:
			fast_fall = true

	if not charging and heavy_hold < 0.0 and on_floor and _held(BTN_SHIELD):
		state = State.SHIELD
	_apply_gravity(delta)


func _state_shield(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, GROUND_FRICTION * delta)
	_apply_gravity(delta)
	if not _held(BTN_SHIELD) or not grounded:
		state = State.NORMAL


## Чиглэл → суваг: үсрэх товч дарсан = дээш, зүүн/баруун = хажуу, бусад = дунд.
## Агаарт зөвхөн «агаарт» sigil-тэй хөзөр, эсвэл дээш (тайз руу буцах) нүүдэл ашиглагдана.
func _try_special(on_floor: bool) -> bool:
	var slot: int = Cards.Slot.NEUTRAL
	if _held(BTN_JUMP):
		slot = Cards.Slot.UP
	elif _axis() != 0.0:
		slot = Cards.Slot.SIDE
	var card: Dictionary = slots[slot]
	if card.is_empty():
		return false
	# Агаарт: дээш (W + тусгай) ба хажуу (A/D + тусгай, үсрэх товч барихгүй үед) сувгийг ашиглана.
	# Дунд суваг агаарт зөвхөн «Агаарт» sigil-тэй хөзөрт.
	if not on_floor and slot == Cards.Slot.NEUTRAL and not CardEffects.airborne_ok(card):
		return false
	var air_side: bool = not on_floor and slot == Cards.Slot.SIDE
	if air_side and air_side_used:
		return false
	# Cooldown: дээш суваг агаарт (тайз руу буцах) нэг удаа cooldown-оос үл хамааран ашиглагдана
	var recovery: bool = not on_floor and slot == Cards.Slot.UP
	if slot_cd[slot] > 0.0 and not recovery:
		# Cooldown: юу ч болохгүй мэт санагдахгүйн тулд үлдсэн секундийг харуулна
		if not silent:
			cooldown_denied.emit(self, slot_cd[slot])
		return false
	if recovery:
		if air_up_used:
			return false
		air_up_used = true
	if air_side:
		air_side_used = true
	slot_cd[slot] = CardEffects.cooldown(card)
	_start_attack(Cards.SLOT_MOVES[slot], card)
	CardEffects.on_attack_start(self, card)
	if not silent:
		skill_used.emit(self, card)
	return true


func _start_attack(move_name: String, card: Dictionary = {}) -> void:
	var dir: float = _axis()
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1
	attack_name = move_name
	attack_card = card
	attack_passes = CardEffects.passes(card)
	attack_empowered = empowered
	empowered = false
	attack_power = 1.0
	attack_time = 0.0
	attack_active = false
	charge_time = 0.0
	hit_targets.clear()
	state = State.ATTACK
	attack_rise = 0.0
	var m: Dictionary = moves[move_name]
	if grounded and m.has("ground_rise"):
		var rise: Vector2 = m["ground_rise"]
		velocity = Vector2(rise.x * facing, rise.y)
		attack_rise = float(m.get("rise_time", 0.4))
		_fx("jump", _feet(), 0.0, 1.0, Color.WHITE)
		return
	_fx("swing", global_position, facing, clampf(float(m["damage"]) / 16.0, 0.2, 1.0), Color.WHITE)


func _startup(m: Dictionary) -> float:
	return float(m["startup"]) * CardEffects.startup_mult(attack_card)


func _is_armored() -> bool:
	if state != State.ATTACK or not CardEffects.armored(attack_card, moves[attack_name]):
		return false
	var m: Dictionary = moves[attack_name]
	return attack_time < _startup(m) + float(m["active"])


func _state_attack(delta: float) -> void:
	var m: Dictionary = moves[attack_name]
	# Нүүдлийн өмнөх нисэлт (ground_rise): дээш гарах хооронд цохилт идэвхгүй, дуусахад нүүдэл эхэлнэ
	if attack_rise > 0.0:
		attack_rise -= delta
		_apply_gravity(delta)
		if attack_rise <= 0.0:
			_fx("swing", global_position, facing, clampf(float(m["damage"]) / 16.0, 0.2, 1.0), Color.WHITE)
		return
	var startup := _startup(m)
	var active: float = m["active"]
	var recovery: float = m["recovery"]
	var prev_time := attack_time
	var kind: String = m.get("kind", "")
	# Хүч цуглуулах: товчийг барьж байхад бэлтгэл үргэлжилнэ
	if kind == "charge" and prev_time < startup and _held(BTN_SPECIAL) and charge_time < float(m.get("max_charge", 1.0)):
		charge_time += delta
		velocity.x = move_toward(velocity.x, 0.0, GROUND_FRICTION * delta)
		_apply_gravity(delta)
		return
	attack_time += delta
	if m.get("refresh_jump", false) and prev_time < startup and attack_time >= startup:
		jumps_left = maxi(jumps_left, 1)
	if m.has("vel") and prev_time < startup and attack_time >= startup:
		# up_vel: дээш сувагт тавигдсан үед өөр хурд (үсэрдэг амьтад өндөр үсэрнэ)
		var v: Vector2 = m["up_vel"] if attack_name == "special_up" and m.has("up_vel") else m["vel"]
		velocity.x = v.x * facing
		if v.y != 0.0:
			velocity.y = v.y

	attack_active = attack_time >= startup and attack_time < startup + active
	if attack_active and m.get("sustain", false):
		velocity.x = m["vel"].x * facing
	elif attack_name == "special_up" and not grounded:
		# Сэргэлт: дээш нүүдлийн үед агаарт зүүн/баруун удирдана
		var dir: float = _axis()
		velocity.x = move_toward(velocity.x, dir * RUN_SPEED, AIR_ACCEL * delta)
	else:
		var fr := GROUND_FRICTION if grounded else AIR_FRICTION
		velocity.x = move_toward(velocity.x, 0.0, fr * delta)
	_apply_gravity(delta)
	if attack_active and kind != "counter" and kind != "shell":
		_hit_check(m)
	# «Хоёр дахин»: идэвхтэй хэсэг дуусахад нүүдлийг startup-ийн өмнөөс нэг удаа давтана.
	if attack_time >= startup + active and attack_passes > 1:
		attack_passes -= 1
		attack_time = startup - DOUBLE_GAP
		hit_targets.clear()
	elif attack_time >= startup + active + recovery:
		state = State.NORMAL
		attack_name = ""
		attack_active = false


func _hit_check(m: Dictionary) -> void:
	var box := _hitbox_world_rect(m)
	for opp in opponents:
		if opp.state == State.DEAD or hit_targets.has(opp):
			continue
		if box.intersects(opp.hurt_rect()):
			hit_targets.append(opp)
			hit_queue.append([opp, self, m])


## Хүч цуглуулсны үржвэр (1..2).
func charge_mult() -> float:
	if attack_name == "" or moves[attack_name].get("kind", "") != "charge":
		return 1.0
	return 1.0 + charge_time / float(moves[attack_name].get("max_charge", 1.0))


func _move_kind() -> String:
	return moves[attack_name].get("kind", "") if state == State.ATTACK and attack_name != "" else ""


## Бултах цонх (нүүдэл эхэлснээс хойш active секунд).
func _is_countering() -> bool:
	return _move_kind() == "counter" and attack_time < float(moves[attack_name]["active"])


## Хясаанд нуугдсан үед цохилт нэвтрэхгүй.
func _is_shelled() -> bool:
	if _move_kind() != "shell":
		return false
	var m: Dictionary = moves[attack_name]
	return attack_time >= _startup(m) and attack_time < _startup(m) + float(m["active"])


func _tick_poison(delta: float) -> void:
	if poison_time <= 0.0:
		return
	poison_time -= delta
	poison_acc += delta
	if poison_acc >= CardEffects.POISON_TICK:
		poison_acc -= CardEffects.POISON_TICK
		damage += CardEffects.POISON_DAMAGE
	if poison_time <= 0.0:
		poison_time = 0.0
		poison_acc = 0.0


## Бултах амжилттай: цохилтоос бултаж дайсны ард гарна, дайсан ухаан алдаж damage авна.
func _counter(attacker) -> void:
	global_position.x = attacker.global_position.x - attacker.facing * 54.0
	facing = attacker.facing
	state = State.NORMAL
	attack_name = ""
	attack_active = false
	invuln = maxf(invuln, 0.2)
	attacker.damage += COUNTER_DAMAGE
	attacker.damaged.emit(attacker, self, COUNTER_DAMAGE)
	attacker.state = State.HITSTUN
	attacker.hitstun_time = COUNTER_STUN
	attacker.attack_name = ""
	attacker.attack_active = false
	attacker.velocity = Vector2(-attacker.facing * 120.0, -120.0)
	attacker.hit_flash = 0.2
	CardEffects.on_counter(self, attack_card)
	_skill_impact(attacker.global_position)
	_fx("break", attacker.global_position, facing, 0.8, Color.WHITE)
	_freeze_both(attacker, HITSTOP_MAX)


func _state_hitstun(delta: float) -> void:
	hitstun_time -= delta
	var fr := 700.0 if grounded else 120.0
	velocity.x = move_toward(velocity.x, 0.0, fr * delta)
	_apply_gravity(delta)
	if hitstun_time <= 0.0:
		state = State.NORMAL


## Босоо түвшинд давхцсан өрсөлдөгчөөс хөндийрнө. Шидэгдэж байгаа тулаанчийг түлхэхгүй.
func _push_apart(delta: float) -> void:
	if state == State.HITSTUN:
		return
	for opp in opponents:
		if opp.state == State.DEAD or opp.state == State.HITSTUN:
			continue
		var dx: float = global_position.x - opp.global_position.x
		if absf(dx) >= PUSH_DISTANCE or absf(global_position.y - opp.global_position.y) >= HURT_SIZE.y * 0.8:
			continue
		# Яг давхцсан бол тоглогчийн дугаараар чиглэлийг тогтооно
		var dir := signf(dx) if dx != 0.0 else (1.0 if player_id == 1 else -1.0)
		var depth := 1.0 - absf(dx) / PUSH_DISTANCE
		global_position.x += dir * PUSH_SPEED * (0.4 + depth) * delta


func _fx(kind: String, pos: Vector2, dir: float, strength: float, color: Color) -> void:
	if not silent:
		fx.emit(kind, pos, dir, strength, color)


func _skill_impact(pos: Vector2) -> void:
	if not silent and not attack_card.is_empty():
		skill_impact.emit(attack_card, pos, facing)


func _feet() -> Vector2:
	return global_position + Vector2(0, HURT_SIZE.y / 2.0)


func hurt_rect() -> Rect2:
	return Rect2(global_position - HURT_SIZE / 2.0, HURT_SIZE)


func _hitbox_local_rect(m: Dictionary) -> Rect2:
	var size: Vector2 = m["size"]
	var off: Vector2 = m["offset"]
	return Rect2(Vector2(off.x * facing, off.y) - size / 2.0, size)


func _hitbox_world_rect(m: Dictionary) -> Rect2:
	var local := _hitbox_local_rect(m)
	return Rect2(global_position + local.position, local.size)


## Дараалсан цохилтуудыг зэрэг хэрэглэж дарааллыг хоосолно.
static func resolve_hits(queue: Array) -> void:
	var hits := queue.duplicate()
	queue.clear()
	for h in hits:
		if is_instance_valid(h[0]) and is_instance_valid(h[1]):
			h[0].take_hit(h[1], h[2])


func take_hit(attacker, m: Dictionary) -> void:
	if invuln > 0.0 or state == State.DEAD:
		return
	if _is_countering():
		_counter(attacker)
		return
	if _is_shelled():
		# Хясаа: юу ч нэвтрэхгүй, цохисон хүн ухарна
		attacker.velocity.x = -attacker.facing * SHELL_PUSH
		_skill_impact(global_position)
		hit_flash = 0.05
		_fx("block", global_position + Vector2(attacker.facing * -14.0, -6.0), attacker.facing, 0.5, Color.WHITE)
		_freeze_both(attacker, HITSTOP_MIN)
		return
	var card: Dictionary = attacker.attack_card
	if state == State.SHIELD:
		if CardEffects.breaks_guard(card):
			_break_shield()
			attacker._skill_impact(global_position)
			_fx("break", global_position, attacker.facing, 1.0, Color.WHITE)
			_freeze_both(attacker, HITSTOP_MAX)
			return
		velocity.x = attacker.facing * 180.0
		hit_flash = 0.05
		_fx("block", global_position + Vector2(attacker.facing * -14.0, -6.0), attacker.facing, 0.4, Color.WHITE)
		_freeze_both(attacker, HITSTOP_MIN)
		return
	var dealt: float = float(m["damage"]) * (EMPOWER_DAMAGE if attacker.attack_empowered else 1.0) * attacker.charge_mult() \
		* attacker.attack_power * CardEffects.damage_mult(card)
	damage += dealt
	attacker._skill_impact(global_position)
	damaged.emit(self, attacker, dealt)
	CardEffects.on_hit(attacker, self, card)
	if _is_armored():
		hit_flash = 0.12
		_fx("hit", global_position, attacker.facing, 0.3, body_color.lightened(0.5))
		_freeze_both(attacker, HITSTOP_MIN)
		return
	var kb: float = knockback(m, damage) * attacker.charge_mult()
	kb *= CardEffects.kb_mult(card)
	if attacker.attack_empowered:
		kb *= EMPOWER_KB
	kb *= 1.0 + (attacker.attack_power - 1.0) * HOLD_KB_SHARE
	var ang: float = deg_to_rad(float(m["angle"]))
	velocity = Vector2(cos(ang) * attacker.facing, sin(ang)) * kb
	hitstun_time = clampf(kb / HITSTUN_DIV, HITSTUN_MIN, HITSTUN_MAX)
	state = State.HITSTUN
	heavy_hold = -1.0
	air_up_used = false
	air_side_used = false
	attack_name = ""
	attack_active = false
	hit_flash = 0.12
	fast_fall = false
	CardEffects.after_launch(attacker, self, card)
	var strength := clampf(kb / 1100.0, 0.15, 1.0)
	_fx("hit", global_position, attacker.facing, strength, body_color.lightened(0.55))
	_freeze_both(attacker, lerpf(HITSTOP_MIN, HITSTOP_MAX, strength))


## Цохилт тусахад цохисон ба цохиулсан хоёрыг хамт царцаана.
## Шидэлтийн хүч (хурд, px/с): нүүдлийн суурь + одоогийн хувиас хурдсан өсөх хэсэг.
static func knockback(m: Dictionary, dmg: float) -> float:
	return float(m["base_kb"]) * KB_BASE + dmg * float(m["kb_scale"]) * KB_GROWTH * (1.0 + dmg / KB_CURVE)


func _freeze_both(attacker, duration: float) -> void:
	hitstop = duration
	attacker.hitstop = duration


func _break_shield() -> void:
	state = State.HITSTUN
	hitstun_time = SHIELD_BREAK_STUN
	velocity = Vector2(0, -350)
	hit_flash = 0.2


func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_fx("ko", global_position, 0.0, 1.0, Color.WHITE)
	stocks -= 1
	visible = false
	velocity = Vector2.ZERO
	died.emit(self)


func respawn(pos: Vector2) -> void:
	global_position = pos
	velocity = Vector2.ZERO
	damage = start_damage
	state = State.NORMAL
	invuln = 2.0
	jumps_left = MAX_JUMPS
	fast_fall = false
	air_up_used = false
	air_side_used = false
	attack_name = ""
	attack_active = false
	poison_time = 0.0
	poison_acc = 0.0
	empowered = false
	slot_cd = [0.0, 0.0, 0.0]
	haste_time = 0.0
	slam_time = 0.0
	attack_rise = 0.0
	heavy_hold = -1.0
	attack_power = 1.0
	set_collision_mask_value(ONE_WAY_LAYER, true)
	visible = true


func celebrate() -> void:
	celebrating = true


func _sprite_action() -> String:
	if celebrating:
		return "attack" if _celebrate_phase() > 0.15 and _celebrate_phase() < 0.85 else "idle"
	match state:
		State.ATTACK:
			return "attack"
		State.HITSTUN:
			return "hurt"
		State.SHIELD:
			return "shield"
	if not grounded:
		return "jump"
	return "run" if absf(velocity.x) > RUN_SPRITE_SPEED else "idle"


## Төлөвөөс хамаарсан дүрсний хөдөлгөөн: {offset, rot (радиан), scale}. Зөвхөн харагдах байдал.
func _pose() -> Dictionary:
	var t := Time.get_ticks_msec() / 1000.0
	var offset := Vector2.ZERO
	var rot := 0.0
	var sc := Vector2.ONE
	if celebrating:
		# Баярын үсрэлт: дээш үсэрч, буухдаа шахагдана, бага зэрэг эргэнэ
		var ph := _celebrate_phase()
		offset.y = -sin(ph * PI) * 38.0
		if ph < 0.12 or ph > 0.9:
			sc = Vector2(1.12, 0.88)
		else:
			sc = Vector2(0.94, 1.08)
		rot = sin(t * 7.0) * 0.12
		return {"offset": offset, "rot": rot, "scale": sc}
	match state:
		State.NORMAL:
			if not grounded:
				# Агаарт: хурдаас хамаарч сунаж, нарийснаа
				var stretch := clampf(absf(velocity.y) / 1200.0, 0.0, 0.15)
				sc = Vector2(1.0 - stretch * 0.6, 1.0 + stretch)
				rot = clampf(velocity.x / RUN_SPEED, -1.0, 1.0) * 0.08 * facing
			elif absf(velocity.x) > RUN_SPRITE_SPEED:
				var step := sin(t * 18.0)
				offset.y = -absf(step) * 4.0
				rot = 0.12 * facing * clampf(absf(velocity.x) / RUN_SPEED, 0.0, 1.0)
				sc = Vector2(1.0 + 0.03 * step, 1.0 - 0.03 * step)
			else:
				sc = Vector2(1.0 - 0.015 * sin(t * 3.0), 1.0 + 0.025 * sin(t * 3.0))
		State.ATTACK:
			var m: Dictionary = moves[attack_name]
			var startup := _startup(m)
			if attack_time < startup:
				# Бэлтгэл: хойш бөхийж, шахагдана
				var k := clampf(attack_time / maxf(startup, 0.01), 0.0, 1.0)
				rot = -0.12 * k * facing
				sc = Vector2(1.0 + 0.05 * k, 1.0 - 0.06 * k)
			elif attack_active:
				# Цохих мөч: урагш шидэгдэж, сунана
				rot = 0.18 * facing
				offset.x = 8.0 * facing
				sc = Vector2(1.08, 0.96)
			else:
				var k := clampf((attack_time - startup - float(m["active"])) / maxf(float(m["recovery"]), 0.01), 0.0, 1.0)
				rot = 0.18 * (1.0 - k) * facing
				offset.x = 8.0 * (1.0 - k) * facing
		State.HITSTUN:
			# Цохиулсан: нисэх чиглэлдээ хазайх, цохилтын мөчид чичрэх
			rot = clampf(velocity.x / 800.0, -0.5, 0.5)
			if hitstop > 0.0:
				offset.x = (1.0 if (Time.get_ticks_msec() / 25) % 2 == 0 else -1.0) * 4.0
			sc = Vector2(0.94, 1.06)
		State.SHIELD:
			sc = Vector2(1.0 + 0.02 * sin(t * 10.0), 1.0 - 0.02 * sin(t * 10.0))
	return {"offset": offset, "rot": rot, "scale": sc}


## Баярын үсрэлтийн үе (0..1), секундэд ~1.6 удаа.
func _celebrate_phase() -> float:
	return fmod(Time.get_ticks_msec() / 1000.0 * 1.6, 1.0)


## Зураг ба сүнс нэг шилжилт, хазайлт, хэмжээгээр дүрийн төвийг олно.
func _sprite_transform() -> Transform2D:
	var pose := _pose()
	var size: Vector2 = pose["scale"]
	size.x *= facing
	return Transform2D(pose["rot"] * facing, size, 0.0, _feet() - global_position + pose["offset"])


func visual_center() -> Vector2:
	var tex: Texture2D = sprites.get(_sprite_action())
	if not tex:
		return global_position
	return to_global(_sprite_transform() * Vector2(0, -tex.get_height() * 0.5))


func _draw() -> void:
	if empowered or (state == State.ATTACK and attack_empowered):
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		draw_circle(Vector2(0, -4), 42.0, Color(1.0, 0.75, 0.2, 0.18 + 0.14 * pulse))
	# Тусгай чадварын дохио: бултах цонх (цэнхэр цагираг), хүч цуглуулах (алтан), хясаа (саарал бөмбөлөг), хор (ногоон),
	# хуяг (алтан хүрээ), хурдан (араас нь хурдны зураас)
	if _is_armored():
		draw_rect(Rect2(-HURT_SIZE / 2.0 - Vector2(6, 6), HURT_SIZE + Vector2(12, 12)), Color(1.0, 0.82, 0.3, 0.9), false, 3.0)
	if haste_time > 0.0:
		var a := minf(haste_time / CardEffects.HASTE_TIME, 1.0)
		for k in 3:
			var y := -20.0 + k * 16.0
			draw_line(Vector2(-facing * 26.0, y), Vector2(-facing * (48.0 + k * 8.0), y), Color(0.85, 1.0, 0.75, 0.6 * a), 3.0)
	if _is_countering():
		draw_arc(Vector2(0, -4), 44.0, 0.0, TAU, 32, Color(0.6, 0.9, 1.0, 0.9), 3.0)
	if charge_time > 0.0 and _move_kind() == "charge":
		var k: float = charge_mult() - 1.0
		draw_circle(Vector2(0, -4), 20.0 + 26.0 * k, Color(1.0, 0.8, 0.25, 0.18 + 0.3 * k))
	if _is_shelled():
		draw_circle(Vector2(0, -2), 40.0, Color(0.75, 0.8, 0.7, 0.35))
		draw_arc(Vector2(0, -2), 40.0, 0.0, TAU, 32, Color(0.9, 0.95, 0.85, 0.9), 3.0)
	if poison_time > 0.0:
		var pp := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 90.0)
		draw_arc(Vector2(0, -4), 36.0, 0.0, TAU, 28, Color(0.45, 0.95, 0.35, 0.35 + 0.35 * pp), 2.0)
	if heavy_hold >= TAP_TIME:
		# Цохилтын хүч цуглуулж байна: алтан гэрэл томорч, цагираг дүүрнэ
		var k: float = heavy_hold / HOLD_MAX
		draw_circle(Vector2(0, -4), 18.0 + 30.0 * k, Color(1.0, 0.75, 0.2, 0.15 + 0.3 * k))
		draw_arc(Vector2(0, -4), 48.0, -PI / 2.0, -PI / 2.0 + TAU * k, 40, Color(1.0, 0.85, 0.3), 4.0)
	var tex: Texture2D = sprites.get(_sprite_action())
	if tex:
		var m := skin_tint
		if invuln > 0.0 and int(invuln * 10.0) % 2 == 0:
			m.a = 0.45
		if hit_flash > 0.0:
			m = Color(2.5, 2.5, 2.5)
		# Зураг баруун тийш харсан. Нэг төлөвт нэг л зураг тул хөдөлгөөнийг хөлийг тулгуур болгон
		# хэмжээ, хазайлтаар дүрсэлнэ (_pose).
		draw_set_transform_matrix(_sprite_transform())
		draw_texture(tex, Vector2(-tex.get_width() / 2.0, -tex.get_height()), m)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var c := body_color
		if invuln > 0.0 and int(invuln * 10.0) % 2 == 0:
			c = c.lightened(0.5)
		if hit_flash > 0.0:
			c = Color.WHITE
		draw_rect(Rect2(-HURT_SIZE / 2.0, HURT_SIZE), c)
		draw_rect(Rect2(Vector2(facing * 8 - 4, -22), Vector2(8, 8)), Color.BLACK)
	if state == State.SHIELD:
		draw_circle(Vector2.ZERO, 46.0, Color(0.4, 0.8, 1.0, 0.18))
	if SHOW_HITBOXES and state == State.ATTACK and attack_active:
		draw_rect(_hitbox_local_rect(moves[attack_name]), Color(1.0, 0.95, 0.3, 0.55))
