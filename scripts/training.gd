extends Node
## Бэлтгэл: хөзөр, нүүдлийг тайван туршина. Хязгааргүй амь, хялбар AI, бүх онцгой хөзөр нээлттэй.
## Аль нэг тал унахад жинхэнэ тулаан шиг хөзрийн үе (солих цэс) нээгдэнэ. Тоон товчоор:
##   1 — AI ↔ хүүхэлдэй (хөдлөхгүй)   2 — хоёр талын хувийг эхлэх утга руу тэглэх
##   3 — cooldown унтраах / асаах      4 — хөзөр солих (хөзрийн дэлгэц)
## Зөвхөн нэг компьютерийн горимд (онлайн биш), тиймээс rollback-д нөлөөлөхгүй.

const PixelFont := preload("res://scripts/pixel_font.gd")
const Ai := preload("res://scripts/ai.gd")
const Game := preload("res://scripts/game.gd")

const ACCENT := Color(1.0, 0.78, 0.35)

var main
var dummy := false
var no_cooldown := false
var ui: Control


func setup(main_) -> void:
	main = main_
	process_mode = Node.PROCESS_MODE_ALWAYS
	main.auto_respawn = false
	set_dummy(Game.training_dummy)
	var layer := CanvasLayer.new()
	layer.layer = 5
	layer.add_to_group("centered_ui")
	add_child(layer)
	ui = Control.new()
	ui.size = Vector2(1280, 720)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_ui)
	layer.add_child(ui)


func _process(_delta: float) -> void:
	if no_cooldown:
		for f in main.fighters:
			f.slot_cd = [0.0, 0.0, 0.0]
	ui.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or get_tree().paused:
		return
	match event.physical_keycode:
		KEY_1:
			set_dummy(not dummy)
		KEY_2:
			reset_damage()
		KEY_3:
			no_cooldown = not no_cooldown
		KEY_4:
			main._card_phase()
		_:
			return
	get_viewport().set_input_as_handled()


## Хүүхэлдэй: P2 юу ч дарахгүй (цохилт, нүүдлийг тайван туршина).
func set_dummy(on: bool) -> void:
	dummy = on
	main.input_hooks[1] = (func() -> int: return 0) if on else null


func reset_damage() -> void:
	for f in main.fighters:
		f.damage = f.start_damage
		f.poison_time = 0.0


## Доод мөр: тулааны товчны заавартай хамт H-ээр нуугдана.
func hints_visible() -> bool:
	return main.key_hints == null or main.key_hints.visible


func _draw_ui() -> void:
	if not hints_visible():
		return
	var font := PixelFont.font()
	var r := Rect2(240, 646, 800, 30)
	ui.draw_rect(r, Color(0.05, 0.04, 0.09, 0.8))
	var text := "БЭЛТГЭЛ   1: %s   2: хувь тэглэх   3: cooldown %s   4: хөзөр солих" % [
		"хүүхэлдэй" if dummy else "AI", "унтраалттай" if no_cooldown else "асаалттай"]
	ui.draw_string(font, r.position + Vector2(0, 21), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, PixelFont.SMALL, ACCENT)
