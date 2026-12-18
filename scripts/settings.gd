extends VBoxContainer
## Тохиргоо: P1, P2-ын гарын товч, дууны хэмжээ, бүтэн дэлгэц. Game.settings_path-д хадгална.
## Товч солих: товчны нүдийг сонгоод (Enter) шинэ товчоо дарна. Esc = цуцлах.

signal closed

const Game := preload("res://scripts/game.gd")
const Controls := preload("res://scripts/controls.gd")
const PixelFont := preload("res://scripts/pixel_font.gd")

const SECTION := "settings"
const CELL := Vector2(170, 34)

## Товч хүлээж буй үйлдэл ("" бол хүлээгээгүй).
var waiting := ""
var buttons := {}
var status: Label
var name_edit: LineEdit


## Хадгалсан дууны хэмжээ, бүтэн дэлгэцийг хэрэглэнэ (цэс эхлэхэд).
static func apply_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(Game.settings_path) != OK:
		return
	_apply_volume(float(cfg.get_value(SECTION, "volume", 80.0)))
	_apply_fullscreen(bool(cfg.get_value(SECTION, "fullscreen", false)))


static func _apply_volume(percent: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(percent, 0.0) / 100.0))
	AudioServer.set_bus_mute(0, percent <= 0.0)


static func _apply_fullscreen(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


static func _save(key: String, value) -> void:
	var cfg := ConfigFile.new()
	cfg.load(Game.settings_path)
	cfg.set_value(SECTION, key, value)
	cfg.save(Game.settings_path)


static func _load(key: String, fallback):
	var cfg := ConfigFile.new()
	cfg.load(Game.settings_path)
	return cfg.get_value(SECTION, key, fallback)


func setup() -> void:
	add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Тохиргоо"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", PixelFont.MEDIUM)
	add_child(title)

	# Тоглогчийн нэр (анх «Тоглох» дээр асуудаг, энд солино)
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 12)
	add_child(name_row)
	var name_label := Label.new()
	name_label.text = "Тоглогчийн нэр:"
	name_row.add_child(name_label)
	name_edit = LineEdit.new()
	name_edit.text = Game.player_name()
	name_edit.placeholder_text = "Нэрээ бичнэ үү"
	name_edit.max_length = Game.NAME_MAX
	name_edit.custom_minimum_size = Vector2(260, 36)
	name_edit.add_theme_font_size_override("font_size", PixelFont.SMALL)
	name_edit.text_submitted.connect(func(_t): save_name())
	name_row.add_child(name_edit)
	var name_save := Button.new()
	name_save.text = "Хадгалах"
	name_save.custom_minimum_size = Vector2(140, 36)
	name_save.pressed.connect(save_name)
	name_row.add_child(name_save)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)
	for head in ["", "P1", "P2"]:
		var l := Label.new()
		l.text = head
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(l)
	var first: Button = null
	for a in Controls.ACTIONS:
		var name := Label.new()
		name.text = Controls.ACTION_NAMES[a]
		name.custom_minimum_size = Vector2(200, CELL.y)
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(name)
		for p in Controls.PREFIXES:
			var b := Button.new()
			b.custom_minimum_size = CELL
			b.pressed.connect(_start_wait.bind(p + a))
			grid.add_child(b)
			buttons[p + a] = b
			if first == null:
				first = b

	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 12)
	add_child(volume_row)
	var volume_label := Label.new()
	volume_label.custom_minimum_size = Vector2(200, 0)
	volume_row.add_child(volume_label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 10
	slider.custom_minimum_size = Vector2(352, 24)
	slider.value = float(_load("volume", 80.0))
	volume_label.text = "Дуу: %d%%" % int(slider.value)
	slider.value_changed.connect(func(v):
		volume_label.text = "Дуу: %d%%" % int(v)
		_apply_volume(v)
		_save("volume", v))
	volume_row.add_child(slider)

	var full := CheckButton.new()
	full.text = "Бүтэн дэлгэц"
	full.button_pressed = bool(_load("fullscreen", false))
	full.toggled.connect(func(on):
		_apply_fullscreen(on)
		_save("fullscreen", on))
	add_child(full)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var reset := Button.new()
	reset.text = "Анхны товч"
	reset.custom_minimum_size = Vector2(200, 40)
	reset.pressed.connect(func():
		Controls.reset_keys()
		status.text = "Анхны товчнууд сэргэлээ."
		_refresh())
	row.add_child(reset)
	var back := Button.new()
	back.text = "Буцах"
	back.custom_minimum_size = Vector2(200, 40)
	back.pressed.connect(_close)
	row.add_child(back)

	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	status.text = "Товчийг сонгоод шинэ товчоо дарна уу."
	add_child(status)
	_refresh()
	first.grab_focus()


## Нэрийг хадгална (хоосон бол хадгалахгүй, хуучин нэр хэвээр).
func save_name() -> void:
	var n := name_edit.text.strip_edges()
	if n == "":
		status.text = "Нэр хоосон байж болохгүй."
		name_edit.text = Game.player_name()
		return
	Game.set_player_name(n)
	name_edit.text = Game.player_name()
	status.text = "Нэр хадгалагдлаа: %s" % Game.player_name()


func _refresh() -> void:
	for action in buttons:
		buttons[action].text = "..." if action == waiting else Controls.key_name(action)


func _start_wait(action: String) -> void:
	waiting = action
	status.text = "«%s» (%s): шинэ товч дарна уу. Esc — цуцлах." % [Controls.ACTION_NAMES[action.substr(3)], action.substr(0, 2).to_upper()]
	_refresh()


func _input(event: InputEvent) -> void:
	if waiting == "" or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var action := waiting
	waiting = ""
	if event.physical_keycode == KEY_ESCAPE:
		status.text = "Цуцаллаа."
	else:
		var swapped := Controls.set_key(action, event.physical_keycode)
		Controls.save_keys()
		status.text = "%s → %s" % [Controls.ACTION_NAMES[action.substr(3)], Controls.key_name(action)]
		if swapped != "":
			status.text += "  (%s %s-тэй солигдлоо)" % [swapped.substr(0, 2).to_upper(), Controls.ACTION_NAMES[swapped.substr(3)]]
	_refresh()
	buttons[action].grab_focus()


func _close() -> void:
	closed.emit()
	queue_free()
