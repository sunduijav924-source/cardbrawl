extends RefCounted
## Сонгосон тоглоомын горим. menu.gd тохируулж, main.gd уншина.

enum Mode { VERSUS_AI, TWO_PLAYER, RUN, ONLINE, TUTORIAL, TRAINING }

static var mode: Mode = Mode.VERSUS_AI

## Горим бүрийн ялгаа НЭГ дор. Үүнээс бусад бүх дүрэм (хөзөр ба зардал, амь алдахад хөзрийн үе, жинлүүр,
## cooldown, шидэлт, ялалт) бүх горимд ижил: main.gd-ийн нэг тулааны логикоор явна.
##   ai: AI-ын чадвар (1.0 = бүрэн AI, -1 = AI байхгүй, P2 нь хүн), stocks: амь (99 = хязгааргүй),
##   all_specials: бүх онцгой хөзөр сонгогдоно (бусад үед зөвхөн Аялалд нээсэн нь).
## Аялал (RUN) нь шат бүрийн AI-ын чадвар, амийг run.gd-ийн STAGES-ээс авна. Сургалтын хичээлүүд хязгааргүй амьтай,
## эцсийн шалгалт энд бичсэн ai/stocks-оор тулна.
const RULES := {
	Mode.VERSUS_AI: {"ai": 0.7, "stocks": 3, "all_specials": false},
	Mode.TWO_PLAYER: {"ai": -1.0, "stocks": 3, "all_specials": false},
	Mode.ONLINE: {"ai": -1.0, "stocks": 3, "all_specials": false},
	Mode.RUN: {"ai": 1.0, "stocks": 3, "all_specials": false},
	Mode.TUTORIAL: {"ai": 0.4, "stocks": 2, "all_specials": false},
	Mode.TRAINING: {"ai": 0.3, "stocks": 99, "all_specials": true},
}
## Бэлтгэлд P2 хөдлөхгүй хүүхэлдэй эсэх (цэснээс сонгоно, тулаанд 1 товчоор солино).
static var training_dummy := false


static func rules() -> Dictionary:
	return RULES[mode]
## Roguelike горимын одоогийн run (scripts/run.gd). Бусад горимд null.
static var run = null
## Онлайн тоглолтын тохиргоо: {"transport", "side" (0 = P1/host, 1 = P2), "seed"}. Бусад горимд null.
static var net = null
## Онлайнд хоёр тал ижил хувилбар байх ёстой (өөр бол төлөв зөрнө).
const VERSION := "0.2"
const DEFAULT_PORT := 7777
## Вэб онлайны танилцуулагч (server/signal, Cloudflare Worker). Хоосон бол вэб онлайн ажиллахгүй.
## Туршихад: хөтчийн хаягт ?signal=ws://127.0.0.1:8787, эсвэл `godot ... -- --signal=ws://...`.
const SIGNAL_URL := "wss://cardbrawl-signal.cardbrawl-signal.workers.dev"


static func signal_url() -> String:
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(location.search).get('signal') || ''")
		if typeof(q) == TYPE_STRING and q != "":
			return q
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--signal="):
			return a.trim_prefix("--signal=")
	return SIGNAL_URL
## Тохиргоо, явц хадгалах файл (тест өөр файл ашиглана).
static var settings_path := "user://cardbrawl.cfg"


static func tutorial_done() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(settings_path) == OK and cfg.get_value("progress", "tutorial_done", false)


## Тоглогчийн нэр (цэсний «Тоглох» дээр анх удаа асууна, тулаанд P1-ийн оронд гарна).
const NAME_MAX := 12


static func player_name() -> String:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	return str(cfg.get_value("profile", "name", ""))


static func set_player_name(name: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("profile", "name", name.strip_edges().left(NAME_MAX))
	cfg.save(settings_path)


## Аяллын (Roguelike) явцыг хадгална: цэсээс гарсан ч «Үргэлжлүүлэх»-ээр үргэлжилнэ.
static func save_journey(run) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("journey", "save", run.to_dict())
	cfg.save(settings_path)


## Хадгалсан аялал (Dictionary), байхгүй бол {}.
static func journey_save() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return {}
	var d = cfg.get_value("journey", "save", {})
	return d if d is Dictionary else {}


static func clear_journey_save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("journey", "save", {})
	cfg.save(settings_path)


## Аялал дуусахад түүхэнд бичнэ: ялсан эсэх, хэдэн тулаан ялсан. Сүүлийн HISTORY_MAX-ыг л хадгална.
const HISTORY_MAX := 5


static func record_journey(won: bool, stages_won: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	var hist: Array = Array(cfg.get_value("journey", "history", []))
	hist.push_front({"won": won, "stages": stages_won, "date": Time.get_date_string_from_system()})
	cfg.set_value("journey", "history", hist.slice(0, HISTORY_MAX))
	cfg.set_value("journey", "runs", int(cfg.get_value("journey", "runs", 0)) + 1)
	cfg.set_value("journey", "wins", int(cfg.get_value("journey", "wins", 0)) + (1 if won else 0))
	cfg.set_value("journey", "best", maxi(int(cfg.get_value("journey", "best", 0)), stages_won))
	cfg.save(settings_path)


## {"runs", "wins", "best", "history"}
static func journey_stats() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	return {"runs": int(cfg.get_value("journey", "runs", 0)), "wins": int(cfg.get_value("journey", "wins", 0)),
		"best": int(cfg.get_value("journey", "best", 0)), "history": Array(cfg.get_value("journey", "history", []))}


## Тулааны доод талын товчны заавар харагдах эсэх (H товчоор солино, хадгалагдана).
static func key_hints_on() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	return cfg.get_value("ui", "key_hints", true)


static func set_key_hints(on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("ui", "key_hints", on)
	cfg.save(settings_path)


## Roguelike-д нээсэн онцгой хөзрүүд (id-ууд). Дараагийн тоглолтуудад хөзрийн дэлгэцэд гарна.
static func unlocked_specials() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return []
	return Array(cfg.get_value("progress", "special_cards", []))


static func unlock_special(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	var ids: Array = Array(cfg.get_value("progress", "special_cards", []))
	if not ids.has(id):
		ids.append(id)
		cfg.set_value("progress", "special_cards", ids)
		cfg.save(settings_path)


static func set_tutorial_done() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("progress", "tutorial_done", true)
	cfg.save(settings_path)
