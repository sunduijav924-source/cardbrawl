extends VBoxContainer
## Цэсний «Удирдлага»: P1, P2-ын товч (тохиргооноос), тусгай хослолууд, бусад товч.

signal closed

const Controls := preload("res://scripts/controls.gd")
const PixelFont := preload("res://scripts/pixel_font.gd")

## [тайлбар, хослол] — {..} нь тоглогч бүрийн товчоор солигдоно.
const COMBOS := [
	["Тусгай: дунд", "{special}"],
	["Тусгай: хажуу", "{left}/{right} + {special}"],
	["Тусгай: дээш (сэргэлт)", "{jump} + {special}"],
	["Хоёр дахь үсрэлт", "агаарт {jump}"],
	["Тавцангаас буух / хурдан унах", "{down}"],
	["Хөнгөн цохилт", "{heavy} богино дарах"],
	["Хүнд цохилт", "{heavy} барьж тавих (удаан барих тусам хүчтэй)"],
]


func setup() -> void:
	add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "Удирдлага"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", PixelFont.MEDIUM)
	add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 2)
	add_child(grid)
	for head in ["", "P1", "P2"]:
		grid.add_child(_label(head, Color(1, 0.78, 0.35)))
	for a in Controls.ACTIONS:
		grid.add_child(_label(Controls.ACTION_NAMES[a]))
		grid.add_child(_label(Controls.key_name("p1_" + a)))
		grid.add_child(_label(Controls.key_name("p2_" + a)))
	for c in COMBOS:
		grid.add_child(_label(c[0]))
		grid.add_child(_label(Controls.fmt_for("p1_", c[1])))
		grid.add_child(_label(Controls.fmt_for("p2_", c[1])))
	var other := Label.new()
	other.text = "%s барих: хөзрүүдийг харах    Esc: цэс рүү    Controller: A үсрэх, X/B цохилт, Y тусгай, LB хаалт" \
		% Controls.key_name("card_info")
	other.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	other.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	add_child(other)
	var note := Label.new()
	note.text = "Товчийг «Тохиргоо»-ноос өөрчилнө."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	add_child(note)
	var back := Button.new()
	back.text = "Буцах"
	back.custom_minimum_size = Vector2(200, 40)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		closed.emit()
		queue_free())
	add_child(back)
	back.grab_focus()


func _label(text: String, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	return l
