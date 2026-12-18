extends SceneTree
## Тэнцвэрийн автомат тест: AI vs AI олон тулаан ажиллуулж статистик хэвлэнэ.
## godot --headless --fixed-fps 60 --path . -s tests/balance_sim.gd -- [тулааны тоо] [seed] [зардлын үржвэр] [онцгой хөзрийн магадлал]
## Онцгой хөзрийн магадлал > 0 бол тал бүр тэр магадлалаар нэг онцгой хөзрийг үндсэн сувагтаа авна (тэнцвэр шалгах).
## Үр дүнг `tests/balance_report.txt`-д мөн бичнэ.

const Cards := preload("res://scripts/cards.gd")
const Ai := preload("res://scripts/ai.gd")
const FighterScript := preload("res://scripts/fighter.gd")

const AI_ACTIONS := ["left", "right", "jump", "down", "heavy", "shield", "special"]
const AI_TAP_ACTIONS := ["jump", "heavy", "special"]
## Нэг тулааны дээд хугацаа (тоглоомын секунд). Хэтэрвэл амь, damage-ээр шийднэ.
const MATCH_TIME_LIMIT := 240.0
const TIME_SCALE := 1.0
const Effects := preload("res://scripts/effects.gd")

var matches := 200
var base_seed := 1
var special_rate := 0.0

# статистик
var wins := [0, 0]
var timeouts := 0
var durations: Array = []
var first_hit_wins := 0
var first_hit_total := 0
var card_games := {}   # id -> [тоглосон, хожсон]
var damage_by_move := {}  # нэр -> [нийт damage, цохилтын тоо]
var start_gap_wins := [0, 0]  # start_damage багатай тал хожсон / их тал хожсон
var balance_events := 0
var balance_winner_wins := [0, 0]  # жинлүүр авсан тал тулаан хожсон / хожигдсон
var stocks_left: Array = []
var overlap_frames := 0
var total_frames := 0
var death_damage: Array = []  # амь алдах үеийн damage %
var death_sides := {"доош": 0, "хажуу": 0, "дээш": 0}
## Доош унаж үхэхэд юу үлдсэн байсан: үсрэлт, дээш нүүдэл (ашиглаагүй бол AI буруу), хэр хол байсан.
var fall_info := {"үсрэлт үлдсэн": 0, "дээш нүүдэл үлдсэн": 0, "бүгдийг ашигласан": 0}
var fall_dist: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		matches = int(args[0])
	if args.size() > 1:
		base_seed = int(args[1])
	if args.size() > 2:
		Cards.cost_scale = float(args[2])
	if args.size() > 3:
		special_rate = float(args[3])
	Effects.enabled = false
	Engine.time_scale = TIME_SCALE
	Engine.max_physics_steps_per_frame = 64
	for m in matches:
		await _play(base_seed * 100000 + m)
	_report()
	quit(0)


func _play(seed_value: int) -> void:
	seed(seed_value)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	var fighters: Array = main.fighters
	# Хоёр талыг компьютер удирдана
	main.p1_ai = Ai.new("p1_", main.match_seed + 2)
	main.ai = Ai.new("p2_", main.match_seed + 1)
	if special_rate > 0.0:
		var srng := RandomNumberGenerator.new()
		srng.seed = seed_value
		for f in fighters:
			if srng.randf() >= special_rate:
				continue
			var fits: Array = Cards.specials()
			if not fits.is_empty():
				var id: String = fits[srng.randi_range(0, fits.size() - 1)]
				f.set_slot(Cards.CARDS[id]["slot"], Cards.card(id))
		for f in fighters:
			f.damage = f.start_damage
	var init_cards: Array = []
	var init_start: Array = []
	for f in fighters:
		init_cards.append(f.slots.map(func(c): return c["id"]))
		init_start.append(f.start_damage)
	var stats := {"first": -1, "bal": []}
	main.balance_rewarded.connect(func(w): stats["bal"].append(w.player_id - 1))
	for f in fighters:
		f.damaged.connect(_on_damaged.bind(fighters, stats, main))
		f.died.connect(_on_died)
	var elapsed := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	while not main.game_over and elapsed < MATCH_TIME_LIMIT:
		await physics_frame
		# Хөзрийн үед хоёр талыг автомат (компьютер) болгоно
		for p in main.card_layer.get_children():
			if "picks" in p:
				for pk in p.picks:
					pk["ai"] = true
		if not main.get_tree().paused:
			elapsed += step
			total_frames += 1
			if absf(fighters[0].global_position.x - fighters[1].global_position.x) < 20.0 \
					and absf(fighters[0].global_position.y - fighters[1].global_position.y) < 40.0 \
					and fighters[0].state != 4 and fighters[1].state != 4:
				overlap_frames += 1
	var winner := -1
	if main.game_over:
		for f in fighters:
			if f.stocks > 0:
				winner = f.player_id - 1
	else:
		timeouts += 1
		# хугацаа дууссан: амь, дараа нь damage-ээр
		if fighters[0].stocks != fighters[1].stocks:
			winner = 0 if fighters[0].stocks > fighters[1].stocks else 1
	durations.append(elapsed)
	if winner >= 0:
		wins[winner] += 1
		stocks_left.append(fighters[winner].stocks)
		for side in 2:
			for id in init_cards[side]:
				var rec: Array = card_games.get(id, [0, 0])
				rec[0] += 1
				if side == winner:
					rec[1] += 1
				card_games[id] = rec
		if init_start[0] != init_start[1]:
			var lower := 0 if init_start[0] < init_start[1] else 1
			start_gap_wins[0 if winner == lower else 1] += 1
		if stats["first"] >= 0:
			first_hit_total += 1
			if stats["first"] == winner:
				first_hit_wins += 1
		for b in stats["bal"]:
			balance_events += 1
			balance_winner_wins[0 if b == winner else 1] += 1
	# оролтыг суллана
	for prefix in ["p1_", "p2_"]:
		for a in AI_ACTIONS:
			Input.action_release(prefix + a)
	main.queue_free()
	paused = false
	await physics_frame


func _on_damaged(victim, attacker, amount: float, fighters: Array, stats: Dictionary, main) -> void:
	if attacker == victim:
		return
	var side: int = fighters.find(attacker)
	if stats["first"] < 0:
		stats["first"] = side
	var name: String = attacker.attack_name
	if name.begins_with("special"):
		name = "%s (%s)" % [name, attacker.attack_card.get("id", "?")]
	var rec: Array = damage_by_move.get(name, [0.0, 0])
	rec[0] += amount
	rec[1] += 1
	damage_by_move[name] = rec


func _on_died(v) -> void:
	death_damage.append(v.damage)
	var r: Rect2 = v.blast_rect
	var p: Vector2 = v.global_position
	if p.y >= r.end.y:
		death_sides["доош"] += 1
		if v.jumps_left > 0:
			fall_info["үсрэлт үлдсэн"] += 1
		elif not v.air_up_used:
			fall_info["дээш нүүдэл үлдсэн"] += 1
		else:
			fall_info["бүгдийг ашигласан"] += 1
		var plat: Rect2 = Rect2(290, 540, 700, 40)
		fall_dist.append(maxf(plat.position.x - p.x, p.x - plat.end.x))
	elif p.y <= r.position.y:
		death_sides["дээш"] += 1
	else:
		death_sides["хажуу"] += 1


func _pct(a: float, b: float) -> String:
	return "%.1f%%" % (100.0 * a / maxf(b, 1.0))


func _report() -> void:
	var out: Array = []
	var n := matches
	out.append("=== Тэнцвэрийн тайлан: %d тулаан (AI vs AI), seed=%d ===" % [n, base_seed])
	out.append("P1 хожсон: %d (%s)   P2 хожсон: %d (%s)   хугацаа хэтэрсэн: %d" % [
		wins[0], _pct(wins[0], n), wins[1], _pct(wins[1], n), timeouts])
	var total := 0.0
	var longest := 0.0
	for d in durations:
		total += d
		longest = maxf(longest, d)
	out.append("Тулааны дундаж хугацаа: %.0fс (хамгийн урт %.0fс)" % [total / maxf(durations.size(), 1), longest])
	out.append("Эхний цохилт хийсэн тал тулаан хожсон: %s (%d/%d)" % [_pct(first_hit_wins, first_hit_total), first_hit_wins, first_hit_total])
	var gap_total: int = start_gap_wins[0] + start_gap_wins[1]
	out.append("Эхлэх damage БАГА тал хожсон: %s (%d/%d)" % [_pct(start_gap_wins[0], gap_total), start_gap_wins[0], gap_total])
	var bt: int = balance_winner_wins[0] + balance_winner_wins[1]
	out.append("Жинлүүр: %d удаа. Жинлүүрийн шагнал авсан тал тулаанд хожсон: %s" % [balance_events, _pct(balance_winner_wins[0], bt)])
	out.append("Давхарласан хугацаа (хоёр тулаанч <20 px): %s" % _pct(overlap_frames, total_frames))
	death_damage.sort()
	var dd := death_damage.size()
	if dd > 0:
		var low := death_damage.filter(func(d): return d < 60.0).size()
		out.append("Амь алдах үеийн damage: медиан %d%%, 25%%: %d%%, 75%%: %d%%, 60%%-иас доош: %s" % [
			death_damage[dd / 2], death_damage[dd / 4], death_damage[dd * 3 / 4], _pct(low, dd)])
		out.append("Амь алдсан чиглэл: %s" % str(death_sides))
		out.append("Доош унахад: %s" % str(fall_info))
		fall_dist.sort()
		if fall_dist.size() > 0:
			out.append("Доош унахад тайзны ирмэгээс хол: медиан %d px, 25%%: %d, 75%%: %d" % [
				fall_dist[fall_dist.size() / 2], fall_dist[fall_dist.size() / 4], fall_dist[fall_dist.size() * 3 / 4]])
	out.append("")
	out.append("Хөзөр | тоглосон | хожсон хувь (эхэлсэн deck-ийн сувагт)")
	var ids: Array = card_games.keys()
	ids.sort_custom(func(a, b): return float(card_games[a][1]) / card_games[a][0] > float(card_games[b][1]) / card_games[b][0])
	for id in ids:
		var r: Array = card_games[id]
		out.append("  %-9s cost %2d  %4d  %s" % [id, Cards.card(id)["cost"], r[0], _pct(r[1], r[0])])
	var special_dmg := 0.0
	var all_dmg := 0.0
	for nm in damage_by_move:
		all_dmg += damage_by_move[nm][0]
		if nm.begins_with("special"):
			special_dmg += damage_by_move[nm][0]
	out.append("Тусгай нүүдлийн damage: %s (%d / %d)" % [_pct(special_dmg, all_dmg), int(special_dmg), int(all_dmg)])
	out.append("")
	out.append("Нүүдэл | цохилт | дундаж damage | нийт damage")
	var names: Array = damage_by_move.keys()
	names.sort_custom(func(a, b): return damage_by_move[a][0] > damage_by_move[b][0])
	for nm in names:
		var r: Array = damage_by_move[nm]
		out.append("  %-26s %5d  %5.1f  %7.0f" % [nm, r[1], r[0] / maxf(r[1], 1), r[0]])
	var text := "\n".join(out)
	print(text)
	var file := FileAccess.open("res://tests/balance_report.txt", FileAccess.WRITE)
	if file:
		file.store_string(text + "\n")
