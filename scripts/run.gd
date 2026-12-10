extends RefCounted
## Roguelike run: дараалсан тулаанууд, хөзрөө дараагийн тулаанд авч явна, ялагдвал дуусна.
## Тулаан бүрийн дараа шагнал: шинэ хөзөр эсвэл сайжруулалт.

const Cards := preload("res://scripts/cards.gd")

## difficulty: AI-ын чадвар (1.0 = энгийн AI), stocks: AI-ын амь. Сүүлийнх нь босс.
const STAGES := [
	{"name": "Ойн хамгаалагч", "difficulty": 0.5, "stocks": 2},
	{"name": "Хад дээрх анчин", "difficulty": 0.65, "stocks": 3},
	{"name": "Намгийн заль", "difficulty": 0.8, "stocks": 3},
	{"name": "Хад цохигч", "difficulty": 0.95, "stocks": 3},
	{"name": "Сарны элч", "difficulty": 1.1, "stocks": 3},
	{"name": "БОСС: Сарны ноён", "difficulty": 1.2, "stocks": 3, "boss": true},
]
const REWARD_CARDS := 3
## Сайжруулалтын шагнал: хамгийн үнэтэй хөзрийн зардал хэдээр буурах вэ.
const UPGRADE_DISCOUNT := 5
## Босс хөзөр бүрт нэмэлт sigil авч, зардал нь энэ хэмжээгээр нэмэгдэнэ.
const BOSS_COST_BONUS := 2

var seed_value: int = 0
var stage: int = 0
var wins: int = 0
var finished: bool = false
var won: bool = false
## Дараагийн тулаанд авч явах хөзрүүд (Dictionary-ууд, үе шаттай).
var slots: Array = []
var hand: Array = []


static func start(seed_value_: int) -> RefCounted:
	var r = load("res://scripts/run.gd").new()
	r.seed_value = seed_value_
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value_
	var deck: Array = Cards.draw_deck(rng)
	for i in Cards.Slot.size():
		r.slots.append(Cards.card(deck[i]))
	r.hand = deck.slice(Cards.Slot.size()).map(func(id): return Cards.card(id))
	return r


func current() -> Dictionary:
	return STAGES[mini(stage, STAGES.size() - 1)]


func is_boss() -> bool:
	return current().get("boss", false)


## Тулаан бүрийн seed (хөзрийн сугалалт, AI).
func fight_seed() -> int:
	return seed_value * 31 + stage * 1009 + 7


## Тоглогчийн хөзрүүдийг тулаанчид өгнө.
func apply_to(f) -> void:
	for i in Cards.Slot.size():
		f.set_slot(i, slots[i].duplicate(true))
	f.hand = hand.map(func(c): return c.duplicate(true))


## Тулаанчийн (өөрчлөгдсөн, жинлүүрээр сайжирсан) хөзрүүдийг хадгална.
func capture(f) -> void:
	slots = f.slots.map(func(c): return c.duplicate(true))
	hand = f.hand.map(func(c): return c.duplicate(true))


## Өрсөлдөгчийн deck: тулаан бүрт өөр. Босс хөзөр бүрт нэмэлт sigil авна.
func prepare_opponent(f, rng: RandomNumberGenerator) -> void:
	Cards.deal(f, rng)
	if not is_boss():
		return
	var sigils: Array = Cards.SIGILS.keys()
	sigils.sort()
	for i in Cards.Slot.size():
		var c: Dictionary = f.slots[i]
		var options := sigils.filter(func(s): return s != c["sigil"])
		c["extra_sigil"] = options[rng.randi_range(0, options.size() - 1)]
		c["cost"] = int(c["cost"]) + BOSS_COST_BONUS
		f.set_slot(i, c)


## Шагналын сонголтууд: эзэмшээгүй хөзөр + сайжруулалт ({"upgrade": true}).
func offer_rewards(rng: RandomNumberGenerator) -> Array:
	var owned: Array = (slots + hand).map(func(c): return c["id"])
	var ids: Array = Cards.CARDS.keys().filter(func(id): return not owned.has(id))
	ids.sort()
	var out: Array = []
	for i in mini(REWARD_CARDS, ids.size()):
		var j := rng.randi_range(0, ids.size() - 1)
		out.append(Cards.card(ids[j]))
		ids.remove_at(j)
	if upgrade_target() >= 0:
		out.append({"upgrade": true})
	return out


## Сайжруулах хөзрийн суваг (хамгийн үнэтэй). Байхгүй бол -1.
func upgrade_target() -> int:
	var best := -1
	for i in slots.size():
		if int(slots[i]["cost"]) > 0 and (best < 0 or slots[i]["cost"] > slots[best]["cost"]):
			best = i
	return best


func take_reward(option: Dictionary) -> void:
	if option.get("upgrade", false):
		var t := upgrade_target()
		if t >= 0:
			var c: Dictionary = slots[t]
			c["cost"] = maxi(int(c["cost"]) - UPGRADE_DISCOUNT, 0)
			c["upgrades"] = int(c.get("upgrades", 0)) + 1
		return
	# Шинэ хөзөр: өөрийн төрлийн суваг руу орж, хуучин нь гарт буцна
	var slot: int = option["slot"]
	hand.append(slots[slot])
	slots[slot] = option


## Тулаан дууссаны дараа дуудна. Ялсан бол дараагийн шатанд шилжиж, босс ялсан бол run дуусна.
func finish_fight(player_won: bool) -> void:
	if not player_won:
		finished = true
		won = false
		return
	wins += 1
	stage += 1
	if stage >= STAGES.size():
		finished = true
		won = true
