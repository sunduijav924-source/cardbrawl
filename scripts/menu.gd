extends Control
## Үндсэн цэс: горим сонгоно.

const PixelFont := preload("res://scripts/pixel_font.gd")
const Game := preload("res://scripts/game.gd")
const Run := preload("res://scripts/run.gd")
const Controls := preload("res://scripts/controls.gd")
const Lobby := preload("res://scripts/lobby.gd")
const Settings := preload("res://scripts/settings.gd")
const Music := preload("res://scripts/music.gd")
const ControlsHelp := preload("res://scripts/controls_help.gd")

const BACKGROUND := "res://assets/stage/background.png"


var box: VBoxContainer
var first: Button


func _ready() -> void:
	PixelFont.font()
	Controls.setup()
	Settings.apply_saved()
	var music := Music.new()
	add_child(music)
	music.play_random(Music.MENU)
	RenderingServer.set_default_clear_color(Color("1b1b24"))
	if ResourceLoader.exists(BACKGROUND):
		var bg := TextureRect.new()
		bg.texture = load(BACKGROUND)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		add_child(bg)
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.45)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(dim)
	box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "CardBrawl"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", PixelFont.HUGE)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Хөзөр ба тулаан"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	box.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	box.add_child(spacer)
	var new_player := not Game.tutorial_done()
	if new_player:
		var tip := Label.new()
		tip.text = "Анх удаа тоглож байна уу? Сургалтаас эхлээрэй."
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tip.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
		box.add_child(tip)
		first = _button(box, "Сургалт", _start.bind(Game.Mode.TUTORIAL))
	var run_button := _button(box, "Roguelike (6 тулаан, босс)", _start.bind(Game.Mode.RUN))
	if not new_player:
		first = run_button
	_button(box, "Нэг тулаан: AI-тай", _start.bind(Game.Mode.VERSUS_AI))
	_button(box, "Онлайн: тоглоом үүсгэх", _open_lobby.bind(true))
	_button(box, "Онлайн: нэгдэх", _open_lobby.bind(false))
	if not new_player:
		_button(box, "Сургалт", _start.bind(Game.Mode.TUTORIAL))
	_button(box, "Удирдлага", _open_panel.bind(ControlsHelp))
	_button(box, "Тохиргоо", _open_settings)
	_button(box, "Гарах", get_tree().quit)
	first.grab_focus()
	var hint := Label.new()
	hint.text = "Сум, Enter: сонгох"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	box.add_child(hint)


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 40)
	b.add_theme_font_size_override("font_size", PixelFont.SMALL)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## Цэсний оронд хуудас нээнэ (setup(), closed дохиотой VBoxContainer).
func _open_panel(script: Script) -> void:
	box.visible = false
	var panel = script.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	panel.setup()
	panel.closed.connect(func():
		box.visible = true
		first.grab_focus())


func _open_settings() -> void:
	box.visible = false
	var panel := Settings.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	panel.setup()
	panel.closed.connect(func():
		box.visible = true
		first.grab_focus())


func _open_lobby(host: bool) -> void:
	box.visible = false
	var lobby := Lobby.new()
	lobby.set_anchors_preset(Control.PRESET_CENTER)
	lobby.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lobby.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(lobby)
	lobby.setup(host)
	lobby.closed.connect(func():
		box.visible = true
		first.grab_focus())


func _start(mode: Game.Mode) -> void:
	Game.mode = mode
	Game.run = Run.start(randi()) if mode == Game.Mode.RUN else null
	get_tree().change_scene_to_file("res://main.tscn")
