extends AudioStreamPlayer
## Арын хөгжим: цэсэнд цэсний хөгжим, тулаанд хоёр тулааны хөгжмийн аль нэг нь санамсаргүй.
## Дуусахаараа дахин эхэлнэ. Тоглоом зогссон (хөзрийн үе) ч үргэлжилнэ.

const MENU := ["res://audio/game_starting_main_menu.ogg"]
const BATTLE := ["res://audio/mainbattletheme1.wav", "res://audio/mainbattletheme2.wav"]
const VOLUME_DB := -8.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	volume_db = VOLUME_DB
	finished.connect(play)


## Жагсаалтаас байгаа файлуудаас санамсаргүй нэгийг тоглуулна.
func play_random(paths: Array) -> void:
	var found: Array = paths.filter(func(p): return ResourceLoader.exists(p))
	if found.is_empty():
		return
	stream = load(found[randi() % found.size()])
	play()
