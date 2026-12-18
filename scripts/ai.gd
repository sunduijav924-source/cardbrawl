extends RefCounted
## Компьютерийн өрсөлдөгч. Дистанц, өндөр, өөрийн төлөвөөр шийдэж, тоглогчийн
## товчлууруудыг дуурайна. think() нь нэг frame-д дарах товчлуурын жагсаалт буцаана.

const Fighter := preload("res://scripts/fighter.gd")
const Cards := preload("res://scripts/cards.gd")

const REACH := 80.0
const SHIELD_RANGE := 130.0
const ATTACK_GAP := 0.45
const SPECIAL_CHANCE := 0.45
const HEAVY_CHANCE := 0.4
## Cards.Slot.UP
const UP_SLOT := 2
const SIDE_SLOT := 1
## Агаарт хажуугийн чадвар (үсрэлтийн дараах комбо): өрсөлдөгч энэ зайд байхад, нэг шийдвэрт энэ магадлалаар.
const AIR_COMBO_RANGE := 130.0
const AIR_COMBO_CHANCE := 0.5
## Тайз руу буцахад хажуугийн чадвараар давхих: тайзны гадаргаас энэ хэмжээгээр доор хүртэл, ирмэгээс энэ зайнаас хол бол.
const AIR_DASH_BELOW := 60.0
const AIR_DASH_MIN_GAP := 50.0
## Тайзны түвшнээс доор байхад ирмэгээс хэр гадна хүлээх вэ.
const EDGE_MARGIN := 30.0

var prefix: String
var rng := RandomNumberGenerator.new()
var cooldown := 0.0
## 1.0 = энгийн AI. Бага бол удаан, хаалтыг хааяа л хийнэ. Их бол хурдан, байнга хаалт хийнэ.
var difficulty := 1.0
var opp_was_attacking := false
var will_shield := true
## Хүч цуглуулах хөзрийн (charge) тусгай товчийг барих үлдсэн хугацаа.
var hold_timer := 0.0
## Хүнд цохилтын товчийг барих үлдсэн хугацаа.
var heavy_timer := 0.0


func _init(p: String, seed_value: int) -> void:
	prefix = p
	rng.seed = seed_value


func think(me, opp, platform: Rect2, delta: float) -> Array:
	cooldown = maxf(cooldown - delta, 0.0)
	if heavy_timer > 0.0:
		heavy_timer -= delta
		# Барьж байхад хөдлөхгүй тул газраас хөндийрсөн (шидэгдсэн, унаж буй) бол тавиад буцахад анхаарна
		if me.state == Fighter.State.NORMAL and me.grounded:
			return ["heavy_hold"]
		heavy_timer = 0.0
	if hold_timer > 0.0:
		hold_timer -= delta
		if me.state == Fighter.State.ATTACK:
			return ["special_hold"]
		hold_timer = 0.0
	var want: Array = []
	# Өрсөлдөгч довтолж эхлэх бүрд хаалт хийх эсэхээ нэг удаа шийднэ
	var opp_attacking: bool = opp.state == Fighter.State.ATTACK
	if opp_attacking and not opp_was_attacking:
		will_shield = rng.randf() < difficulty
	opp_was_attacking = opp_attacking
	var to_opp: Vector2 = opp.global_position - me.global_position
	var dir := signf(to_opp.x)
	var dist := absf(to_opp.x)
	var dy: float = opp.global_position.y - me.global_position.y

	# 1. Тайзнаас гарсан бол буцаж ороход чиглэнэ
	var off_stage: bool = me.global_position.x < platform.position.x \
		or me.global_position.x > platform.end.x \
		or me.global_position.y > platform.position.y + 20.0
	if off_stage:
		# Тайзны түвшнээс доор бол ирмэгийн гадна талд байж дээш гарна (доор нь орвол гацна).
		var left_side: bool = me.global_position.x < platform.get_center().x
		var target_x := platform.get_center().x
		# global_position нь биеийн төв тул хөлийг тооцно
		var feet: float = me.global_position.y + Fighter.HURT_SIZE.y / 2.0
		if feet > platform.position.y - 4.0:
			target_x = platform.position.x - EDGE_MARGIN if left_side else platform.end.x + EDGE_MARGIN
		var back: float = target_x - me.global_position.x
		if absf(back) > 8.0:
			want.append("right" if back > 0.0 else "left")
		# Тайзны доор (ирмэгийн дотор тал) бол эхлээд гадна гарна: үсэрвэл тайзны доод талыг мөргөж гацдаг
		var under: bool = feet > platform.position.y and me.global_position.x > platform.position.x - 4.0 \
			and me.global_position.x < platform.end.x + 4.0
		if under:
			return want
		# Үсрэлтийг тайзны түвшнээс доош унах хүртэл хадгална (эрт ашиглавал доор нь гацна)
		if me.velocity.y > 0.0 and me.jumps_left > 0 and feet > platform.position.y - 40.0:
			want.append("jump")
		elif me.velocity.y > 0.0 and me.jumps_left == 0 and me.state == Fighter.State.NORMAL \
				and not me.air_up_used and not me.slots[UP_SLOT].is_empty():
			# Үсрэлт дууссан: үсрэх + тусгай = дээш нүүдэл (агаарт үргэлж болно)
			want.append("jump")
			want.append("special")
		elif me.jumps_left == 0 and (me.air_up_used or me.slots[UP_SLOT].is_empty()) and me.state == Fighter.State.NORMAL \
				and _air_side_ready(me, false) \
				and feet < platform.position.y + AIR_DASH_BELOW and absf(back) > AIR_DASH_MIN_GAP:
			# Үсрэлт, дээш нүүдэл дууссан ч тайзны түвшинд ойрхон: хажуугийн чадвараар тайз руу давхина (A/D + тусгай)
			want = ["right" if back > 0.0 else "left", "special"]
		return want

	# 2. Ойрын өрсөлдөгч довтолж байвал хамгаална
	if opp.state == Fighter.State.ATTACK and will_shield and dist < SHIELD_RANGE and me.is_on_floor():
		want.append("shield")
		return want

	# 3. Өндөрт үсрэх / доош буух
	if dy < -80.0 and me.is_on_floor():
		want.append("jump")
	if dy > 60.0 and me.is_on_floor():
		want.append("down")

	# 3б. Үсрэлтийн дараах комбо: агаарт өрсөлдөгч ойрхон бол A/D + тусгай (үсрэх товчгүй, тэгэхгүй бол дээш нүүдэл болно)
	if not me.grounded and me.state == Fighter.State.NORMAL and cooldown <= 0.0 and dist < AIR_COMBO_RANGE \
			and absf(dy) < 90.0 and dir != 0.0 and _air_side_ready(me, true):
		cooldown = ATTACK_GAP / maxf(difficulty, 0.3)
		if rng.randf() < AIR_COMBO_CHANCE * minf(difficulty, 1.0):
			return ["right" if dir > 0.0 else "left", "special"]

	# 4. Ойрхон бол довтлох (товчийг нэг frame дарна, cooldown-ээр давтахгүй)
	if dist < REACH and absf(dy) < 60.0 and cooldown <= 0.0 and me.state == Fighter.State.NORMAL:
		want.append_array(_pick_attack(me, dir))
		cooldown = ATTACK_GAP / maxf(difficulty, 0.3)
		return want

	# 5. Ойртох
	if dist > REACH * 0.8 and dir != 0.0:
		want.append("right" if dir > 0.0 else "left")
	return want


## Агаарт хажуугийн чадвар бэлэн эсэх: хөзөртэй, cooldown-гүй, энэ агаарт ашиглаагүй.
## Тайз руу буцахад (allow_charge = false) хүч цуглуулдаг хөзрийг ашиглахгүй (барьж байхад унана).
func _air_side_ready(me, allow_charge: bool) -> bool:
	var card: Dictionary = me.slots[SIDE_SLOT]
	if card.is_empty() or me.slot_cd[SIDE_SLOT] > 0.0 or me.air_side_used:
		return false
	return allow_charge or Cards.MOVES[card["move"]].get("kind", "") != "charge"


## Довтолгооны товчнууд. Тусгай нүүдэл: cooldown-гүй суваг (хажуу, эс бол дунд); аль нь ч бэлэн биш бол цохилт.
func _pick_attack(me, dir: float) -> Array:
	var toward: Array = [] if dir == 0.0 else ["right" if dir > 0.0 else "left"]
	if rng.randf() < SPECIAL_CHANCE * (0.5 + 0.5 * minf(difficulty, 1.0)):
		for slot in [1, 0]:
			var card: Dictionary = me.slots[slot]
			if card.is_empty() or me.slot_cd[slot] > 0.0:
				continue
			# Хүч цуглуулах хөзөр бол хэсэг барина
			if Cards.MOVES[card["move"]].get("kind", "") == "charge":
				hold_timer = rng.randf_range(0.2, 0.9)
			return (toward if slot == 1 else []) + ["special"]
	# Хөнгөн = товчийг богино дарах, хүнд = 0.3–1.2 секунд барьж тавих
	if rng.randf() < HEAVY_CHANCE:
		heavy_timer = rng.randf_range(0.3, 1.2)
	return toward + ["heavy"]
