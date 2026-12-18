extends Node2D
## Тулаанч бүрийн ард нэг сүнс зурна. Нүүдлийн төлөвийг зөвхөн уншина.

const Fighter := preload("res://scripts/fighter.gd")
const Cards := preload("res://scripts/cards.gd")
const ATLAS := preload("res://assets/spirits.png")
const SHADER := preload("res://scripts/spirit.gdshader")

## Атласын хүрээ, туяаны өнгө, өргөн.
const SPIRITS := {
	"wolf": [Rect2(4, 5, 324, 305), Color("8fd6ff"), 128],
	"bear": [Rect2(332, 4, 316, 310), Color("ffb65c"), 136],
	"falcon": [Rect2(650, 0, 322, 310), Color("7ce8ff"), 132],
	"snake": [Rect2(975, 8, 310, 299), Color("93ef84"), 117],
	"bull": [Rect2(1289, 0, 330, 311), Color("ff8c72"), 132],
	"rabbit": [Rect2(6, 322, 322, 289), Color("a5f5da"), 105],
	"hedgehog": [Rect2(332, 325, 310, 292), Color("ffb473"), 108],
	"turtle": [Rect2(647, 324, 324, 291), Color("6ce4bb"), 120],
	"deer": [Rect2(974, 310, 310, 324), Color("ffda82"), 123],
	"fox": [Rect2(1287, 316, 332, 310), Color("ff9956"), 120],
	"griffin": [Rect2(0, 626, 329, 330), Color("91bfff"), 130],
	"dragon": [Rect2(334, 629, 314, 326), Color("ff7955"), 130],
	"mammoth": [Rect2(650, 633, 321, 322), Color("c8afff"), 138],
	"unicorn": [Rect2(975, 640, 312, 316), Color("edb6ff"), 121],
	"spikeshell": [Rect2(1288, 639, 331, 309), Color("67efe2"), 122],
}

var base_width := 0.0
var fighter: Fighter
var sprite := Sprite2D.new()
var shader_material := ShaderMaterial.new()
var id := ""
var tint := Color.WHITE
var slot := -1
var age := 0.0
var fade := 0.0
var flash := 0.0
var direction := 1
var strike := 0.0
var progress := 0.0
var charge := 0.0


func _init(f: Fighter) -> void:
	fighter = f
	z_as_relative = false
	visible = false
	sprite.texture = ATLAS
	sprite.region_enabled = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shader_material.shader = SHADER
	sprite.material = shader_material
	add_child(sprite)
	fighter.skill_used.connect(_cast)


func _cast(_f, card: Dictionary) -> void:
	id = card.get("id", "")
	visible = SPIRITS.has(id)
	if not visible:
		return
	var spec: Array = SPIRITS[id]
	var cell: Rect2 = spec[0]
	tint = spec[1]
	base_width = spec[2]
	sprite.region_rect = cell
	shader_material.set_shader_parameter("cell", Vector4(cell.position.x, cell.position.y, cell.size.x, cell.size.y))
	shader_material.set_shader_parameter("aura", tint)
	# Хөзрийг дурын сувагт тавьж болдог тул бодитоор хэрэглэсэн сувгийг авна.
	slot = Cards.SLOT_MOVES.find(fighter.attack_name)
	age = 0.0
	fade = 0.0
	flash = 0.65
	strike = 0.0
	progress = 0.0
	charge = 0.0


func _process(delta: float) -> void:
	if not fighter.visible or fighter.celebrating:
		visible = false
		return
	var casting := fighter.state == Fighter.State.ATTACK and not fighter.attack_card.is_empty()
	# Rollback-аар засагдсан нүүдэлд skill_used дохио ирээгүй байж болно.
	if casting and (not visible or id != fighter.attack_card.get("id") or slot != Cards.SLOT_MOVES.find(fighter.attack_name)):
		_cast(fighter, fighter.attack_card)
	if not visible:
		return
	# Нүүдэл дуусаж сарних үед ч сүнсний төв тулаанчийг дагана.
	global_position = fighter.visual_center()
	direction = fighter.facing
	if fighter.hitstop > 0.0:
		delta = 0.0
	age += delta
	flash = maxf(0.0, flash - delta * 7.0)
	if casting:
		fade = 0.0
		charge = clampf(fighter.charge_mult() - 1.0, 0.0, 1.0)
		var move: Dictionary = fighter.moves[fighter.attack_name]
		var elapsed := fighter.attack_time - fighter._startup(move)
		var active: float = move["active"]
		progress = clampf(elapsed / active, 0.0, 1.0)
		# Хоёр дахь дайралт, хүч цуглуулах, шонхрын хөөрөлт бүгд нүүдлийн цагаар явна.
		strike = smoothstep(-0.055, 0.045, elapsed) * (1.0 - smoothstep(active, active + 0.18, elapsed))
	else:
		# Цохиулбал хурдан арилна.
		fade += delta / (0.16 if fighter.state == Fighter.State.HITSTUN else 0.29)
		if fade >= 1.0:
			visible = false
			return
	_pose()
	shader_material.set_shader_parameter("age", age)
	shader_material.set_shader_parameter("flash", flash)
	shader_material.set_shader_parameter("dissolve", fade)
	queue_redraw()


func _pose() -> void:
	var emerge := smoothstep(0.0, 0.11, age)
	var angle := 0.0
	match id:
		"bear", "mammoth":
			angle = -0.09 * charge + 0.16 * strike
		"falcon":
			angle = -0.18 + strike * 0.48
		"hedgehog":
			angle = TAU * progress
		"fox":
			angle = 0.08 * sin(age * 12.0)
		"rabbit", "deer", "unicorn":
			angle = -0.15 * strike
		"wolf", "griffin":
			angle = clampf(fighter.velocity.y * 0.0003, -0.2, 0.21) * strike
	sprite.rotation = angle * direction
	sprite.flip_h = direction < 0
	var width := base_width * (0.82 + 0.36 * emerge + 0.12 * charge + 0.07 * strike + 0.05 * flash)
	sprite.scale = Vector2.ONE * width / sprite.region_rect.size.x
	sprite.self_modulate.a = (0.36 + 0.64 * emerge) * (1.0 - fade * 0.65)


func label_position() -> Vector2:
	var height := sprite.region_rect.size.y * sprite.scale.y
	var pos := global_position - Vector2(0, height * 0.5 + 13.0)
	return pos.clamp(Vector2(90, 60), Vector2(1190, 640))


func _draw() -> void:
	# Ард нь цөөн оч үлдээнэ. Чиглэл солигдоход хамт эргэнэ.
	for i in 8:
		var t := fmod(age * 1.5 + i * 0.38197, 1.0)
		var x := -(0.25 + 0.42 * t) * base_width * direction
		var y := sin(i * 17.0) * 31.0 - 20.0 * t
		var p := Vector2(x, y)
		var size := 2.0 if i % 3 != 0 else 3.0
		var opacity := sin(t * PI) * (1.0 - fade) * 0.78
		draw_rect(Rect2(p.round(), Vector2.ONE * size), Color(tint.lightened(0.35), opacity))
