extends Node2D
## Тайз, 2 тулаанч, HUD-ийг кодоор угсарна.

const PixelFont := preload("res://scripts/pixel_font.gd")
const FighterScript := preload("res://scripts/fighter.gd")
const Controls := preload("res://scripts/controls.gd")
const Cards := preload("res://scripts/cards.gd")
const CardEffects := preload("res://scripts/card_effects.gd")
const Ai := preload("res://scripts/ai.gd")
const Effects := preload("res://scripts/effects.gd")
const Game := preload("res://scripts/game.gd")
const RunReward := preload("res://scripts/run_reward.gd")
const NetSession := preload("res://scripts/net_session.gd")
const Tutorial := preload("res://scripts/tutorial.gd")
const Training := preload("res://scripts/training.gd")
const CardInfo := preload("res://scripts/card_info.gd")
const CardGrid := preload("res://scripts/card_grid.gd")
const ScoreOverlay := preload("res://scripts/score_overlay.gd")
const Music := preload("res://scripts/music.gd")
## Компьютерээр удирдах P2-ын оролтын товчлуурууд (controls.gd-ийн нэртэй адил).
const AI_ACTIONS := ["left", "right", "jump", "down", "heavy", "shield", "special"]
## Дарах мөчид л ажилладаг товчлуурууд. AI эдгээрийг 2 frame дарж, дараа нь сулална (дахин дарахын тулд).
## 2 frame: тулаанч дарсныг нэг frame хоцорч хардаг тул үсрэх + тусгай нь хамт дарагдсан байх ёстой.
const AI_TAP_ACTIONS := ["jump", "heavy", "special"]
## Тулаан дууссаны дараа Enter / R дарж run-аа дуусгаад цэс рүү гарах хугацаа хүртэл хүлээнэ.
const RUN_END_DELAY := 1.8
## Тулаан бүрэн дуусахад (ялагч гарахад) ялалтын анимацийн дараа цэс рүү автоматаар буцах хугацаа (бодит секунд).
const MENU_RETURN_DELAY := 4.0

## Амь алдах хил (дэлгэцээс хажуудаа 350 px, доороо 380 px, дээшээ 450 px): чадвараа (үсрэлт, дээш нүүдэл) ашиглаад тайз руу
## буцах зай. Дэлгэцээс гарсан тулаанчийг ирмэг дээр сумаар заана (_draw_offscreen).
const BLAST_RECT := Rect2(-350, -450, 1980, 1550)
const SPAWNS := [Vector2(480, 380), Vector2(800, 380)]
const MAIN_PLATFORM := Rect2(290, 540, 700, 40)
const SIDE_PLATFORMS := [Rect2(360, 410, 180, 12), Rect2(740, 410, 180, 12)]
const COLORS := [Color("e8593c"), Color("378add")]
## Симуляцийн нэг frame (physics 60 Hz).
const TICK := 1.0 / 60.0
## Амь алдсанаас хөзрийн үе хүртэл (1 секунд).
const RESPAWN_TICKS := 60
## Платформын зургийн дээд гадаргуу мөргөлдөх хил дээр буухаар бага зэрэг дээш тавина.
const PLATFORM_ART_LIFT := 3.0
const HUD_ICON := 36.0
## Жинлүүр: P1-ийн өгсөн − авсан damage. ±BALANCE_LIMIT хүрэхэд тэр тал үнэгүй сайжруулалт авна.
const BALANCE_LIMIT := 30.0
## Жинлүүрийн шагнал: цохилтыг түрүүлж буй тал damage-аасаа энэ хэмжээгээр эдгэрнэ (хамгийн үнэтэй хөзрийн зардал ч буурна).
const BALANCE_HEAL := 5.0
const BALANCE_BAR := Rect2(490, 30, 300, 14)
const MESSAGE_TIME := 2.0

var fighters: Array = []
var hud_labels: Array = []
var card_icons: Array = []
var balance := 0.0
var balance_bar: Control
## false бол жинлүүр хөдөлдөггүй, шагнал олгогдохгүй (сургалтын эхний хэсэг).
var balance_enabled := true
## Жинлүүрийн шагнал олгогдсон үеийн гялбаа (харагдах зүйл, симуляцид нөлөөгүй).
var balance_flash := 0.0
var msg_label: Label
## Зураг байхгүй бол өмнөх шиг энгийн тэгш өнцөгт зурна.
var bg_tex: Texture2D = _load_tex("res://assets/stage/background.png")
var main_platform_tex: Texture2D = _load_tex("res://assets/stage/main_platform.png")
var side_platform_tex: Texture2D = _load_tex("res://assets/stage/side_platform.png")
var game_over := false
## Хөзрийн сугалалтын seed. Онлайнд хоёр тал ижил seed хэрэглэнэ.
var match_seed: int = 0
var rng := RandomNumberGenerator.new()
## Хөзрийн үе (тоглоом зогссон үед ч ажиллана).
var card_layer: CanvasLayer
var ai: Ai
var effects: Node2D
## Roguelike горимд: энэ тулаан дахь run (scripts/run.gd). Бусад горимд null.
var run = null
var run_label: Label
var net_label: Label
## KO болох бүрд голд гарах оноо.
var score_overlay: Control
## Run дууссан (ялсан / ялагдсан) тул Enter дарвал цэс рүү гарна.
var awaiting_exit := false
## Roguelike-д дараагийн тулаан эхлэхэд (шагнал авсны дараа) ялгарна.
signal run_advanced
## Жинлүүрийн шагнал олгогдсон (тэнцвэрийн шалгалтад тоолно).
signal balance_rewarded(winner)
## AI_TAP_ACTIONS бүрийн дарсан frame (тал бүрт): 0 = суллагдсан, 1 = дарсан, 2 = барьж байна.
var ai_tap_frames := [{}, {}]
## Компьютерийн өмнөх frame-д шийдсэн оролт. Компьютер нэг frame хоцорч хэрэгждэг (хүний хариу үйлдэлтэй
## ойролцоо, тэнцвэрийг үүгээр тохируулсан).
var ai_prev_bits := [0, 0]
## P1-ийг компьютер удирдах (тэнцвэрийн симуляцид). Ердийн тоглоомд null.
var p1_ai: Ai
## Тулаанчдын цохилтын дараалал (Fighter.hit_queue).
var hit_queue: Array = []
## Симуляцийн төлөв (rollback-д хадгалагдана):
## frame: симуляц хийсэн frame-ийн тоо. respawn_timer: амь алдсанаас хөзрийн үе хүртэлх frame.
## card_phase_due / game_over_due: sim_tick-ийн дараа хөзрийн үе / тоглоомын төгсгөл эхлэх ёстой.
var frame := 0
var respawn_timer := 0
var card_phase_due := false
var game_over_due := false
## Онлайн тоглолт (scripts/net_session.gd). Бусад горимд null.
var net = null
## Сургалт (scripts/tutorial.gd). Бусад горимд null.
var tutorial = null
## Тулааны доод талын товчны заавар (H товчоор нууна).
var key_hints: Control
## Дэлгэцээс гарсан тулаанчийг ирмэг дээр өнгөт сумаар заана.
var offscreen: Control
## Туршилтын горимд (scripts/training.gd). Бусад үед null.
var training = null
## Тал бүрийн оролтыг гаднаас өгөх (сургалтын хүүхэлдэй). null бол гар эсвэл компьютер.
var input_hooks: Array = [null, null]
## true бол амь алдахад хөзрийн үегүйгээр шууд дахин төрнө (сургалт).
var auto_respawn := false


func _ready() -> void:
	PixelFont.font()
	# paused нь reload_current_scene-ийн дараа ч хадгалагддаг тул эхэнд цэвэрлэнэ.
	get_tree().paused = false
	Engine.time_scale = 1.0
	RenderingServer.set_default_clear_color(Color("1b1b24"))
	Controls.setup()
	_build_background()
	_build_stage()
	_build_fighters()
	effects = Effects.new()
	# Тайз → амьтны сүнс → хоёр тулаанч → цохилтын оч, бичиг.
	effects.z_index = 2
	add_child(effects)
	for f in fighters:
		effects.watch_fighter(f)
	_build_hud()
	if Game.mode == Game.Mode.TUTORIAL:
		tutorial = Tutorial.new()
		add_child(tutorial)
		tutorial.setup(self)
	elif Game.mode == Game.Mode.TRAINING:
		training = Training.new()
		add_child(training)
		training.setup(self)
	_center_ui()
	get_viewport().size_changed.connect(_center_ui)
	# Тулааны хөгжим (цэснээс эхэлсэн тоглолтод; тест, симуляцид алгасна)
	if get_tree().current_scene == self and Effects.enabled:
		var music := Music.new()
		add_child(music)
		music.play_random(Music.BATTLE)
	# Тулааны өмнө хөзрөө сонгоно (цэснээс эхэлсэн тоглолтод; тестүүд main-ийг шууд үүсгэдэг тул алгасна)
	if uses_card_pool() and tutorial == null and get_tree().current_scene == self:
		if net != null:
			net.start_draft()
		else:
			_draft()
	elif run != null and not run.drafted and get_tree().current_scene == self:
		_run_draft()
	elif run != null and get_tree().current_scene == self:
		show_start_score()


func _process(_delta: float) -> void:
	for i in fighters.size():
		var f = fighters[i]
		# Өөрийн талд «Унагах хувь» = дайсны damage: дайсны хөзрийн нийлбэрээс эхэлж, би цохих тусам өснө.
		# Өндөр байх тусам дайсан хол нисэж тайзнаас унахад ойр. Миний damage дайсны талд гарна.
		var foe = f.opponents[0] if not f.opponents.is_empty() else f
		hud_labels[i].text = "%s  Унагах %d%%" % [_hud_name(f), int(round(foe.damage))]
		card_icons[i].queue_redraw()
	offscreen.queue_redraw()
	balance_flash = maxf(balance_flash - _delta * 1.5, 0.0)
	balance_bar.queue_redraw()
	if net != null:
		_update_net_label()
	if Input.is_action_just_pressed("restart"):
		# Тулаан дууссан бол хүлээлгүй шууд цэс рүү
		if awaiting_exit or (net != null and net.disconnected):
			_to_menu()
		elif net == null and tutorial == null and run == null and not game_over:
			get_tree().reload_current_scene()
	if Input.is_action_just_pressed("ui_cancel") and get_tree().current_scene == self:
		_to_menu()


static func _load_tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _draw() -> void:
	if main_platform_tex:
		draw_texture(main_platform_tex, MAIN_PLATFORM.position - Vector2(0, PLATFORM_ART_LIFT))
	else:
		draw_rect(MAIN_PLATFORM, Color("5f5e5a"))
	for r in SIDE_PLATFORMS:
		if side_platform_tex:
			draw_texture(side_platform_tex, r.position - Vector2(0, PLATFORM_ART_LIFT))
		else:
			draw_rect(r, Color("888780"))


## Товчны заавар: товч бүр жижиг хайрцагт, хажууд нь үйлдлийн нэр (тоглогчийн тохируулсан товчоор).
const KEY_HINTS := [["{left}/{right}", "алхах"], ["{jump}", "үсрэх"], ["{down}", "буух"], ["{heavy}", "цохих (барих = хүчтэй)"],
	["{shield}", "хаалт"], ["{special}", "тусгай"], ["Tab", "хөзөр"], ["H", "нуух"], ["Esc", "цэс"]]


func _draw_key_hints() -> void:
	var font := PixelFont.font()
	var items: Array = []
	var total := 0.0
	for h in KEY_HINTS:
		var key: String = Controls.fmt(h[0])
		var kw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL).x + 12.0
		var lw := font.get_string_size(h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL).x
		items.append([key, h[1], kw, lw])
		total += kw + 6.0 + lw + 18.0
	var x := (1280.0 - total) / 2.0
	var y := 690.0
	key_hints.draw_rect(Rect2(x - 10, y - 4, total + 20, 30), Color(0, 0, 0, 0.45))
	for it in items:
		var kr := Rect2(x, y, it[2], 22)
		key_hints.draw_rect(kr, Color(1, 1, 1, 0.9))
		key_hints.draw_string(font, kr.position + Vector2(0, 17), it[0], HORIZONTAL_ALIGNMENT_CENTER, kr.size.x, PixelFont.SMALL,
			Color(0.1, 0.08, 0.15))
		key_hints.draw_string(font, Vector2(kr.end.x + 6, y + 17), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.SMALL,
			Color(1, 1, 1, 0.85))
		x += it[2] + 6.0 + it[3] + 18.0


## Дэлгэцээс гарсан (амьд) тулаанч: ирмэгийн дотор талд өнгөт дугуй, түүн рүү чиглэсэн сум, «P1».
func _draw_offscreen() -> void:
	var font := PixelFont.font()
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720))
	for f in fighters:
		if f.state == FighterScript.State.DEAD or screen.has_point(f.global_position):
			continue
		var inner := screen.grow(-34)
		var at := Vector2(clampf(f.global_position.x, inner.position.x, inner.end.x), clampf(f.global_position.y, inner.position.y, inner.end.y))
		var dir: Vector2 = (f.global_position - at).normalized()
		offscreen.draw_circle(at, 22.0, Color(0, 0, 0, 0.6))
		offscreen.draw_arc(at, 22.0, 0.0, TAU, 24, f.body_color, 3.0)
		var tip := at + dir * 34.0
		var side := dir.orthogonal() * 9.0
		offscreen.draw_colored_polygon(PackedVector2Array([tip, at + dir * 22.0 + side, at + dir * 22.0 - side]), f.body_color)
		offscreen.draw_string(font, at + Vector2(-20, 6), "P%d" % f.player_id, HORIZONTAL_ALIGNMENT_CENTER, 40, PixelFont.SMALL, Color.WHITE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H:
		key_hints.visible = not key_hints.visible
		Game.set_key_hints(key_hints.visible)
		get_viewport().set_input_as_handled()


## HUD: 3 хөзрийн зураг ба хувь, нийт хувь (= өөрийн эхлэх damage). Амь голын цагаан оноогоор (score_overlay). Дэлгэрэнгүйг Tab-аар.
func _draw_card_icons(ctrl: Control, i: int) -> void:
	var f = fighters[i]
	var font := PixelFont.font()
	var spirit: Effects.CardSpirit = effects.spirits.get(f)
	for s in Cards.Slot.size():
		var c: Dictionary = f.slots[s]
		var box := Rect2(s * (HUD_ICON + 8), 18, HUD_ICON, HUD_ICON)
		var pulse := 0.0
		if spirit and spirit.visible and spirit.slot == s:
			pulse = 1.0 - smoothstep(0.0, 0.32, spirit.age)
			box = box.grow(3.0 * pulse)
		ctrl.draw_rect(box.grow(2), Color(0, 0, 0, 0.55))
		var art := Cards.art(c)
		if art:
			ctrl.draw_texture_rect(art, box, false)
		# Cooldown: зураг бараан бүрхүүлээр дүүрч, үлдсэн секунд гарна. Бэлэн үед үүргийн өнгөт доод зураас.
		var cd: float = f.slot_cd[s]
		if cd > 0.0 and not c.is_empty():
			var frac: float = clampf(cd / CardEffects.cooldown(c), 0.0, 1.0)
			ctrl.draw_rect(Rect2(box.position, Vector2(box.size.x, box.size.y * frac)), Color(0, 0, 0, 0.65 * (1.0 - pulse)))
			ctrl.draw_string(font, box.position + Vector2(0, box.size.y / 2.0 + 6), "%.1f" % cd, HORIZONTAL_ALIGNMENT_CENTER,
				HUD_ICON, PixelFont.SMALL, Color.WHITE)
		elif not c.is_empty():
			ctrl.draw_rect(Rect2(box.position + Vector2(0, box.size.y - 3), Vector2(box.size.x, 3)), Cards.role_color(c))
		if pulse > 0.0:
			ctrl.draw_rect(box.grow(1), Color(spirit.tint.lightened(0.4), pulse), false, 3.0)
		ctrl.draw_string(font, Vector2(box.position.x, box.end.y + 18), "%d%%" % int(c.get("cost", 0)),
			HORIZONTAL_ALIGNMENT_CENTER, HUD_ICON, PixelFont.SMALL, Color.WHITE)
	ctrl.draw_string(font, Vector2(0, 18 + HUD_ICON + 40), "Хөзрийн үнэ: %d%%" % int(f.card_cost),
		HORIZONTAL_ALIGNMENT_LEFT, 300, PixelFont.SMALL, Color("8fd694"))
	# «Өшөө»-гөөр хүчирхэгжсэн бол алтан тэмдэг
	if f.empowered:
		var center := Vector2(3 * (HUD_ICON + 8) + 14, 18 + HUD_ICON / 2.0)
		ctrl.draw_circle(center, 12.0, Color(1.0, 0.8, 0.3))
		ctrl.draw_arc(center, 12.0, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 1.5)


## Фон: тусдаа давхаргад дэлгэцийг бүтэн дүүргэнэ (цонх 16:9-өөс өргөн / өндөр байсан ч ирмэг хоосон харагдахгүй).
func _build_background() -> void:
	if bg_tex == null:
		return
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	var bg := TextureRect.new()
	bg.texture = bg_tex
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)


## HUD ба дэлгэцүүд 1280×720-д зохиогдсон: цонх өөр харьцаатай бол голд байрлуулна.
func _center_ui() -> void:
	var extra := (get_viewport_rect().size - Vector2(1280, 720)) / 2.0
	for layer in get_tree().get_nodes_in_group("centered_ui"):
		layer.offset = extra.floor()


func _build_stage() -> void:
	_add_platform(MAIN_PLATFORM, false)
	for r in SIDE_PLATFORMS:
		_add_platform(r, true)


func _add_platform(r: Rect2, one_way: bool) -> void:
	var body := StaticBody2D.new()
	body.position = r.position + r.size / 2.0
	# 1-р давхарга = хатуу газар (бит 1), 3-р давхарга = дундуур буудаг платформ (бит 4)
	body.collision_layer = 4 if one_way else 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = r.size
	shape.shape = rect
	shape.one_way_collision = one_way
	body.add_child(shape)
	add_child(body)


func _to_menu() -> void:
	Game.run = null
	if net != null:
		net.close()
		Game.net = null
	get_tree().change_scene_to_file("res://menu.tscn")


func _build_fighters() -> void:
	run = Game.run if Game.mode == Game.Mode.RUN else null
	var online: bool = Game.mode == Game.Mode.ONLINE and Game.net != null
	if online:
		match_seed = Game.net["seed"]
	else:
		match_seed = run.fight_seed() if run != null else randi()
	rng.seed = match_seed
	for i in 2:
		var f = FighterScript.new()
		f.z_index = 1
		f.player_id = i + 1
		f.prefix = "p%d_" % (i + 1)
		f.set_skin(FighterScript.DEFAULT_SKINS[i])
		f.facing = 1 if i == 0 else -1
		f.blast_rect = BLAST_RECT
		f.position = SPAWNS[i]
		if Game.mode == Game.Mode.TUTORIAL:
			Tutorial.give_cards(f, i)
		elif run != null and i == 0:
			run.apply_to(f)
		elif run != null:
			run.prepare_opponent(f, rng)
			f.stocks = run.current()["stocks"]
		else:
			Cards.deal(f, rng)
			f.stocks = Game.rules()["stocks"]
		f.hit_queue = hit_queue
		add_child(f)
		f.died.connect(_on_fighter_died)
		f.damaged.connect(_on_fighter_damaged)
		f.cooldown_denied.connect(func(ff, sec): effects.skill_text("⏳ %.1fс" % sec, ff.global_position + Vector2(0, -70), Color(1, 1, 1, 0.7)))
		fighters.append(f)
	for f in fighters:
		f.opponents = fighters.filter(func(o): return o != f)
	if run != null:
		_avoid_same_skin()
	# Эхлэх damage = дайсны хөзрийн нийт хувь (хоёулаа үүссэний дараа)
	for f in fighters:
		f.damage = f.start_damage
	if online:
		net = NetSession.new(self, Game.net["transport"], Game.net["side"])
		net.auto_pick = Game.net.get("auto_pick", false)
	elif Game.rules()["ai"] >= 0.0 and Game.mode != Game.Mode.TUTORIAL:
		# Сургалт AI-гүй эхэлж, эцсийн шалгалтад AI үүсгэнэ (tutorial.gd)
		ai = Ai.new("p2_", match_seed + 1)
		ai.difficulty = run.current()["difficulty"] if run != null else Game.rules()["ai"]


func _physics_process(_delta: float) -> void:
	if net != null:
		net.update()
		return
	sim_tick([_local_input(0), _local_input(1)])
	_handle_events()


## Нэг frame-ийн симуляц: цохилт, тулаанчид, амь алдсаны дараах хүлээлт. Оролт нь BTN_* битүүд.
## Rollback-ийн үед нэг physics frame дотор олон удаа дуудагдана.
func sim_tick(inputs: Array) -> void:
	frame += 1
	FighterScript.resolve_hits(hit_queue)
	for i in fighters.size():
		fighters[i].set_input(inputs[i])
	for f in fighters:
		f.sim_step(TICK)
	if respawn_timer > 0:
		respawn_timer -= 1
		if respawn_timer == 0 and not game_over_due:
			card_phase_due = true


## sim_tick-ийн дараа: тоглоомын төгсгөл эсвэл хөзрийн үе (нэг компьютерийн горим).
func _handle_events() -> void:
	if game_over_due and not game_over:
		_end_game()
	elif card_phase_due and not game_over:
		card_phase_due = false
		if auto_respawn:
			new_round(fighters.filter(func(o): return o.state == FighterScript.State.DEAD))
		else:
			_card_phase()


## Тухайн талын оролт: компьютер эсвэл гар. Компьютерийн «дарах» товчийг 2 frame барьж дараа нь сулална.
func _local_input(side: int) -> int:
	if game_over:
		return 0
	var f = fighters[side]
	if input_hooks[side] != null:
		return input_hooks[side].call()
	var brain: Ai = p1_ai if side == 0 else ai
	if brain == null:
		return FighterScript.read_local("p%d_" % (side + 1))
	var want: Array = []
	if not game_over and f.state != FighterScript.State.DEAD:
		want = brain.think(f, fighters[1 - side], MAIN_PLATFORM, TICK)
	var taps: Dictionary = ai_tap_frames[side]
	var bits := 0
	for a in AI_ACTIONS:
		var on := false
		if AI_TAP_ACTIONS.has(a):
			var age: int = taps.get(a, 0)
			if age == 1:
				taps[a] = 2
				on = true
			elif age == 0 and want.has(a):
				taps[a] = 1
				on = true
			else:
				taps[a] = 0
		else:
			on = want.has(a)
		if on:
			bits |= FighterScript.BUTTONS[a]
	# Хүч цуглуулах үед тусгай товчийг барьсаар байна
	if want.has("special_hold"):
		bits |= FighterScript.BTN_SPECIAL
	if want.has("heavy_hold"):
		bits |= FighterScript.BTN_HEAVY
	# Өмнөх үсрэлтийн барьсан товч санамсаргүй «үсрэх + тусгай» (дээш нүүдэл) болгохгүй
	if want.has("special") and not want.has("jump"):
		bits &= ~FighterScript.BTN_JUMP
	var delayed: int = ai_prev_bits[side]
	ai_prev_bits[side] = bits
	return delayed


## Rollback: симуляцид нөлөөлөх бүх төлөв.
func save_state() -> Dictionary:
	return {
		"frame": frame, "balance": balance, "rng": rng.state, "respawn": respawn_timer,
		"card_phase": card_phase_due, "game_over": game_over_due,
		"hits": hit_queue.map(func(h): return [h[0].player_id, h[1].player_id, h[2]]),
		"fighters": fighters.map(func(f): return f.save_state()),
	}


func load_state(st: Dictionary) -> void:
	frame = st["frame"]
	balance = st["balance"]
	rng.state = st["rng"]
	respawn_timer = st["respawn"]
	card_phase_due = st["card_phase"]
	game_over_due = st["game_over"]
	hit_queue.clear()
	for h in st["hits"]:
		hit_queue.append([fighters[h[0] - 1], fighters[h[1] - 1], h[2]])
	for i in fighters.size():
		fighters[i].load_state(st["fighters"][i])


func _update_net_label() -> void:
	var text := "Онлайн · та P%d" % (net.side + 1)
	if net.disconnected:
		text = "Холболт тасарлаа. Enter: цэс"
	elif net.desync_frame >= 0:
		text += " · ЗӨРӨЛТ (desync) frame %d" % net.desync_frame
	net_label.text = text


## Хоёр компьютерийн төлөв ижил эсэхийг шалгах тоо.
func checksum() -> int:
	return hash(save_state())


## Фоны зураг дээр уншигдахуйц болгох хар хүрээ.
static func _outline(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.add_to_group("centered_ui")
	add_child(layer)
	key_hints = Control.new()
	key_hints.size = Vector2(1280, 720)
	key_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_hints.visible = Game.key_hints_on()
	key_hints.draw.connect(_draw_key_hints)
	layer.add_child(key_hints)
	offscreen = Control.new()
	offscreen.size = Vector2(1280, 720)
	offscreen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	offscreen.draw.connect(_draw_offscreen)
	layer.add_child(offscreen)
	for i in 2:
		var l := Label.new()
		l.position = Vector2(40 + i * 820, 24)
		l.add_theme_font_size_override("font_size", PixelFont.MEDIUM)
		_outline(l)
		layer.add_child(l)
		hud_labels.append(l)
		var icons := Control.new()
		icons.position = Vector2(40 + i * 820, 64)
		icons.draw.connect(_draw_card_icons.bind(icons, i))
		layer.add_child(icons)
		card_icons.append(icons)
	msg_label = Label.new()
	msg_label.position = Vector2(0, 240)
	msg_label.size = Vector2(1280, 80)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.add_theme_font_size_override("font_size", PixelFont.LARGE)
	_outline(msg_label)
	layer.add_child(msg_label)
	balance_bar = Control.new()
	balance_bar.draw.connect(_draw_balance)
	layer.add_child(balance_bar)
	score_overlay = ScoreOverlay.new()
	layer.add_child(score_overlay)
	card_layer = CanvasLayer.new()
	card_layer.add_to_group("centered_ui")
	card_layer.layer = 10
	card_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(card_layer)
	if run != null:
		run_label = Label.new()
		run_label.position = Vector2(0, 84)
		run_label.size = Vector2(1280, 30)
		run_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		run_label.add_theme_font_size_override("font_size", PixelFont.SMALL)
		run_label.text = "Тулаан %d / %d   ·   %s" % [run.stage + 1, run.STAGES.size(), run.current()["name"]]
		_outline(run_label)
		layer.add_child(run_label)
	if net != null:
		net_label = Label.new()
		net_label.position = Vector2(0, 84)
		net_label.size = Vector2(1280, 30)
		net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		net_label.add_theme_font_size_override("font_size", PixelFont.SMALL)
		_outline(net_label)
		layer.add_child(net_label)
	var info_layer := CanvasLayer.new()
	info_layer.add_to_group("centered_ui")
	info_layer.layer = 12
	add_child(info_layer)
	var info := CardInfo.new()
	info_layer.add_child(info)
	info.setup(fighters)


## HUD дээрх нэр: нэг компьютерийн горимд P1 нь тоглогчийн оруулсан нэр, бусад үед «P1» / «P2».
func _hud_name(f) -> String:
	if f.player_id == 1 and Game.mode != Game.Mode.ONLINE and Game.mode != Game.Mode.TWO_PLAYER:
		var n := Game.player_name()
		if n != "":
			return n
	return "P%d" % f.player_id


func _on_fighter_damaged(victim, attacker, amount: float) -> void:
	if attacker == victim:
		return
	if not balance_enabled:
		balance = 0.0
		return
	balance += amount if attacker == fighters[0] else -amount
	if absf(balance) < BALANCE_LIMIT:
		return
	var winner = fighters[0] if balance > 0.0 else fighters[1]
	balance = 0.0
	var card: Dictionary = winner.upgrade_card()
	winner.damage = maxf(winner.damage - BALANCE_HEAL, 0.0)
	balance_rewarded.emit(winner)
	if not FighterScript.silent:
		effects.on_fx("balance", Vector2(640, 37), 0.0, 1.0)
		balance_flash = 1.0
		var text := "P%d жинлүүр! Damage −%d%%" % [winner.player_id, int(BALANCE_HEAL)]
		if not card.is_empty():
			text += "  ·  %s хүч +%d%%" % [Cards.display_name(card), int(FighterScript.UPGRADE_POWER * 100.0)]
		_show_message(text)


## Ялагчийн анимаци: баярлах үсрэлт, камер, конфетти, удаан хөдөлгөөн (онлайнаас бусад), бичиг томоос жижиг болно.
func _victory(winner) -> void:
	# Ялагч тайзны гадна нисч эсвэл дахин төрөхийг хүлээж байж болно: тайзан дээр зогсоож баярлуулна (damage хэвээр)
	var dmg: float = winner.damage
	var x := clampf(winner.global_position.x, MAIN_PLATFORM.position.x + 60.0, MAIN_PLATFORM.end.x - 60.0)
	winner.respawn(Vector2(x, MAIN_PLATFORM.position.y - FighterScript.HURT_SIZE.y / 2.0 - 1.0))
	winner.damage = dmg
	winner.invuln = 0.0
	winner.celebrate()
	effects.victory(winner.global_position, winner.body_color, net == null)
	msg_label.text = "P%d ЯЛЛАА!" % winner.player_id
	msg_label.pivot_offset = msg_label.size / 2.0
	msg_label.scale = Vector2(2.2, 2.2)
	msg_label.add_theme_color_override("font_color", winner.body_color.lightened(0.35))
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(msg_label, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_message(text: String) -> void:
	if game_over:
		return
	msg_label.text = text
	await get_tree().create_timer(MESSAGE_TIME).timeout
	if not game_over and msg_label.text == text:
		msg_label.text = ""


## Жинлүүр: голоос P1 тал руу (зүүн) эсвэл P2 тал руу (баруун) хазайна.
func _draw_balance() -> void:
	var r := BALANCE_BAR
	var font := PixelFont.font()
	var t := clampf(balance / BALANCE_LIMIT, -1.0, 1.0)
	var near := absf(t) >= 0.7
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
	balance_bar.draw_string(font, Vector2(r.position.x, r.position.y - 6), "Жинлүүр",
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, Color(1, 1, 1, 0.8))
	balance_bar.draw_rect(r.grow(2), Color(0, 0, 0, 0.6))
	var mid := r.get_center().x
	var fill_w := absf(t) * r.size.x / 2.0
	var fill := Rect2(mid - fill_w, r.position.y, fill_w, r.size.y) if t > 0.0 \
		else Rect2(mid, r.position.y, fill_w, r.size.y)
	var color: Color = COLORS[0] if t > 0.0 else COLORS[1]
	if balance_flash > 0.0:
		color = color.lerp(Color(1.0, 0.85, 0.3), balance_flash)
	balance_bar.draw_rect(fill, color)
	balance_bar.draw_line(Vector2(mid, r.position.y - 3), Vector2(mid, r.end.y + 3), Color.WHITE, 2.0)
	# Хоёр захад шагналын босго
	for edge in [r.position.x, r.end.x]:
		balance_bar.draw_line(Vector2(edge, r.position.y - 4), Vector2(edge, r.end.y + 4), Color(1.0, 0.85, 0.3), 3.0)
	if near:
		balance_bar.draw_rect(r.grow(3), Color(1.0, 0.85, 0.3, 0.4 + 0.5 * pulse), false, 2.0)
	balance_bar.draw_string(font, Vector2(r.position.x - 48, r.end.y), "P1", HORIZONTAL_ALIGNMENT_RIGHT, 40, PixelFont.SMALL, COLORS[0])
	balance_bar.draw_string(font, Vector2(r.end.x + 8, r.end.y), "P2", HORIZONTAL_ALIGNMENT_LEFT, 40, PixelFont.SMALL, COLORS[1])
	var status := ""
	var status_color := Color(1, 1, 1, 0.6)
	if absf(balance) >= 1.0:
		var lead := 1 if balance > 0.0 else 2
		status = "P%d +%d/%d" % [lead, int(absf(balance)), int(BALANCE_LIMIT)]
		status_color = COLORS[lead - 1].lightened(0.3)
	if near:
		status += "  шагнал ойр!"
		status_color = Color(1.0, 0.85, 0.3, 0.7 + 0.3 * pulse)
	balance_bar.draw_string(font, Vector2(r.position.x, r.end.y + 20), status, HORIZONTAL_ALIGNMENT_CENTER, r.size.x,
		PixelFont.SMALL, status_color)


## Симуляцийн нэг хэсэг: frame-ээр тоолно (rollback-д бодит цагийн timer ашиглахгүй).
func _on_fighter_died(f) -> void:
	if game_over_due:
		return
	# Оноо (сүүлийн амь бол ялалтын анимаци гарна, сургалтын хязгааргүй амьд харуулахгүй)
	if f.stocks > 0 and f.stocks < 99 and not FighterScript.silent:
		score_overlay.show_score(fighters, fighters.find(f))
	if f.stocks <= 0:
		game_over_due = true
		return
	# Хүлээх хугацаанд нөгөө нь бас унавал нэг хөзрийн үед хамт орно.
	if respawn_timer == 0 and not card_phase_due:
		respawn_timer = RESPAWN_TICKS


## AI-тай, 2 тоглогч, онлайн, сургалт: тулааны өмнө бүх хөзрөөс сонгоно. Roguelike: run-ы өөрийн хөзрүүдээс (new_picker).
func uses_card_pool() -> bool:
	return Game.mode in [Game.Mode.VERSUS_AI, Game.Mode.TWO_PLAYER, Game.Mode.ONLINE, Game.Mode.TUTORIAL, Game.Mode.TRAINING]


## Бүх горимд шинэ хөзрийн дэлгэц. Roguelike-д зөвхөн өөрийн (гарын) хөзрүүдээс.
func new_picker() -> Control:
	var grid := CardGrid.new()
	grid.hand_mode = run != null
	return grid


## Тулааны өмнө: хоёр тал дурын 3 хөзрийг дурын сувагт тавина.
func _draft() -> void:
	get_tree().paused = true
	var grid := CardGrid.new()
	card_layer.add_child(grid)
	grid.start(fighters, [], rng, 1 if ai else -1, -1, true)
	await grid.finished
	get_tree().paused = false
	show_start_score()


## Тулааны эхэнд голд «3 : 3» оноо (амь хязгааргүй сургалтын хэсэгт биш).
func show_start_score() -> void:
	if fighters.all(func(f): return f.stocks < 99):
		score_overlay.show_score(fighters, -1)


## Roguelike-ийн эхний тулааны өмнө: run-ы 6 хөзрөөс 3-ыг сувагт (үлдсэн нь гарт), төрхөө сонгоно.
func _run_draft() -> void:
	get_tree().paused = true
	var grid := new_picker()
	card_layer.add_child(grid)
	grid.start([fighters[0]], [], rng, -1, -1, true)
	await grid.finished
	run.capture(fighters[0])
	run.drafted = true
	_avoid_same_skin()
	get_tree().paused = false
	show_start_score()


## Өрсөлдөгч тоглогчийн төрхтэй ижил бол өөр төрх авна.
func _avoid_same_skin() -> void:
	if fighters[1].skin == fighters[0].skin:
		fighters[1].set_skin(fighters[0].skin + 1)


## Хөзрийн үе: тоглоомыг зогсоож хоёр тал сонгоно, дараа нь амь алдсан тал дахин төрнө.
func _card_phase() -> void:
	var losers := fighters.filter(func(o): return o.state == FighterScript.State.DEAD)
	get_tree().paused = true
	var picker := new_picker()
	card_layer.add_child(picker)
	picker.start(fighters, losers, rng, 1 if ai else -1)
	await picker.finished
	get_tree().paused = false
	new_round(losers)


## Хэн нэг нь унасны дараа (хөзрийн үеийн дараа): амь алдсан тал дахин төрж, ХОЁР талын хувь хоёулаа хөзрөөр
## шинээр тооцогдоно (start_damage = өөрийн хөзрийн нийт хувь). Амьд үлдсэн талын хуримтлагдсан хувь ч тэглэгдэнэ.
## Онлайнд net_session.gd мөн үүнийг дуудна (хоёр компьютер ижил тооцно).
func new_round(losers: Array) -> void:
	# Унасан хүн байхгүй (жишээ нь сургалт хүүхэлдэйг хүлээх хугацаанаас өмнө өөрөө гаргасан) бол юу ч хийхгүй:
	# эс бөгөөс хичээлийн дунд хүүхэлдэйн өсгөсөн хувь гэнэт тэглэгддэг байсан.
	if losers.is_empty():
		return
	for o in losers:
		o.respawn(SPAWNS[o.player_id - 1] + Vector2(0, -120))
	for f in fighters:
		f.damage = f.start_damage
		f.poison_time = 0.0
		f.poison_acc = 0.0


func _end_game() -> void:
	game_over = true
	var winner = null
	for f in fighters:
		if f.stocks > 0:
			winner = f
	if winner != null:
		_victory(winner)
	if tutorial != null:
		tutorial.on_game_over(winner)
		_return_to_menu_later()
		return
	if run != null:
		_run_after_fight(winner)
		return
	if winner == null:
		msg_label.text = "Тэнцлээ!"
	else:
		msg_label.text = "P%d ЯЛЛАА!" % winner.player_id
	_return_to_menu_later()


## Ялалтын анимацийн дараа цэс рүү буцна (удаан хөдөлгөөнөөс үл хамааран бодит цагаар).
## Тест main-ийг шууд үүсгэдэг тул (current_scene биш) тэр үед буцахгүй.
func _return_to_menu_later() -> void:
	awaiting_exit = true
	if get_tree().current_scene != self:
		return
	await get_tree().create_timer(MENU_RETURN_DELAY, true, false, true).timeout
	if is_inside_tree() and get_tree().current_scene == self:
		_to_menu()


## Roguelike: тулааны дараа. Ялбал хөзрөө хадгалж шагнал сонгоод дараагийн тулаан руу, ялагдвал run дуусна.
func _run_after_fight(winner) -> void:
	if winner == null:
		msg_label.text = "Тэнцлээ. Дахин тулна"
		await get_tree().create_timer(RUN_END_DELAY).timeout
		_next_fight()
		return
	var player_won: bool = winner == fighters[0]
	if player_won:
		run.capture(fighters[0])
	run.finish_fight(player_won)
	if player_won and not run.finished:
		msg_label.text = "Ялалт!"
	elif player_won:
		msg_label.text = "RUN ЯЛАЛТ! Та босс ялав (%d/%d)\nЦэс рүү буцна..." % [run.wins, run.STAGES.size()]
	else:
		msg_label.text = "Run дууслаа. %d тулаан ялсан\nЦэс рүү буцна..." % run.wins
	if run.finished:
		Game.record_journey(run.won, run.wins)
		Game.clear_journey_save()
		_return_to_menu_later()
		return
	await get_tree().create_timer(RUN_END_DELAY).timeout
	var reward := RunReward.new()
	card_layer.add_child(reward)
	reward.start(run, rng)
	await reward.finished
	_next_fight()


func _next_fight() -> void:
	if run != null and not run.finished:
		Game.save_journey(run)
	run_advanced.emit()
	if get_tree().current_scene == self:
		get_tree().reload_current_scene()
