extends RefCounted
## Сонгосон тоглоомын горим. menu.gd тохируулж, main.gd уншина.

enum Mode { VERSUS_AI, TWO_PLAYER, RUN, ONLINE, TUTORIAL }

static var mode: Mode = Mode.VERSUS_AI
## Roguelike горимын одоогийн run (scripts/run.gd). Бусад горимд null.
static var run = null
## Онлайн тоглолтын тохиргоо: {"transport", "side" (0 = P1/host, 1 = P2), "seed"}. Бусад горимд null.
static var net = null
## Онлайнд хоёр тал ижил хувилбар байх ёстой (өөр бол төлөв зөрнө).
const VERSION := "0.2"
const DEFAULT_PORT := 7777
## Тохиргоо, явц хадгалах файл (тест өөр файл ашиглана).
static var settings_path := "user://cardbrawl.cfg"


static func tutorial_done() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(settings_path) == OK and cfg.get_value("progress", "tutorial_done", false)


static func set_tutorial_done() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("progress", "tutorial_done", true)
	cfg.save(settings_path)
