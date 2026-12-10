extends RefCounted
## Оролтын товчлуурыг кодоор бүртгэнэ (Project Settings руу гараар оруулах шаардлагагүй).
## Гарын товчийг тоглогч «Тохиргоо» цэснээс сольж болно, Game.settings_path-д хадгална.
## Controller-ийн товч тогтмол: controller 0 = P1, 1 = P2.

const Game := preload("res://scripts/game.gd")

const ACTIONS := ["left", "right", "jump", "down", "light", "heavy", "shield", "special"]
const ACTION_NAMES := {
	"left": "Зүүн", "right": "Баруун", "jump": "Үсрэх", "down": "Доош",
	"light": "Хөнгөн цохилт", "heavy": "Хүнд цохилт", "shield": "Хаалт", "special": "Тусгай нүүдэл",
}
const PREFIXES := ["p1_", "p2_"]
const DEFAULT_KEYS := {
	"p1_": [KEY_A, KEY_D, KEY_W, KEY_S, KEY_J, KEY_K, KEY_L, KEY_I],
	"p2_": [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_COMMA, KEY_PERIOD, KEY_SLASH, KEY_SEMICOLON],
}
const SECTION := "keys"


static func setup() -> void:
	for i in PREFIXES.size():
		var p: String = PREFIXES[i]
		for k in ACTIONS.size():
			_add(p + ACTIONS[k], [_key(DEFAULT_KEYS[p][k])] + _pad_events(ACTIONS[k], i))
	_add("restart", [_key(KEY_R), _key(KEY_ENTER)])
	_add("card_info", [_key(KEY_TAB)])
	load_keys()


static func _pad_events(action: String, pad: int) -> Array:
	match action:
		"left":
			return [_axis(pad, JOY_AXIS_LEFT_X, -1.0), _btn(pad, JOY_BUTTON_DPAD_LEFT)]
		"right":
			return [_axis(pad, JOY_AXIS_LEFT_X, 1.0), _btn(pad, JOY_BUTTON_DPAD_RIGHT)]
		"jump":
			return [_btn(pad, JOY_BUTTON_A)]
		"down":
			return [_axis(pad, JOY_AXIS_LEFT_Y, 1.0), _btn(pad, JOY_BUTTON_DPAD_DOWN)]
		"light":
			return [_btn(pad, JOY_BUTTON_X)]
		"heavy":
			return [_btn(pad, JOY_BUTTON_B)]
		"shield":
			return [_btn(pad, JOY_BUTTON_LEFT_SHOULDER)]
		"special":
			return [_btn(pad, JOY_BUTTON_Y)]
	return []


## Тухайн үйлдлийн гарын товч (physical keycode). Байхгүй бол 0.
static func key_of(action: String) -> int:
	if not InputMap.has_action(action):
		return 0
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return e.physical_keycode
	return 0


static func key_name(action: String) -> String:
	var code := key_of(action)
	return OS.get_keycode_string(code) if code != 0 else "—"


## Товч оноох. Өөр үйлдэл (аль ч тоглогчийнх) энэ товчийг ашиглаж байвал тэр хоёрын товчийг сольж өгнө.
## Сольсон үйлдлийн нэрийг буцаана (сольсонгүй бол "").
static func set_key(action: String, code: int) -> String:
	var old := key_of(action)
	var swapped := ""
	for p in PREFIXES:
		for a in ACTIONS:
			var other: String = p + a
			if other != action and key_of(other) == code:
				_replace_key(other, old)
				swapped = other
	_replace_key(action, code)
	return swapped


static func _replace_key(action: String, code: int) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	if code != 0:
		InputMap.action_add_event(action, _key(code))


static func save_keys() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Game.settings_path)
	for p in PREFIXES:
		for a in ACTIONS:
			cfg.set_value(SECTION, p + a, key_of(p + a))
	cfg.save(Game.settings_path)


static func load_keys() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(Game.settings_path) != OK:
		return
	for p in PREFIXES:
		for a in ACTIONS:
			if cfg.has_section_key(SECTION, p + a):
				_replace_key(p + a, int(cfg.get_value(SECTION, p + a)))


static func reset_keys() -> void:
	for p in PREFIXES:
		for k in ACTIONS.size():
			_replace_key(p + ACTIONS[k], DEFAULT_KEYS[p][k])
	save_keys()


## Текст доторх {jump}, {special}, {card_info} гэх мэтийг P1-ийн одоогийн товчны нэрээр солино.
static func fmt(text: String) -> String:
	return fmt_for("p1_", text)


## fmt-тэй ижил, гэхдээ тухайн тоглогчийн (prefix = "p1_" / "p2_") товчоор.
static func fmt_for(prefix: String, text: String) -> String:
	if not text.contains("{"):
		return text
	for a in ACTIONS:
		text = text.replace("{%s}" % a, key_name(prefix + a))
	return text.replace("{card_info}", key_name("card_info"))


static func _add(action: String, events: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.5)
	for e in events:
		InputMap.action_add_event(action, e)


static func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


static func _btn(device: int, button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	return e


static func _axis(device: int, axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	return e
