extends Control
## Үндсэн цэс: Тоглох (нэр асууна; анх удаа бол сургалт, дараа нь горим сонгох), Онлайн (үүсгэх / нэгдэх), Удирдлага, Тохиргоо, Гарах.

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
## Одоогийн хуудасны товчнууд (гарчгийн доор).
var buttons: VBoxContainer
var page := "main"
var first: Button
var name_edit: LineEdit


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
	buttons = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	var hint := Label.new()
	hint.text = "Сум, Enter: сонгох   ·   Esc: буцах"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	box.add_child(hint)
	_show_page("main")


## Цэсний хуудас: main (Тоглох, Онлайн, Удирдлага, Тохиргоо, Гарах), name (нэр асуух), play (горимууд),
## training (Бэлтгэлд AI хөдлөх эсэх), online (үүсгэх, нэгдэх).
func _show_page(name: String) -> void:
	page = name
	name_edit = null
	for c in buttons.get_children():
		buttons.remove_child(c)
		c.queue_free()
	match name:
		"main":
			first = _button(buttons, "Тоглох", _on_start)
			# Хөтөч (itch.io) дээр ENet/UPnP ажиллахгүй, цонх хаах ч боломжгүй тул онлайн ба «Гарах» нуугдана
			if not OS.has_feature("web"):
				_button(buttons, "Онлайн", _show_page.bind("online"))
			_button(buttons, "Удирдлага", _open_panel.bind(ControlsHelp))
			_button(buttons, "Тохиргоо", _open_settings)
			if OS.has_feature("web"):
				_label(buttons, "Онлайн тоглоом: татаж авах хувилбарт (Windows / Linux)")
			else:
				_button(buttons, "Гарах", get_tree().quit)
		"name":
			_label(buttons, "Таны нэр?")
			name_edit = LineEdit.new()
			name_edit.text = Game.player_name()
			name_edit.placeholder_text = "Нэрээ бичнэ үү"
			name_edit.max_length = Game.NAME_MAX
			name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_edit.custom_minimum_size = Vector2(360, 44)
			name_edit.add_theme_font_size_override("font_size", PixelFont.SMALL)
			name_edit.text_submitted.connect(func(_t): _submit_name())
			buttons.add_child(name_edit)
			_button(buttons, "Үргэлжлүүлэх", _submit_name)
			_button(buttons, "Буцах", _show_page.bind("main"))
			name_edit.grab_focus()
			return
		"play":
			var who := Game.player_name()
			_label(buttons, "Тоглогч: %s" % who)
			var save := Game.journey_save()
			if not save.is_empty():
				first = _button(buttons, "Аялал үргэлжлүүлэх (тулаан %d / %d)" % [int(save["stage"]) + 1, Run.STAGES.size()], _continue_journey)
				_button(buttons, "Шинэ аялал", _start.bind(Game.Mode.RUN))
			else:
				first = _button(buttons, "Аялал (6 тулаан, босс)", _start.bind(Game.Mode.RUN))
			_button(buttons, "Нэг удаагын тулаан", _start.bind(Game.Mode.VERSUS_AI))
			_button(buttons, "2 тоглогч (P1 vs P2, нэг компьютер)", _start.bind(Game.Mode.TWO_PLAYER))
			_button(buttons, "Бэлтгэл", _show_page.bind("training"))
			_button(buttons, "Сургалт", _start.bind(Game.Mode.TUTORIAL))
			_button(buttons, "Буцах", _show_page.bind("main"))
			_journey_summary()
		"training":
			_label(buttons, "Бэлтгэл: хязгааргүй амь, бүх хөзөр")
			first = _button(buttons, "AI хөдөлгөөнтэй (хялбар)", _start_training.bind(false))
			_button(buttons, "AI хөдөлгөөнгүй (хүүхэлдэй)", _start_training.bind(true))
			_button(buttons, "Буцах", _show_page.bind("play"))
		"online":
			_label(buttons, "Онлайн")
			first = _button(buttons, "Тоглоом үүсгэх", _open_lobby.bind(true))
			_button(buttons, "Нэгдэх", _open_lobby.bind(false))
			_button(buttons, "Буцах", _show_page.bind("main"))
	first.grab_focus()


## Аяллын түүх: хэд эхэлсэн, хэд ялсан, хамгийн алс хүрсэн шат, сүүлийн аялалууд.
func _journey_summary() -> void:
	var st := Game.journey_stats()
	if int(st["runs"]) == 0:
		return
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	var lines: Array = ["Аялал: %d дууссан · %d ялсан · хамгийн алс %d / %d" % [st["runs"], st["wins"], st["best"], Run.STAGES.size()]]
	for h in Array(st["history"]).slice(0, 3):
		lines.append("%s   %s   (%d тулаан ялсан)" % [h.get("date", ""), "ЯЛСАН" if h.get("won", false) else "ялагдсан", int(h.get("stages", 0))])
	l.text = "\n".join(lines)
	buttons.add_child(l)


## «Тоглох»: нэр байхгүй бол нэр асууна; дараа нь анх удаа бол шууд сургалт (дууссаны дараа цэс рүү автоматаар буцна),
## бусад үед горим сонгох хуудас.
func _on_start() -> void:
	if Game.player_name() == "":
		_show_page("name")
	elif Game.tutorial_done():
		_show_page("play")
	else:
		_start(Game.Mode.TUTORIAL)


func _submit_name() -> void:
	if name_edit == null:
		return
	var n := name_edit.text.strip_edges()
	if n == "":
		name_edit.placeholder_text = "Нэр хоосон байж болохгүй"
		return
	Game.set_player_name(n)
	_on_start()


func _continue_journey() -> void:
	Game.mode = Game.Mode.RUN
	Game.run = Run.from_dict(Game.journey_save())
	get_tree().change_scene_to_file("res://main.tscn")


func _label(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
	parent.add_child(l)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and box.visible and page != "main":
		_show_page("play" if page == "training" else "main")
		get_viewport().set_input_as_handled()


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
		# Тохиргоонд нэр сольсон бол «Тоглох» хуудасны «Тоглогч: …» шинэчлэгдэнэ
		_show_page(page))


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


func _start_training(dummy: bool) -> void:
	Game.training_dummy = dummy
	_start(Game.Mode.TRAINING)


func _start(mode: Game.Mode) -> void:
	Game.mode = mode
	Game.run = Run.start(randi()) if mode == Game.Mode.RUN else null
	if Game.run != null:
		Game.save_journey(Game.run)
	get_tree().change_scene_to_file("res://main.tscn")
