extends Node
## 체험판 전직 시작 점검 (2026-12-10 사용자 요청 '체험판은 전직 캐릭터를 골라 1~10층'):
## 직업 고르기 화면이 12갈래 목록이 됨, 고른 갈래로 전직한 채 시작, 체험판 저장은 전직이 남고 본편에서 불러오면 풀림, 본편은 그대로.

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[DemoAdvanceCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _buttons(n: Node) -> Array[Button]:
	var out: Array[Button] = []
	for c: Node in n.get_children():
		if c is Button:
			out.append(c as Button)
		out.append_array(_buttons(c))
	return out


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/demo_advance/")
	var demo: Dictionary = DataDB.get_tuning()["demo"]
	_ok(bool(demo.get("start_advance", false)), "설정: 체험판은 전직해서 시작")
	# 1) 본편: 직업 6개, 전직 없이 시작
	Demo.forced = false
	_ok(not Demo.picks_advance(), "본편은 갈래를 고르지 않음")
	var p0: ClassPicker = ClassPicker.new()
	add_child(p0)
	await get_tree().process_frame
	_ok(_buttons(p0).size() == Collection.class_ids().size(), "본편 목록은 직업 %d개 (%d)" % [Collection.class_ids().size(), _buttons(p0).size()])
	p0.queue_free()
	GameState.new_profile(GameState.Difficulty.NORMAL, "elf")
	_ok(not Advance.is_advanced(Collection.char_by_uid(int(GameState.profile["roster"][0]))), "본편 새로 시작은 전직 안 함")
	# 2) 체험판: 12갈래 목록, 누르면 picked_advance
	Demo.forced = true
	_ok(Demo.picks_advance(), "체험판은 갈래를 고름")
	var p1: ClassPicker = ClassPicker.new()
	add_child(p1)
	await get_tree().process_frame
	var bs: Array[Button] = _buttons(p1)
	_ok(bs.size() == 12, "체험판 목록은 전직 12갈래 (%d)" % bs.size())
	var last_bottom: float = 0.0
	for b: Button in bs:
		last_bottom = maxf(last_bottom, b.get_global_rect().end.y)
	_ok(last_bottom <= 336.0, "12갈래 버튼이 화면 안내 줄 위에 들어감 (아래 끝 %.0f)" % last_bottom)
	var got: Array = []
	p1.picked_advance.connect(func(c: String, a: String) -> void: got.append([c, a]))
	bs[2].grab_focus()
	await get_tree().process_frame
	bs[2].pressed.emit()
	var c1: String = Collection.class_ids()[1]
	var a1: String = String(DataDB.get_advances_for_class(c1)[0]["id"])
	_ok(got.size() == 1 and got[0][0] == c1 and got[0][1] == a1, "세 번째 버튼 = 두 번째 직업의 A 갈래 %s" % str(got))
	_ok(p1._shown == a1, "포커스하면 오른쪽 설명이 그 갈래")
	p1.queue_free()
	# 3) 고른 갈래로 전직한 채 시작
	GameState.new_profile(GameState.Difficulty.NORMAL, "elf", "ranger")
	var main: Dictionary = Collection.char_by_uid(int(GameState.profile["roster"][0]))
	_ok(main["id"] == "elf" and Advance.of(main) == "ranger", "시작 직업 캐릭터가 레인저로 전직 %s" % Advance.of(main))
	_ok(String(main["grade"]) == Demo.advance_grade() and int(main["level"]) == Demo.advance_level(), "등급·레벨은 설정값 %s Lv%d" % [main["grade"], int(main["level"])])
	var sub: Dictionary = Collection.char_by_uid(int(GameState.profile["roster"][1]))
	_ok(not Advance.is_advanced(sub), "하위 캐릭터는 전직 없음")
	_ok(Combat.advance_bonus(DataDB.get_advance("ranger")).size() > 0, "갈래 보정이 있음")
	# 4) 저장 → 체험판에서 불러오면 그대로, 본편에서 불러오면 풀림
	var data: Dictionary = JSON.parse_string(JSON.stringify(GameState.profile))
	var d1: Dictionary = data.duplicate(true)
	GameState.load_profile(d1)
	_ok(Advance.of(Collection.char_by_uid(int(GameState.profile["roster"][0]))) == "ranger", "체험판에서 불러와도 전직 그대로")
	Demo.forced = false
	var d2: Dictionary = data.duplicate(true)
	GameState.load_profile(d2)
	_ok(not Advance.is_advanced(Collection.char_by_uid(int(GameState.profile["roster"][0]))), "본편에서 불러오면 전직이 풀림 (조건 등급 미만)")
	# 5) 잘못된 갈래는 무시
	Demo.forced = true
	GameState.new_profile(GameState.Difficulty.NORMAL, "elf", "blademaster")
	_ok(not Advance.is_advanced(Collection.char_by_uid(int(GameState.profile["roster"][0]))), "다른 직업 갈래는 전직 안 됨")
	# 6) 번역
	var missing: Array = []
	for loc: String in ["ko", "en", "zh_CN"]:
		TranslationServer.set_locale(loc)
		for k: String in ["DEMO_PICK_ADVANCE", "DEMO_ADVANCE_HINT", "DEMO_ADVANCE_FROM"]:
			if tr(k) == k:
				missing.append(loc + ":" + k)
	TranslationServer.set_locale("ko")
	_ok(missing.is_empty(), "번역 3개 언어 %s" % str(missing))
	Demo.forced = false
	print("[DemoAdvanceCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
