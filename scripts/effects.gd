extends Node2D
## Тулааны мэдрэмж: цохилтын гэрэл, тоос, цагираг, дэлгэцийн чичиргээ, дуу.
## Fighter-ийн `fx` дохиог хүлээн авна. Зөвхөн харагдах/сонсогдох зүйл, тоглоомын логикт нөлөөлөхгүй.

const PixelFont := preload("res://scripts/pixel_font.gd")
const CardSpirit := preload("res://scripts/card_spirit.gd")
const Cards := preload("res://scripts/cards.gd")
const SFX_DIR := "res://assets/sfx/"
## audio/ хавтасны дуунууд. segments: файл дотор хэд хэдэн дуу байвал эхлэх цэгүүд (санамсаргүй нэгийг),
## length: хэдэн секунд тоглуулах (0 = бүтэн). Энд байхгүй нэр нь assets/sfx/<нэр>.wav-аас (байвал) уншина.
const AUDIO := {
	"hit_light": {"path": "res://audio/hitting_each_other.wav", "segments": [0.05, 1.25, 2.45], "length": 0.45},
	"hit_heavy": {"path": "res://audio/hitting_each_other.wav", "segments": [0.05, 1.25, 2.45], "length": 0.6},
	"block": {"path": "res://audio/if_hit_shield.mp3", "length": 0.8},
	"jump": {"path": "res://audio/jumpsound.mp3"},
	"swing": {"path": "res://audio/swordswishsound.mp3"},
}
const SFX_NAMES := ["hit_light", "hit_heavy", "block", "break", "swing", "jump", "land", "ko", "balance", "select"]
const PLAYER_COUNT := 8
const SHAKE_DECAY := 14.0
const MAX_SHAKE := 18.0
const SCREEN := Rect2(0, 0, 1280, 720)
const CENTER := Vector2(640, 360)

## false бол (жишээ нь тэнцвэрийн симуляцид) огт ажиллахгүй.
static var enabled := true

var parts: Array = []
var spirits := {}
var shake := 0.0
var camera: Camera2D
var rng := RandomNumberGenerator.new()
var sounds := {}
## Тоглуулагч бүрийг зогсоох хугацаа (length-тэй дуу).
var stop_at := {}
var players: Array = []
var next_player := 0
## Ялалтын үед камер ялагч руу ойртоно.
var focus_target := CENTER
var focus_zoom := 1.0
var confetti_time := 0.0
var confetti_pos := Vector2.ZERO
var confetti_colors: Array = []


func _ready() -> void:
	if not enabled:
		set_process(false)
		return
	rng.randomize()
	camera = Camera2D.new()
	camera.position = CENTER
	add_child(camera)
	camera.make_current()
	for n in AUDIO:
		if ResourceLoader.exists(AUDIO[n]["path"]):
			sounds[n] = load(AUDIO[n]["path"])
	for n in SFX_NAMES:
		if sounds.has(n):
			continue
		var path: String = SFX_DIR + n + ".wav"
		if ResourceLoader.exists(path):
			sounds[n] = load(path)
	for i in PLAYER_COUNT:
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		players.append(p)


func watch_fighter(f) -> void:
	if not enabled:
		return
	f.fx.connect(on_fx)
	var spirit := CardSpirit.new(f)
	spirits[f] = spirit
	add_child(spirit)
	f.skill_used.connect(_on_skill_used)
	f.skill_impact.connect(_on_skill_impact.bind(spirit))


func _on_skill_used(f, card: Dictionary) -> void:
	var pos: Vector2 = f.global_position + Vector2(0, -70)
	pos = pos.clamp(Vector2(90, 60), Vector2(1190, 640))
	skill_text(Cards.display_name(card), pos, Cards.role_color(card), spirits[f])


func _on_skill_impact(card: Dictionary, pos: Vector2, dir: int, spirit: CardSpirit) -> void:
	var id: String = card.get("id", "")
	if not enabled or not CardSpirit.SPIRITS.has(id):
		return
	var color: Color = CardSpirit.SPIRITS[id][1]
	if spirit.id == id:
		spirit.flash = 1.0
	match id:
		"turtle", "spikeshell", "fox":
			_ring(pos, 68.0, 0.24, color)
			_sparks(pos, 0.0, 10, 320.0, color)
		"bear", "mammoth", "wolf", "griffin", "falcon":
			var angle := deg_to_rad(float(Cards.MOVES[card["move"]]["angle"]))
			var axis := Vector2(cos(angle) * dir, sin(angle))
			for i in range(-1, 2):
				parts.append({"kind": "claw", "pos": pos + axis.orthogonal() * i * 12.0, "vel": axis * 90.0,
					"life": 0.2, "max": 0.2, "drag": 4.0, "color": color})
		_:
			_ring(pos, 48.0, 0.22, color)
			_sparks(pos, dir, 8, 460.0, color)


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for p in stop_at.keys():
		if now >= stop_at[p]:
			p.stop()
			stop_at.erase(p)
	shake = minf(shake, MAX_SHAKE) * exp(-SHAKE_DECAY * delta)
	if shake < 0.1:
		shake = 0.0
	camera.offset = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake
	var k := 1.0 - exp(-4.0 * delta)
	camera.position = camera.position.lerp(focus_target, k)
	camera.zoom = camera.zoom.lerp(Vector2(focus_zoom, focus_zoom), k)
	if confetti_time > 0.0:
		confetti_time -= delta
		for i in 3:
			_confetti(confetti_pos + Vector2(rng.randf_range(-260.0, 260.0), -300.0))
	for p in parts:
		p["life"] -= delta
		p["pos"] += p["vel"] * delta
		p["vel"] *= maxf(1.0 - p["drag"] * delta, 0.0)
		if p["kind"] == "confetti":
			p["vel"].y += 260.0 * delta
			p["spin"] += delta * 8.0
	parts = parts.filter(func(p): return p["life"] > 0.0)
	queue_redraw()


## kind: hit, block, break, swing, jump, land, ko, balance, stun (уур хилэн), thorns (өргөс), slam (газар мөргөлт).
## dir: цохилтын чиглэл (+1 баруун, -1 зүүн, 0 бүх тийш). strength: 0..1.
func on_fx(kind: String, pos: Vector2, dir: float, strength: float, color: Color = Color(1.0, 0.92, 0.55)) -> void:
	if not enabled:
		return
	match kind:
		"hit":
			_sparks(pos, dir, 5 + int(strength * 12.0), 260.0 + strength * 520.0, color)
			_ring(pos, 26.0 + strength * 40.0, 0.18, Color(1, 1, 1))
			shake += strength * 9.0
			_play("hit_heavy" if strength > 0.55 else "hit_light", 1.0 - strength * 0.25)
		"block":
			_sparks(pos, dir, 5, 200.0, Color(0.6, 0.85, 1.0))
			_ring(pos, 30.0, 0.14, Color(0.6, 0.85, 1.0))
			_play("block")
		"break":
			_sparks(pos, 0.0, 18, 420.0, Color(0.6, 0.85, 1.0))
			_ring(pos, 80.0, 0.3, Color(0.6, 0.85, 1.0))
			shake += 6.0
			_play("break")
		"swing":
			_play("swing", 0.9 + strength * 0.3, -6.0)
		"jump":
			_dust(pos, 3 + int(strength * 3.0), 70.0)
			_play("jump", 1.0, -10.0)
		"land":
			_dust(pos, 3 + int(strength * 6.0), 60.0 + strength * 90.0)
			if strength > 0.35:
				_play("land", 1.0, -6.0 - (1.0 - strength) * 6.0)
		"ko":
			var p: Vector2 = pos.clamp(SCREEN.position + Vector2(30, 30), SCREEN.end - Vector2(30, 30))
			var d: float = signf(CENTER.x - p.x)
			_sparks(p, d, 34, 900.0, Color(1.0, 0.8, 0.4))
			_ring(p, 150.0, 0.5, Color(1.0, 0.8, 0.4))
			_ring(p, 90.0, 0.35, Color(1, 1, 1))
			shake += 14.0
			_play("ko")
		"balance":
			_ring(pos, 120.0, 0.5, Color(1.0, 0.85, 0.3))
			_play("balance")
		"stun":
			# Толгой дээр эргэлдэх одод
			for i in 4:
				var life := 0.7
				parts.append({"kind": "star", "pos": pos, "vel": Vector2.ZERO, "life": life, "max": life, "drag": 0.0,
					"size": 5.0, "color": color, "spin": TAU * i / 4.0})
			_ring(pos, 22.0, 0.3, color)
		"thorns":
			_sparks(pos, dir, 8, 260.0, color)
			shake += 2.0
		"slam":
			_dust(pos, 12, 200.0)
			_ring(pos, 70.0, 0.35, color)
			shake += 8.0
			_play("hit_heavy", 0.7)


## Ялалт: камер ялагч руу ойртож, конфетти бууна. slow_motion бол 0.8 секунд удаашруулна.
func victory(pos: Vector2, color: Color, slow_motion: bool) -> void:
	if not enabled:
		return
	# Тайзнаас гадна харагдахгүйн тулд камерын төвийг хязгаарлана
	focus_zoom = 1.6
	var half := SCREEN.size / (2.0 * focus_zoom)
	focus_target = Vector2(clampf(pos.x, half.x, SCREEN.size.x - half.x), clampf(pos.y - 40.0, half.y, SCREEN.size.y - half.y))
	confetti_pos = pos
	confetti_colors = [color, color.lightened(0.4), Color(1.0, 0.85, 0.3), Color.WHITE]
	confetti_time = 2.5
	_ring(pos, 120.0, 0.6, Color(1.0, 0.85, 0.3))
	_sparks(pos, 0.0, 24, 500.0, Color(1.0, 0.85, 0.3))
	_play("ko")
	if slow_motion:
		Engine.time_scale = 0.3
		get_tree().create_timer(0.8, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func _confetti(pos: Vector2) -> void:
	var life := rng.randf_range(1.2, 2.0)
	parts.append({"kind": "confetti", "pos": pos, "vel": Vector2(rng.randf_range(-80.0, 80.0), rng.randf_range(0.0, 120.0)),
		"life": life, "max": life, "drag": 0.6, "size": rng.randf_range(4.0, 8.0), "spin": rng.randf_range(0.0, TAU),
		"color": confetti_colors[rng.randi_range(0, confetti_colors.size() - 1)]})


## Тусгай нүүдэл хийхэд хөзрийн нэр тулаанчийн дээр гарч, дээшлээд алга болно.
func skill_text(text: String, pos: Vector2, color: Color, spirit: CardSpirit = null) -> void:
	if not enabled:
		return
	parts.append({"kind": "text", "pos": pos, "vel": Vector2.ZERO, "life": 0.9, "max": 0.9, "drag": 0.0,
		"size": 0.0, "color": color, "text": text, "spirit": spirit, "card": spirit.id if spirit else null})


func play_sound(name: String) -> void:
	_play(name)


func _play(name: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if not sounds.has(name):
		return
	var p: AudioStreamPlayer = players[next_player]
	next_player = (next_player + 1) % PLAYER_COUNT
	p.stream = sounds[name]
	p.pitch_scale = pitch * rng.randf_range(0.94, 1.06)
	p.volume_db = volume_db
	var spec: Dictionary = AUDIO.get(name, {})
	var segments: Array = spec.get("segments", [0.0])
	p.play(segments[rng.randi_range(0, segments.size() - 1)])
	var length: float = spec.get("length", 0.0)
	if length > 0.0:
		stop_at[p] = Time.get_ticks_msec() + int(length * 1000.0 / maxf(pitch, 0.1))
	else:
		stop_at.erase(p)


func _sparks(pos: Vector2, dir: float, count: int, speed: float, color: Color) -> void:
	for i in count:
		var ang: float
		if dir == 0.0:
			ang = rng.randf_range(0.0, TAU)
		else:
			ang = (0.0 if dir > 0.0 else PI) + rng.randf_range(-1.0, 1.0)
		var sp := speed * rng.randf_range(0.4, 1.0)
		var life := rng.randf_range(0.14, 0.3)
		parts.append({"kind": "spark", "pos": pos, "vel": Vector2.from_angle(ang) * sp, "life": life, "max": life,
			"drag": 4.0, "size": rng.randf_range(10.0, 26.0), "color": color})


func _dust(pos: Vector2, count: int, spread: float) -> void:
	for i in count:
		var life := rng.randf_range(0.25, 0.45)
		parts.append({"kind": "dust", "pos": pos + Vector2(rng.randf_range(-12.0, 12.0), 0.0),
			"vel": Vector2(rng.randf_range(-1.0, 1.0) * spread, rng.randf_range(-40.0, -10.0)), "life": life, "max": life,
			"drag": 3.0, "size": rng.randf_range(4.0, 8.0), "color": Color(0.85, 0.82, 0.78)})


func _ring(pos: Vector2, radius: float, life: float, color: Color) -> void:
	parts.append({"kind": "ring", "pos": pos, "vel": Vector2.ZERO, "life": life, "max": life, "drag": 0.0,
		"size": radius, "color": color})


func _draw() -> void:
	for p in parts:
		var t: float = p["life"] / p["max"]
		var c: Color = p["color"]
		match p["kind"]:
			"claw":
				var axis: Vector2 = p["vel"].normalized()
				var mid: Vector2 = p["pos"]
				draw_line(mid - axis * 52.0 * t, mid + axis * 44.0, Color(c, t), 8.0 * t)
				draw_line(mid - axis * 40.0 * t, mid + axis * 38.0, Color(Color.WHITE, t), 3.0 * t)
			"spark":
				var v: Vector2 = p["vel"]
				if v.length() > 1.0:
					draw_line(p["pos"], p["pos"] - v.normalized() * p["size"] * t, Color(c, t), 2.0 + 3.0 * t)
			"dust":
				draw_circle(p["pos"], p["size"] * (1.0 + (1.0 - t) * 1.2), Color(c, 0.45 * t))
			"star":
				var ang: float = p["spin"] + (1.0 - t) * TAU * 1.5
				var sp: Vector2 = p["pos"] + Vector2(cos(ang) * 20.0, sin(ang) * 7.0)
				draw_circle(sp, p["size"], Color(c, minf(t * 2.0, 1.0)))
			"text":
				var font := PixelFont.font()
				var spirit: CardSpirit = p["spirit"]
				if spirit and spirit.visible:
					if spirit.id != p["card"]:
						continue
					p["pos"] = spirit.label_position()
				var tp: Vector2 = p["pos"] + Vector2(-100, -(1.0 - t) * 24.0)
				draw_string(font, tp + Vector2(2, 2), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 200, PixelFont.SMALL, Color(0, 0, 0, 0.7 * minf(t * 3.0, 1.0)))
				draw_string(font, tp, p["text"], HORIZONTAL_ALIGNMENT_CENTER, 200, PixelFont.SMALL, Color(c, minf(t * 3.0, 1.0)))
			"confetti":
				# Эргэлдэх цаас: өргөн нь sin-ээр өөрчлөгдөнө
				var w: float = p["size"] * absf(sin(p["spin"]))
				draw_rect(Rect2(p["pos"] - Vector2(w, p["size"]) / 2.0, Vector2(maxf(w, 1.0), p["size"])), Color(c, minf(t * 2.0, 1.0)))
			"ring":
				var r: float = p["size"] * (1.0 - pow(t, 2.0) * 0.6)
				draw_arc(p["pos"], r, 0.0, TAU, 40, Color(c, t), 2.0 + 4.0 * t)
