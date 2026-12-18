extends RefCounted
## Roguelike run: дараалсан тулаанууд, хөзрөө дараагийн тулаанд авч явна, ялагдвал дуусна.
## Тулаан бүрийн дараа шагнал: шинэ хөзөр эсвэл сайжруулалт.

const Cards := preload("res://scripts/cards.gd")
const Game := preload("res://scripts/game.gd")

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

var seed_value: int = 0
var stage: int = 0
var wins: int = 0
var finished: bool = false
var won: bool = false
## Дараагийн тулаанд авч явах хөзрүүд (Dictionary-ууд, үе шаттай).
var slots: Array = []
var hand: Array = []
## Run-ы эхэнд хөзрийн дэлгэцээр 3 хөзөр ба төрхөө сонгосон эсэх. Төрх нь бүх тулаанд хадгалагдана.
var drafted: bool = false
var skin: int = 0


## Хадгалахад (Game.save_journey): ConfigFile-д шууд бичигдэх энгийн өгөгдөл.
func to_dict() -> Dictionary:
	return {"seed": seed_value, "stage": stage, "wins": wins, "slots": slots.duplicate(true), "hand": hand.duplicate(true),
		"drafted": drafted, "skin": skin}


static func from_dict(d: Dictionary) -> RefCounted:
	var r = load("res://scripts/run.gd").new()
	r.seed_value = int(d["seed"])
	r.stage = int(d["stage"])
	r.wins = int(d["wins"])
	r.slots = Array(d["slots"]).duplicate(true)
	r.hand = Array(d["hand"]).duplicate(true)
	r.drafted = bool(d.get("drafted", false))
	r.skin = int(d.get("skin", 0))
	return r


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


## Тоглогчийн хөзрүүд, төрхийг тулаанчид өгнө.
func apply_to(f) -> void:
	f.set_skin(skin)
	for i in Cards.Slot.size():
		f.set_slot(i, slots[i].duplicate(true))
	f.hand = hand.map(func(c): return c.duplicate(true))


## Тулаанчийн (өөрчлөгдсөн, жинлүүрээр сайжирсан) хөзрүүдийг хадгална.
func capture(f) -> void:
	skin = f.skin
	slots = f.slots.map(func(c): return c.duplicate(true))
	hand = f.hand.map(func(c): return c.duplicate(true))


## Өрсөлдөгчийн deck: тулаан бүрт өөр.
func prepare_opponent(f, rng: RandomNumberGenerator) -> void:
	Cards.deal(f, rng)
	# Босс нэг онцгой хөзөртэй (үндсэн сувагтаа)
	if is_boss():
		var specials: Array = Cards.specials()
		var id: String = specials[rng.randi_range(0, specials.size() - 1)]
		f.set_slot(Cards.CARDS[id]["slot"], Cards.card(id))


## Шагналын сонголтууд: эзэмшээгүй хөзөр + сайжруулалт ({"upgrade": true}).
func offer_rewards(rng: RandomNumberGenerator) -> Array:
	var owned: Array = (slots + hand).map(func(c): return c["id"])
	var fits := func(id): return not owned.has(id)
	var ids: Array = Cards.pool().filter(fits)
	var out: Array = []
	# Шат бүрд нэг онцгой хөзөр (нээгээгүйг нь түрүүлж)
	var specials: Array = Cards.specials().filter(fits)
	var fresh: Array = specials.filter(func(id): return not Game.unlocked_specials().has(id))
	var pick_from: Array = fresh if not fresh.is_empty() else specials
	if not pick_from.is_empty():
		out.append(Cards.card(pick_from[rng.randi_range(0, pick_from.size() - 1)]))
	for i in mini(REWARD_CARDS - out.size(), ids.size()):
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
			c["upgrades"] = int(c.get("upgrades", 0)) + 1
		return
	if Cards.is_special(option):
		Game.unlock_special(option["id"])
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
