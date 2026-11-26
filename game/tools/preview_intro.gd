extends Node
## 확인용: 드래곤 입장 영상을 바로 재생 (20층 → 40층 차례로, 끝나면 창이 닫힘). 저장 파일은 건드리지 않음.
## 실행 (game 폴더에서):
##   godot --path . res://tools/preview_intro.tscn                  ← 둘 다
##   godot --path . res://tools/preview_intro.tscn -- --floor=40    ← 한 층만
##   godot --path . res://tools/preview_intro.tscn -- --tutorial    ← 조작 튜토리얼 영상

const SELF: String = "res://tools/preview_intro.tscn"

static var _queue: Array = []
static var _started: bool = false


func _ready() -> void:
	if not _started:
		_started = true
		var args: PackedStringArray = OS.get_cmdline_user_args()
		for a: String in args:
			if a.begins_with("--floor="):
				_queue.append("res://config/intro_dragon_%d.json" % int(a.trim_prefix("--floor=")))
			elif a == "--tutorial":
				_queue.append(TutorialVideo.CONFIG)
		if _queue.is_empty():
			_queue = ["res://config/intro_dragon_20.json", "res://config/intro_dragon_40.json"]
	if _queue.is_empty():
		get_tree().quit()
		return
	TutorialVideo.play_then.call_deferred(get_tree(), SELF, String(_queue.pop_front()))
