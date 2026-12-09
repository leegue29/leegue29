extends Node
## 메뉴 화면 촬영 (2026-12-06): 타이틀·직업 고르기·로비 탭을 띄우고 정한 시간에 PNG로 저장.
## 게임 저장은 건드리지 않음 (user://test_saves/). 창 모드로 실행해야 그림이 찍힘.
## 실행 (game 폴더에서):
##   godot --path . --resolution 640x360 res://tools/ui_shots.tscn -- --screen=title --out=C:/shots/title.png
##   --screen : title(슬롯 화면) · classes(직업 고르기) · lobby(출진 탭) · chars · fusion · shop · system · tutorial(영상, --at=초 또는 --at=46,53,60 여러 장)
##   --filled=1 : 보통 슬롯에 저장이 있는 것처럼 (타이틀) / 명단 5명 (로비)
##   --at=1.5 : 몇 초 뒤에 찍을지   --lang=en : 화면 언어   --w=640 --h=400 : 16:10 등 창 크기

var _args: Dictionary = {}
var _time: float = 0.0
var _done: bool = false
var _shot_i: int = 0
var _screen: Node


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _arg("lang", "") != "":
		TranslationServer.set_locale(_arg("lang", ""))
	SaveManager.use_dir("user://test_saves/ui_shots/")
	SaveManager.account = {}
	for d: int in SaveManager.SLOT_COUNT:
		DirAccess.remove_absolute(SaveManager.slot_path(d))
	var screen: String = _arg("screen", "title")
	var filled: bool = _arg("filled", "0") == "1"
	if screen != "title" or filled:
		GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
		GameState.set_flag("starter_pack", "done")   # 초보팩 창이 화면을 가리지 않게
		if filled:
			for id: String in ["paladin", "elf", "mage"]:
				var c: Dictionary = Collection.add_char(id, "B")
				GameState.profile["roster"].append(c["uid"])
			GameState.profile["highest"] = 17
			GameState.profile["gold"] = 48250
			GameState.current_floor = 18
		if screen == "title":
			SaveManager.save_current()
			GameState.profile = {}
	match screen:
		"tutorial":   # 조작 튜토리얼 영상 재생 화면 (자막 겹침)
			TutorialVideo.next_scene = "res://tools/ui_shots.tscn"
			_screen = (load(TutorialVideo.SCENE) as PackedScene).instantiate()
		"title", "classes":
			_screen = (load("res://scenes/ui/title.tscn") as PackedScene).instantiate()
		_:
			_screen = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(_screen)
	if screen == "classes":
		(func() -> void: _screen.call("_pick_slot", 1)).call_deferred()
	elif screen in ["chars", "fusion", "shop", "system"]:
		(func() -> void: _screen.call("_set_tab", screen)).call_deferred()
	var w: int = int(_arg("w", "0"))
	if w > 0:
		get_window().size = Vector2i(w, int(_arg("h", "360")))


func _arg(k: String, d: String) -> String:
	return String(_args.get(k, d))


func _process(delta: float) -> void:
	_time += delta
	# --at=46,53,60 처럼 여러 시각이면 out 이름 뒤에 _시각을 붙여 차례로 저장 (튜토리얼 영상 확인용, 2026-12-09)
	var times: PackedStringArray = _arg("at", "1.5").split(",")
	if _done or _shot_i >= times.size() or _time < float(times[_shot_i]):
		return
	var out: String = _arg("out", "user://ui_shot.png")
	if times.size() > 1:
		out = out.get_basename() + "_" + times[_shot_i] + ".png"
	_shot_i += 1
	_done = _shot_i >= times.size()
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	img.save_png(out)
	print("[UiShots] 저장: ", out)
	if _done:
		get_tree().quit()
