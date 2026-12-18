extends Control
## Тулаан эхлэхэд «3 : 3», KO болох бүрд буурсан оноог (үлдсэн амь) дэлгэцийн голд цагаан тоогоор харуулна:
## томоос жижиг болж гараад бүдгэрнэ. HUD-д амь өөр газар харагддаггүй тул энэ л амийн тэмдэг.
## Зөвхөн харагдах зүйл, симуляцид нөлөөгүй.

const PixelFont := preload("res://scripts/pixel_font.gd")

const DURATION := 1.4
const BAND := Rect2(0, 250, 1280, 170)

var stocks: Array = [0, 0]
var lost := -1
var shown := false
var elapsed := 0.0


func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Хөзрийн үе тоглоомыг зогсоосон ч дуустлаа тоглоно
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


## loser_index: амь алдсан тоглогч (0 / 1), тулааны эхэнд -1. fighters-ийн stocks аль хэдийн хасагдсан байна.
func show_score(fighters: Array, loser_index: int) -> void:
	for i in 2:
		stocks[i] = maxi(fighters[i].stocks, 0)
	lost = loser_index
	shown = true
	elapsed = 0.0
	visible = true
	pivot_offset = BAND.get_center()
	scale = Vector2(1.6, 1.6)
	modulate.a = 0.0
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_ignore_time_scale(true)
	tween.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "modulate:a", 1.0, 0.15)
	tween.tween_interval(DURATION - 0.55)
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(func(): visible = false)


func _process(delta: float) -> void:
	if visible:
		elapsed += delta
		queue_redraw()


func _draw() -> void:
	if not shown:
		return
	var font := PixelFont.font()
	# Голд зөвхөн цагаан тоо: «P1-ийн амь : P2-ийн амь». Уншигдахуйц болгох бараан сүүдэртэй.
	var text := "%d : %d" % [stocks[0], stocks[1]]
	var y := BAND.get_center().y + 24.0
	for d in [Vector2(4, 4), Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
		draw_string(font, Vector2(d.x, y + d.y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.HUGE * 2, Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, PixelFont.HUGE * 2, Color.WHITE)
