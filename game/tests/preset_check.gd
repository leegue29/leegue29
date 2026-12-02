extends Node
## 명단 프리셋·층 정보 화면(기획서 2-7) 점검.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/preset_check.tscn

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[PresetCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_presets()
	_floor_info()
	await _lobby()
	GameState.profile = {}
	print("[PresetCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _presets() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var a: Dictionary = Collection.add_char("elf", "C")
	var b: Dictionary = Collection.add_char("mage", "C")
	_ok(Collection.presets().size() == 3, "프리셋 칸 3개")
	var first: Array = p["roster"].duplicate()
	Collection.preset_save(0)
	p["roster"] = [int(a["uid"]), int(b["uid"])]
	Collection.preset_save(1)
	_ok(Collection.preset_load(2) == -1 and p["roster"] == [int(a["uid"]), int(b["uid"])], "빈 프리셋은 불러와도 명단 그대로")
	_ok(Collection.preset_load(0) == 0 and p["roster"] == first, "프리셋 1 불러오기: %s" % str(p["roster"]))
	# 불러온 명단을 고쳐도 프리셋은 그대로 (복사본)
	p["roster"].append(int(a["uid"]))
	_ok(Collection.presets()[0] == first, "명단을 바꿔도 저장된 프리셋은 안 바뀜")
	# 캐릭터를 없애면 프리셋에서도 빠짐
	Collection.remove_char(int(b["uid"]))
	_ok(Collection.presets()[1] == [int(a["uid"])], "분해·합성된 캐릭터는 프리셋에서도 빠짐")
	# 저장 파일에 남은 예전 uid는 불러올 때 걸러짐
	Collection.presets()[2] = [int(a["uid"]), 99999]
	_ok(Collection.preset_load(2) == 1 and p["roster"] == [int(a["uid"])], "없는 캐릭터는 빼고 불러옴 (빠진 수 1)")
	# 저장·불러오기를 거쳐도 유지
	SaveManager.save_current()
	var saved: Array = Collection.presets().duplicate(true)
	GameState.load_profile(SaveManager.load_slot(int(GameState.difficulty)))
	var loaded: Array = Collection.presets()
	var same: bool = loaded.size() == saved.size()
	for i: int in mini(loaded.size(), saved.size()):
		same = same and (loaded[i] as Array).map(func(v: Variant) -> int: return int(v)) == (saved[i] as Array).map(func(v: Variant) -> int: return int(v))
	_ok(same, "저장 파일에 프리셋이 남음")
	_ok(Collection.preset_load(0) == 0, "불러온 저장(JSON 숫자)으로도 프리셋 사용")


func _floor_info() -> void:
	var f1: Dictionary = FloorInfo.compute(1)
	_ok(f1["recommend"] == ["mage", "dwarf"], "1층 추천 직업 매직 유저·드워프: %s" % str(f1["recommend"]))
	var ids: Array = f1["monsters"].map(func(m: Dictionary) -> String: return m["id"])
	_ok(ids.has("1") and not ids.has("19") and not ids.has("20"), "1층 주력 몬스터에 훈련 대상(골렘·허수아비)은 없음: %s" % str(ids))
	var f5: Dictionary = FloorInfo.compute(5)
	_ok(f5["monsters"][0]["id"] == "5" and f5["monsters"][0]["new"], "5층: 새 몬(숲 거미)이 맨 앞, ★ 표시")
	_ok(f5["weak"][0][0] == "fire", "섹터 1 잘 듣는 속성 1위 화염: %s" % str(f5["weak"]))
	_ok(f5["monsters"].size() <= int(DataDB.get_tuning()["floor_info"]["max_monsters"]), "표시 수 상한")
	var f10: Dictionary = FloorInfo.compute(10)
	_ok(f10["boss_id"] == "grog" and f10["boss"].has("weakness"), "10층 보스 그로그 속성 %s / 약점 %s" % [f10["boss"].get("element"), f10["boss"].get("weakness")])
	var f22: Dictionary = FloorInfo.compute(22)
	_ok(f22["recommend"] == ["mage", "dwarf", "fighter"] and f22["reason_key"] == "INFO_REASON_S2", "22층 추천: 섹터 2 표")
	_ok(FloorInfo.matched(f22, ["fighter", "thief", "mage"]) == 2, "명단 중 추천 직업 수")
	_ok(FloorInfo.elem_text("back|heavy") == tr("ELEM_BACK") + "/" + tr("ELEM_HEAVY"), "여러 약점 글: %s" % FloorInfo.elem_text("back|heavy"))
	# 1~40층 모든 몬·속성에 번역이 있음
	var missing: Array = []
	for f: int in range(1, 41):
		var info: Dictionary = FloorInfo.compute(f)
		for m: Dictionary in info["monsters"]:
			for key: String in ["MON_" + String(m["id"])]:
				if tr(key) == key and not missing.has(key):
					missing.append(key)
			for e: String in (String(m["element"]) + "|" + String(m["weakness"])).split("|", false):
				if tr("ELEM_" + e.to_upper()) == "ELEM_" + e.to_upper() and not missing.has(e):
					missing.append(e)
		if tr(info["reason_key"]) == info["reason_key"]:
			missing.append(info["reason_key"])
	_ok(missing.is_empty(), "1~40층 몬스터·속성·이유 번역 빠짐 없음 %s" % str(missing))


func _lobby() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame   # 화면 다시 그리기는 한 프레임에 한 번 (실제 입력처럼)
	lobby.call("_set_mid_view", "info")
	await get_tree().process_frame   # 화면 다시 그리기는 한 프레임에 한 번 (실제 입력처럼)
	_ok(_has_text(lobby, tr("INFO_MONSTERS")), "로비 층 정보 칸이 보임")
	lobby.call("_set_mid_view", "roster")
	await get_tree().process_frame   # 화면 다시 그리기는 한 프레임에 한 번 (실제 입력처럼)
	lobby.call("_toggle_preset_save")
	await get_tree().process_frame   # 화면 다시 그리기는 한 프레임에 한 번 (실제 입력처럼)
	lobby.call("_press_preset", 1)
	await get_tree().process_frame   # 화면 다시 그리기는 한 프레임에 한 번 (실제 입력처럼)
	_ok(not (Collection.presets()[1] as Array).is_empty() and not bool(lobby.get("_preset_save")), "로비에서 저장 → 프리셋 2번에 저장, 저장 모드 꺼짐")
	GameState.profile["roster"] = [int(GameState.profile["roster"][0])]
	lobby.call("_press_preset", 1)
	await get_tree().process_frame   # 화면 다시 그리기는 한 프레임에 한 번 (실제 입력처럼)
	_ok(GameState.profile["roster"].size() == (Collection.presets()[1] as Array).size() and GameState.profile["roster"].size() > 1, "로비에서 프리셋 2번 불러오기")
	await get_tree().process_frame   # 미뤄 둔 포커스가 끝난 뒤 지움
	lobby.free()


func _has_text(n: Node, t: String) -> bool:
	if n is Label and (n as Label).text.contains(t):
		return true
	for c: Node in n.get_children():
		if _has_text(c, t):
			return true
	return false
