extends RefCounted
## Хөзөр, sigil, тусгай нүүдлийн өгөгдөл. Хөзөр бүр fighter-ийн `moves` толийн
## нэг тусгай нүүдлийг (special_neutral / special_side / special_up) тодорхойлно.

enum Slot { NEUTRAL, SIDE, UP }
const SLOT_MOVES := ["special_neutral", "special_side", "special_up"]
## Тусгай нүүдлийг гаргах товчны хослол (Controls.fmt-ээр P1-ийн одоогийн товчоор). Сувгийн дарааллаар.
const SLOT_INPUT := ["{special}", "{left}/{right} + {special}", "{jump} + {special}"]
const DECK_SIZE := 6

## Хөзрийн үүрэг: тоглогч хөзрийг нэг харцаар ойлгоход (cards.json-ийн "role"). color: дэлгэц дээрх тэмдэг.
const ROLES := {
	"attack": {"name": "Довтолгоо", "color": Color("e8593c")},
	"control": {"name": "Хяналт", "color": Color("9b6be8")},
	"defense": {"name": "Хамгаалалт", "color": Color("4fa3e8")},
	"mobility": {"name": "Хөдөлгөөн", "color": Color("6fbf5a")},
}

const DATA_PATH := "res://data/cards.json"
const SLOT_KEYS := {"neutral": Slot.NEUTRAL, "side": Slot.SIDE, "up": Slot.UP}
## Эдгээр талбарууд JSON-д [x, y] массив байдаг, кодод Vector2.
const VECTOR_FIELDS := ["size", "offset", "vel", "up_vel", "ground_rise"]

## Өгөгдөл `data/cards.json`-оос уншигдана (шинэ хөзөр, нүүдэл нэмэхэд код засах шаардлагагүй).
## SIGILS: sigil-ийн нэр, тайлбар. Sigil-ийн үйлдэл нь fighter.gd-д кодоор бичигдсэн.
## MOVES: fighter.gd-ийн `moves`-тэй ижил хэлбэр. Нэмэлт талбар:
##   vel: startup дуусахад өөрт өгөх хурд (x нь урагш), sustain: идэвхтэй үед x хурдаа хадгална.
## CARDS: cost = хөзрийн хувь. Суваг дахь 3 хөзрийн нийлбэр нь **дайсны** эхлэх damage болно
## (хүчтэй хөзөр = дайсныг унагах магадлал их). Хязгааргүй.
static var _data: Dictionary = _load_data()
static var SIGILS: Dictionary = _data["sigils"]
static var MOVES: Dictionary = _data["moves"]
static var CARDS: Dictionary = _data["cards"]


static func _load_data() -> Dictionary:
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	assert(file != null, "%s уншигдсангүй" % DATA_PATH)
	var raw = JSON.parse_string(file.get_as_text())
	assert(raw is Dictionary, "%s буруу формат" % DATA_PATH)
	var moves := {}
	for id in raw["moves"]:
		var m: Dictionary = raw["moves"][id].duplicate()
		for key in VECTOR_FIELDS:
			if m.has(key):
				m[key] = Vector2(m[key][0], m[key][1])
		moves[id] = m
	var cards := {}
	for id in raw["cards"]:
		var c: Dictionary = raw["cards"][id].duplicate()
		c["slot"] = SLOT_KEYS[c["slot"]]
		c["cost"] = int(c["cost"])
		assert(moves.has(c["move"]), "%s: %s нүүдэл олдсонгүй" % [id, c["move"]])
		assert(raw["sigils"].has(c["sigil"]), "%s: %s sigil олдсонгүй" % [id, c["sigil"]])
		assert(ROLES.has(c.get("role", "")), "%s: үүрэг (role) буруу" % id)
		cards[id] = c
	return {"sigils": raw["sigils"], "moves": moves, "cards": cards}


## Энгийн хөзрүүдийн id (онцгой хөзөр ороогүй): draft, компьютерийн сугалалт, шагналын энгийн сонголтод.
static func pool() -> Array:
	var ids: Array = CARDS.keys().filter(func(id): return not is_special(CARDS[id]))
	ids.sort()
	return ids


## Онцгой (ховор) хөзрүүдийн id: «хоёр амьтан нэгдсэн» мэт, гэхдээ нэг нүүдэл + нэг sigil.
## Roguelike-ийн шагналаар нээгдэж, Game.unlocked_specials()-д үүрд хадгалагдана.
static func specials() -> Array:
	var ids: Array = CARDS.keys().filter(func(id): return is_special(CARDS[id]))
	ids.sort()
	return ids


static func is_special(c: Dictionary) -> bool:
	return c.get("rarity", "") == "special"


## Тэнцвэрийн туршилтад: бүх хөзрийн хувийг үржүүлнэ (tests/balance_sim.gd).
static var cost_scale := 1.0


static func card(id: String) -> Dictionary:
	var c: Dictionary = CARDS[id].duplicate()
	c["id"] = id
	c["cost"] = int(round(c["cost"] * cost_scale))
	return c


## 6 хөзрийн deck (id-ууд) сугална (суваг бүрт дор хаяж нэг). Ижил seed → ижил deck (онлайнд хэрэгтэй).
## Эхний 3 нь суваг бүрийн хөзөр, сүүлийн 3 нь гар.
static func draw_deck(rng: RandomNumberGenerator) -> Array:
	var ids: Array = pool()
	var deck: Array = []
	for slot in Slot.values():
		var of_slot := ids.filter(func(id): return CARDS[id]["slot"] == slot)
		var pick: String = of_slot[rng.randi_range(0, of_slot.size() - 1)]
		deck.append(pick)
		ids.erase(pick)
	while deck.size() < DECK_SIZE:
		var pick: String = ids[rng.randi_range(0, ids.size() - 1)]
		deck.append(pick)
		ids.erase(pick)
	return deck


## Deck-ийг тулаанчид өгнө: суваг бүрийн эхний хөзөр сувагт орж, үлдсэн 3 нь гарт (`hand`) үлдэнэ.
static func deal(f, rng: RandomNumberGenerator) -> void:
	var deck: Array = draw_deck(rng)
	for i in Slot.size():
		f.set_slot(i, card(deck[i]))
	f.hand = deck.slice(Slot.size()).map(func(id): return card(id))


## Хөзрийн үеийн сонголт: гараас seed-ээр холисон `count` хөзөр.
static func offer(f, rng: RandomNumberGenerator, count: int) -> Array:
	var pool: Array = f.hand.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, count)


## Deck-д байхгүй шинэ хөзөр (амь алдсан талын нэмэлт сонголт). Үлдээгүй бол {}.
static func draw_new(f, rng: RandomNumberGenerator) -> Dictionary:
	var owned: Array = (f.slots + f.hand).map(func(c): return c.get("id"))
	var ids: Array = pool().filter(func(id): return not owned.has(id))
	if ids.is_empty():
		return {}
	ids.sort()
	return card(ids[rng.randi_range(0, ids.size() - 1)])


## Зурсан зургийг барьж байхгүй бол _draw дууссаны дараа устаж цагаан болдог тул энд хадгална.
static var _art_cache := {}


## assets/cards/<id>.png. Хоосон суваг эсвэл зураг байхгүй бол null.
static func art(c: Dictionary) -> Texture2D:
	var id: String = c.get("id", "")
	if not _art_cache.has(id):
		var path := "res://assets/cards/%s.png" % id
		_art_cache[id] = load(path) if id != "" and ResourceLoader.exists(path) else null
	return _art_cache[id]


## Хөзрийн sigil (нэг хөзөр = нэг sigil). Жагсаалтаар буцаана.
static func sigils(c: Dictionary) -> Array:
	var out: Array = []
	for key in ["sigil"]:
		if c.has(key):
			out.append(c[key])
	return out


static func slot_input(slot: int) -> String:
	return load("res://scripts/controls.gd").fmt(SLOT_INPUT[slot])


## Нүүдлийн хүнд ойлгомжтой тайлбар (data/cards.json-ийн `desc`).
static func move_desc(c: Dictionary) -> String:
	return MOVES[c["move"]].get("desc", "") if c.has("move") else ""


## Хөзрүүдийн нийт хувь (өөрийн эхлэх damage).
static func total_cost(cards: Array) -> int:
	var total := 0
	for c in cards:
		total += int(c.get("cost", 0))
	return total


## Хамгийн хямд хөзрийн id.
static func cheapest(ids: Array) -> String:
	var best: String = ids[0]
	for id in ids:
		if card(id)["cost"] < card(best)["cost"]:
			best = id
	return best


## Өөрийн эхлэх damage (унах хувь) өөрчлөгдөхийг үгээр: "▲ илүү эмзэг" гэх мэт. [текст, өнгө].
static func pressure_text(before: int, after: int) -> Array:
	if after > before:
		return ["▲ +%d%%: илүү эмзэг" % (after - before), Color("ff8a6e")]
	if after < before:
		return ["▼ %d%%: илүү тэсвэртэй" % (after - before), Color("8fd694")]
	return ["= өөрчлөлтгүй", Color(1, 1, 1, 0.6)]


static func role_name(c: Dictionary) -> String:
	return ROLES[c.get("role", "attack")]["name"]


static func role_color(c: Dictionary) -> Color:
	return ROLES[c.get("role", "attack")]["color"]


static func has_sigil(c: Dictionary, sigil: String) -> bool:
	return sigils(c).has(sigil)


static func sigil_names(c: Dictionary) -> String:
	return ", ".join(sigils(c).map(func(s): return SIGILS[s]["name"]))


## Сайжирсан (нүүдэл нь хүчтэй болсон) бол нэрийн ард «+» нэмнэ.
static func display_name(c: Dictionary) -> String:
	return c["name"] + "+".repeat(int(c.get("upgrades", 0)))


static func describe(c: Dictionary) -> String:
	return "%s %d%% [%s]" % [display_name(c), c["cost"], sigil_names(c)]
