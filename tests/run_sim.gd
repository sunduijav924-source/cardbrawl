extends SceneTree
## Roguelike хүндийн дарааллын шалгалт: AI тоглогч бүтэн run-ууд тоглож, шат бүрийн ялах хувийг хэвлэнэ.
## godot --headless --fixed-fps 60 --path . -s tests/run_sim.gd -- [run-ы тоо] [seed] [тоглогч AI-ын чадвар]
## Шагналыг санамсаргүй сонгоно (хөзөр эсвэл сайжруулалт).

const Game := preload("res://scripts/game.gd")
const Run := preload("res://scripts/run.gd")
const Ai := preload("res://scripts/ai.gd")
const Effects := preload("res://scripts/effects.gd")
const FighterScript := preload("res://scripts/fighter.gd")

const ACTIONS := ["left", "right", "jump", "down", "light", "heavy", "shield", "special"]
const TAPS := ["jump", "light", "heavy", "special"]
const FIGHT_LIMIT := 240.0

var runs := 40
var base_seed := 1
var skill := 1.0
var attempts: Array = []
var stage_wins: Array = []
var cleared := 0
var reached: Array = []


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	if args.size() > 1:
		base_seed = int(args[1])
	if args.size() > 2:
		skill = float(args[2])
	Effects.enabled = false
	for i in Run.STAGES.size():
		attempts.append(0)
		stage_wins.append(0)
	var rng := RandomNumberGenerator.new()
	for n in runs:
		seed(base_seed * 1000 + n)
		var run = Run.start(base_seed * 1000 + n)
		rng.seed = run.seed_value
		while not run.finished:
			var idx: int = run.stage
			attempts[idx] += 1
			var player_won: bool = await _fight(run)
			if player_won:
				stage_wins[idx] += 1
			run.finish_fight(player_won)
			if player_won and not run.finished:
				var offered: Array = run.offer_rewards(rng)
				run.take_reward(offered[rng.randi_range(0, offered.size() - 1)])
		if run.won:
			cleared += 1
	_report()
	quit(0)


func _fight(run) -> bool:
	Game.mode = Game.Mode.RUN
	Game.run = run
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	main.run = null
	main.p1_ai = Ai.new("p1_", main.match_seed + 2)
	main.p1_ai.difficulty = skill
	var elapsed := 0.0
	while not main.game_over and elapsed < FIGHT_LIMIT:
		await physics_frame
		for p in main.card_layer.get_children():
			if "picks" in p:
				for pk in p.picks:
					pk["ai"] = true
		if not main.get_tree().paused:
			elapsed += 1.0 / 60.0
	var won: bool = main.game_over and main.fighters[0].stocks > 0
	if won:
		run.capture(main.fighters[0])
	for prefix in ["p1_", "p2_"]:
		for a in ACTIONS:
			Input.action_release(prefix + a)
	main.queue_free()
	paused = false
	await physics_frame
	return won


func _report() -> void:
	print("=== Roguelike: %d run, тоглогч AI чадвар %.2f, seed %d ===" % [runs, skill, base_seed])
	for i in Run.STAGES.size():
		var s: Dictionary = Run.STAGES[i]
		print("Шат %d %-20s AI %.2f, %d амь: %3d оролдлого, ялсан %5.1f%%" % [i + 1, s["name"], s["difficulty"], s["stocks"],
			attempts[i], 100.0 * stage_wins[i] / maxf(attempts[i], 1)])
	print("Run бүхэлд нь дуусгасан: %d / %d (%.1f%%)" % [cleared, runs, 100.0 * cleared / runs])
	print("RAW %s %s %d %d" % [str(attempts), str(stage_wins), cleared, runs])
