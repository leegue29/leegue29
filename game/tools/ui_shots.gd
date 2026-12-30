extends Node
## 메뉴 화면 촬영 (2026-12-06): 타이틀·직업 고르기·로비 탭을 띄우고 정한 시간에 PNG로 저장.
## 게임 저장은 건드리지 않음 (user://test_saves/). 창 모드로 실행해야 그림이 찍힘.
## 실행 (game 폴더에서):
##   godot --path . --resolution 640x360 res://tools/ui_shots.tscn -- --screen=title --out=C:/shots/title.png
##   --screen : title(슬롯 화면) · classes(직업 고르기) · lobby(출진 탭) · chars · fusion · shop · system · gear(장비 아이콘 모음) · equip(무기 고르기 창) · tutorial(영상, --at=초 또는 --at=46,53,60 여러 장)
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
		"gear":   # 장비 아이콘 모음: 등급 6줄 × 12종 + 반지 (2026-12-29)
			_screen = _gear_sheet()
		"title", "classes":
			_screen = (load("res://scenes/ui/title.tscn") as PackedScene).instantiate()
		_:
			_screen = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(_screen)
	if screen == "classes":
		(func() -> void: _screen.call("_pick_slot", 1)).call_deferred()
	elif screen in ["chars", "fusion", "items", "shop", "system"]:
		if screen == "items":
			for id: String in Consumables.ids():
				Consumables.add(id, 3)
		(func() -> void: _screen.call("_set_tab", screen)).call_deferred()
	elif screen == "enhance":   # 장비 강화 화면
		Collection.add_item("longsword", "S")
		(func() -> void:
			_screen.call("_set_tab", "items")
			_screen.call("_items_set_mode", "enhance")).call_deferred()
	elif screen == "warn":   # 드래곤 조건 미달 창
		(func() -> void:
			_screen.add_child(DragonWarning.new().setup(20, DifficultyRules.penalty(20, DifficultyRules.roster_members()), true))).call_deferred()
	elif screen in ["pack", "menu"]:   # 카드 팩 · 전멸 메뉴
		(func() -> void:
			var cs: CardScreen = CardScreen.new()
			_screen.add_child(cs)
			if screen == "pack":
				GameState.set_flag("starter_pack", "pending")
				cs.show_pack(CardRewards.open_starter_pack(), tr("STARTER_TITLE"), tr("STARTER_SUB"))
			else:
				cs.show_menu(tr("PAUSE_TITLE"), ["next", "retry", "lobby"], {}, [tr("REQ_SHIELD_HELP_FUSION")])
				cs.ribbon.play(tr("FX_FIRST_CLEAR"))).call_deferred()
	elif screen == "equip":
		var fighter: Dictionary = GameState.profile["chars"][0]
		for g: String in ["B", "A", "S", "SS", "SSS"]:
			Collection.add_item("longsword", g)
		(func() -> void:
			_screen.call("_set_tab", "chars")
			_screen.set("_char_uid", int(fighter["uid"])); _screen.call("_open_equip_picker", "weapon")).call_deferred()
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


func _gear_sheet() -> Control:
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.12, 0.1, 0.15)
	back.size = Vector2(640, 360)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 12
	grid.position = Vector2(24, 8)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	back.add_child(grid)
	for g: String in ["C", "B", "A", "S", "SS", "SSS"]:
		for k: String in Collection.item_kinds():
			if k != "ring":
				grid.add_child(UiKit.item_icon({"kind": k, "grade": g}, 40))
	for e: String in DataDB.get_tuning()["ring"]["elements"]:
		grid.add_child(UiKit.item_icon({"kind": "ring", "grade": "S", "element": e}, 40))
	return back
