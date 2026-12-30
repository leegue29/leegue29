extends Node
## 메뉴 화면 캡처 (창 모드에서만): 타이틀, 직업 고르기, 로비 탭 5개, 층 정보·명단 프리셋, 캐릭터 장비 고르기, 카드 보상, 드래곤 도전 조건, 설정 탭, 일시정지.
## 실행: godot --path . res://tests/ui_shots.tscn -- --shots=폴더
## 실제 저장은 건드리지 않음 (user://test_saves_ui/).

var _dir: String = ""
var _steps: Array[Callable] = []
var _wait: int = 0
var _node: Node
var _lang: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # 일시정지 화면도 찍음
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--lang="):
			_lang = arg.trim_prefix("--lang=")   # 번역·글꼴 넘침 확인용 (저장 안 함)
		elif arg.begins_with("--device="):
			GameInput.device = arg.trim_prefix("--device=")   # 버튼 이름 확인용 (xbox / playstation / deck)
		elif arg.begins_with("--window="):
			# 다른 화면 비율 확인용 (예: 스팀 덱 1280x800)
			var wh: PackedStringArray = arg.trim_prefix("--window=").split("x")
			DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	SaveManager.use_dir("user://test_saves_ui/")
	if _lang != "":
		GameSettings.set_value("language", _lang)
	SaveManager.delete_slot(1)
	_steps = [
		func() -> void: _show("res://scenes/ui/title.tscn"),
		func() -> void: _shot("01_title"),
		func() -> void: _node.call("_pick_slot", 1),
		func() -> void: _shot("02_class"),
		func() -> void: _sample_profile(),
		func() -> void: _show("res://scenes/ui/lobby.tscn"),
		func() -> void: _shot("03_sortie"),
		func() -> void: (func() -> void:
			_node.call("_set_mid_view", "roster")
			_node.call("_press_cell", 1, 0)).call(),
		func() -> void: _shot("04_roster_pick"),
		func() -> void: (func() -> void:
			_node.set("_picker", "")
			Collection.preset_save(0)
			_node.set("_floor", 10)
			_node.call("_set_mid_view", "info")).call(),
		func() -> void: _shot("04b_floor_info"),
		func() -> void: _node.call("_set_mid_view", "roster"),
		func() -> void: _node.call("_toggle_preset_save"),
		func() -> void: _shot("04c_preset_save"),
		func() -> void: _node.call("_toggle_preset_save"),
		func() -> void: _node.call("_set_tab", "chars"),
		func() -> void: _shot("05_chars"),
		func() -> void: _node.call("_open_equip_picker", "weapon"),
		func() -> void: _shot("06_equip_pick"),
		func() -> void: (func() -> void:
			_node.call("_set_tab", "fusion")
			_node.set("_fusion_target", int(GameState.profile["chars"][0]["uid"]))
			_node.call("_refresh")).call(),
		func() -> void: _shot("07_fusion"),
		func() -> void: (func() -> void:
			Mythic.add_shards("jade", 42)
			_node.call("_fusion_mythic_mode")).call(),
		func() -> void: _shot("07b_mythic"),
		func() -> void: _node.call("_fusion_mode", false),
		func() -> void: _node.call("_set_tab", "shop"),
		func() -> void: _shot("08_shop"),
		func() -> void: _node.call("_set_tab", "system"),
		func() -> void: _shot("09_system"),
		func() -> void: _cards(),
		func() -> void: _shot("10_claw"),
		func() -> void: (func() -> void:
			for c: Node in _node.get_children():
				if c is ClawScreen:
					(c as ClawScreen).closed.emit()
			_node.set("_floor", 20)
			_node.call("_set_tab", "sortie")).call(),
		func() -> void: _shot("11_sortie_dragon"),
		func() -> void: (func() -> void:
			var s: SettingsMenu = SettingsMenu.new()
			add_child(s)
			_node = s).call(),
		func() -> void: _shot("12_settings_game"),
		func() -> void: _node.call("_set_tab", "controls"),
		func() -> void: _shot("13_settings_controls"),
		func() -> void: _node.call("_set_tab", "access"),
		func() -> void: _shot("14_settings_access"),
		func() -> void: (func() -> void:
			_node.queue_free()
			_node = null
			GameState.profile = {}
			GameState.current_floor = 3
			_show("res://scenes/stages/floor.tscn")).call(),
		func() -> void: _node.call("open_pause"),
		func() -> void: _shot("15_pause"),
		func() -> void: ((_node as FloorStage)._pause_menu as PauseMenu)._open_info(),
		func() -> void: _shot("16_party_info"),
	]


func _sample_profile() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	GameState.set_flag("starter_pack", "done")   # 초보팩 창이 로비를 가리지 않게
	var p: Dictionary = GameState.profile
	p["gold"] = 12345
	p["highest"] = 12
	for f: int in range(1, 13):
		p["cleared"][str(f)] = true
	for id: String in ["mage", "elf", "dwarf", "acolyte", "pickpocket"]:
		var c: Dictionary = Collection.add_char(id, ["C", "B", "A"].pick_random())
		Collection.add_char_exp(c, 3000)
		if p["roster"].size() < 5:
			p["roster"].append(c["uid"])
	for k: String in ["longsword", "mace", "ring", "plate_armor", "silk_robe"]:
		Collection.add_item(k, ["C", "B", "A", "S"].pick_random())
	p["packs"]["char_S"] = 3
	Shop.on_floor_first_clear(10)
	SaveManager.save_current()


func _cards() -> void:
	Claw.add_coins(Claw.STAR, 1)
	_node.call("_open_claw")


func _show(path: String) -> void:
	if _node != null:
		_node.queue_free()
	_node = (load(path) as PackedScene).instantiate()
	add_child(_node)


func _shot(name: String) -> void:
	if _dir != "" and DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, name])


func _process(_delta: float) -> void:
	if _wait > 0:
		_wait -= 1
		return
	if _steps.is_empty():
		SaveManager.use_dir(SaveManager.SAVE_DIR)
		get_tree().quit()
		return
	_steps.pop_front().call()
	_wait = 3
