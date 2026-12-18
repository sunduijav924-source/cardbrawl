extends RefCounted
## Хөзрийн бүх нөлөө нэг дор. Хөзөр = нэг нүүдэл (data/cards.json-ийн moves) + нэг sigil.
## fighter.gd нь sigil-ийг шууд шалгахгүй, зөвхөн доорх цэгүүдийг (hook) дуудна:
##   airborne_ok   — агаарт ашиглаж болох эсэх
##   passes        — нүүдэл хэдэн удаа гарах
##   startup_mult  — бэлтгэл хугацааны үржвэр
##   armored       — нүүдлийн үед шидэгдэхгүй эсэх
##   breaks_guard  — хаалтыг эвдэх эсэх
##   damage_mult, kb_mult — цохилтын damage ба шидэлтийн үржвэр
##   on_attack_start — тусгай нүүдэл эхлэхэд (хурдан)
##   on_hit        — цохилт тусахад (хор, өргөс)
##   after_launch  — цохиулсан тал шидэгдсэний дараа (уур хилэн: мэдээ алдах, хүчтэй шидэлт: мөргөлт)
##   on_counter    — амжилттай бултахад (өшөө)
##   cooldown      — сувгийн хүлээх хугацаа (үүргээс, эсвэл хөзрийн "cooldown")
## Sigil бүр зөвхөн тоо биш, тоглогчид харагдах нөлөөтэй (fx).
## Шинэ sigil нэмэхэд: cards.json-ийн sigils-д нэр, тайлбар, энд хамаарах hook-д нь нэг мөр.

const Cards := preload("res://scripts/cards.gd")

## Үүрэг тус бүрийн тусгай нүүдлийн хүлээх хугацаа (секунд).
const ROLE_COOLDOWN := {"attack": 3.0, "control": 3.0, "defense": 4.0, "mobility": 2.0}
## «Уур хилэн»: цохиулсан дайсан нэмж мэдээ алдах хугацаа (нийт FURY_STUN_CAP-аас хэтрэхгүй).
const FURY_STUN := 0.25
const FURY_STUN_CAP := 0.6
## «Хүчтэй шидэлт»: шидэлтийн үржвэр; SLAM_WINDOW секундэд газар мөргөвөл SLAM_DAMAGE (уналтын хурд SLAM_SPEED-ээс их).
const HEAVY_KB := 1.4
const SLAM_WINDOW := 1.5
const SLAM_DAMAGE := 5.0
const SLAM_SPEED := 300.0
## «Хурдан»: бэлтгэл хугацааны үржвэр, нүүдлийн дараах хурдны нэмэгдэл.
const QUICK_STARTUP := 0.5
const HASTE_TIME := 1.5
const HASTE_SPEED := 1.35
## «Өргөс»: чамайг цохисон хүн авах damage.
const THORNS_DAMAGE := 3.0
## «Хор»: цохиулсан хүн POISON_TIME секундийн турш POISON_TICK тутам POISON_DAMAGE авна.
const POISON_TIME := 3.0
const POISON_TICK := 0.5
const POISON_DAMAGE := 1.5


static func airborne_ok(card: Dictionary) -> bool:
	return Cards.has_sigil(card, "airborne")


static func passes(card: Dictionary) -> int:
	return 2 if Cards.has_sigil(card, "double") else 1


static func startup_mult(card: Dictionary) -> float:
	return QUICK_STARTUP if Cards.has_sigil(card, "quick") else 1.0


## «Хуяг» sigil эсвэл нүүдэл өөрөө хуягтай (Бухын давхилт).
static func armored(card: Dictionary, move: Dictionary) -> bool:
	return Cards.has_sigil(card, "armor") or move.get("armor", false)


static func breaks_guard(card: Dictionary) -> bool:
	return Cards.has_sigil(card, "guard_break")


static func damage_mult(_card: Dictionary) -> float:
	return 1.0


static func kb_mult(card: Dictionary) -> float:
	return HEAVY_KB if Cards.has_sigil(card, "heavy") else 1.0


static func cooldown(card: Dictionary) -> float:
	return float(card.get("cooldown", ROLE_COOLDOWN.get(card.get("role", "attack"), 3.0)))


## Тусгай нүүдэл эхлэхэд (f = нүүдэл хийсэн тал).
static func on_attack_start(f, card: Dictionary) -> void:
	if Cards.has_sigil(card, "quick"):
		f.haste_time = HASTE_TIME


## Цохилт тусахад (хаалт, хясаа, бултахаар хаагдаагүй үед). victim нь цохиулсан тал.
static func on_hit(attacker, victim, card: Dictionary) -> void:
	if Cards.has_sigil(card, "poison"):
		victim.poison_time = POISON_TIME
	# «Өргөс» нь цохиулсан талын сувагт байвал (ямар нүүдлээр цохиулсан ч)
	if victim.has_slot_sigil("thorns"):
		attacker.damage += THORNS_DAMAGE
		attacker._fx("thorns", attacker.global_position, -attacker.facing, 0.5, Color("8fd694"))


## Цохиулсан тал шидэгдсэний дараа (hitstun, хурд тогтсон).
static func after_launch(_attacker, victim, card: Dictionary) -> void:
	if Cards.has_sigil(card, "fury"):
		victim.hitstun_time = minf(victim.hitstun_time + FURY_STUN, FURY_STUN_CAP)
		victim._fx("stun", victim.global_position + Vector2(0, -44), 0.0, 1.0, Color(1.0, 0.85, 0.3))
	if Cards.has_sigil(card, "heavy"):
		victim.slam_time = SLAM_WINDOW


## Газар мөргөлт («Хүчтэй шидэлт»): f нь доош хурдтай буусан, цонх дотор бол нэмэлт damage.
static func on_land(f, fall_speed: float) -> void:
	if f.slam_time > 0.0 and fall_speed > SLAM_SPEED:
		f.slam_time = 0.0
		f.damage += SLAM_DAMAGE
		f.damaged.emit(f, f.opponents[0] if not f.opponents.is_empty() else f, SLAM_DAMAGE)
		f._fx("slam", f._feet(), 0.0, 1.0, Color(1.0, 0.7, 0.35))


## Амжилттай бултсаны дараа (f = бултсан тал).
static func on_counter(f, card: Dictionary) -> void:
	if Cards.has_sigil(card, "revenge"):
		f.empowered = true
