extends Node
## 전직 화면 점검 (전직기획 v1 구현 4단계): 로비 캐릭터 탭 전직 버튼, 두 갈래 비교 카드, 두 번 눌러 전직,
## 갈래 이름·문장, 재전직 경고·레벨 1, 번역 키. 실제 저장은 건드리지 않음 (user://test_saves/).
## 창 모드 + -- --shots=폴더 이면 비교 화면·전직 뒤 화면을 PNG로 저장.

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[AdvanceUiCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var f: Dictionary = Collection.char_by_uid(int(p["roster"][0]))
	f["grade"] = "S"
	f["level"] = 20
	p["gold"] = 50000
	p["flags"].erase("starter_pack")   # 초보팩 창이 화면을 가리지 않게
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	lobby.call("_set_tab", "chars")
	lobby.call("_select_char", int(f["uid"]))
	await get_tree().process_frame
	_ok(_find_button(lobby, tr("ADV_BUTTON")) != null, "캐릭터 화면에 전직 버튼")
	_find_button(lobby, tr("ADV_BUTTON")).pressed.emit()
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("ADV_BLADEMASTER")) and _has_text(lobby, tr("ADV_WARLORD")), "두 갈래 카드 (블레이드마스터·워로드)")
	_ok(_has_text(lobby, tr("SKILL_MYRIAD_SWORDS")) and _has_text(lobby, tr("SKILL_BANNER_SPEAR")), "카드에 바뀌는 필살기 이름")
	await _shot("advance_pick")
	var do_btns: Array = _find_buttons(lobby, tr("ADV_DO"))
	_ok(do_btns.size() == 2, "전직 버튼 2개")
	(do_btns[1] as Button).pressed.emit()
	await get_tree().process_frame
	_ok(not Advance.is_advanced(f) and _find_button(lobby, tr("ADV_CONFIRM")) != null, "한 번 누르면 확인만")
	_find_button(lobby, tr("ADV_CONFIRM")).pressed.emit()
	await get_tree().process_frame
	_ok(Advance.of(f) == "warlord" and int(p["gold"]) == 49000, "두 번 누르면 워로드로 전직, 금화 1000")
	_ok(_has_text(lobby, tr("ADV_WARLORD")) and _has_emblem(lobby), "캐릭터 화면에 갈래 이름·문장")
	await get_tree().create_timer(0.4).timeout
	await _shot("advance_done")
	# 재전직: 성수 없으면 버튼이 꺼져 있고 이유가 보임
	_find_button(lobby, tr("ADV_RE_BUTTON")).pressed.emit()
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("ADV_RE_WARN")) and _has_text(lobby, tr("READVANCE_NO_ITEM")), "재전직 화면: 레벨 1 경고, 성수 없음 이유")
	Advance.add_material(Advance.OBLIVION_WATER, 1)
	lobby.call("_refresh")
	await get_tree().process_frame
	var re: Button = _find_button(lobby, tr("ADV_RE_DO"))
	_ok(re != null and not re.disabled and _find_button(lobby, tr("ADV_CURRENT")) != null, "성수가 있으면 다른 갈래 재전직 버튼, 지금 갈래 표시")
	re.pressed.emit()
	await get_tree().process_frame
	_find_button(lobby, tr("ADV_RE_CONFIRM")).pressed.emit()
	await get_tree().process_frame
	_ok(Advance.of(f) == "blademaster" and int(f["level"]) == 1 and int(p["gold"]) == 29000, "재전직: 블레이드마스터, 레벨 1, 금화 20000")
	# 출진 탭 칸에도 문장
	lobby.call("_set_tab", "sortie")
	await get_tree().process_frame
	_ok(_has_emblem(lobby), "출진 칸에 갈래 문장")
	# 하위 캐릭터는 전직 버튼 없음
	lobby.call("_set_tab", "chars")
	lobby.call("_select_char", int(p["roster"][1]))
	await get_tree().process_frame
	_ok(_find_button(lobby, tr("ADV_BUTTON")) == null, "하위 캐릭터는 전직 버튼 없음")
	# 번역: 세 언어 모두 키가 있음
	var missing: Array = []
	for loc: String in ["ko", "en", "zh_CN"]:
		TranslationServer.set_locale(loc)
		for row: Dictionary in DataDB.get_table("class_advance"):
			var id: String = String(row["id"]).to_upper()
			for key: String in ["ADV_" + id, "ADV_ROLE_" + id, "ADV_PASSIVE_DESC_" + id]:
				if tr(key) == key:
					missing.append("%s:%s" % [loc, key])
		for s: Dictionary in DataDB.get_table("advance_skills"):
			var key2: String = "SKILL_" + String(s["id"]).to_upper()
			if tr(key2) == key2:
				missing.append("%s:%s" % [loc, key2])
	TranslationServer.set_locale("ko")
	_ok(missing.is_empty(), "전직 번역 키 3개 언어 %s" % str(missing.slice(0, 5)))
	GameState.profile = {}
	print("[AdvanceUiCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [arg.trim_prefix("--shots="), name])


func _all(node: Node, out: Array) -> void:
	out.append(node)
	for c: Node in node.get_children():
		_all(c, out)


func _find_buttons(root: Node, text: String) -> Array:
	var nodes: Array = []
	_all(root, nodes)
	return nodes.filter(func(n: Node) -> bool: return n is Button and (n as Button).text == text and (n as Button).is_visible_in_tree())


func _find_button(root: Node, text: String) -> Button:
	var b: Array = _find_buttons(root, text)
	return b[0] if not b.is_empty() else null


func _has_text(root: Node, text: String) -> bool:
	var nodes: Array = []
	_all(root, nodes)
	for n: Node in nodes:
		if (n is Label and (n as Label).text.contains(text)) or (n is Button and (n as Button).text.contains(text)):
			return true
	return false


func _has_emblem(root: Node) -> bool:
	var nodes: Array = []
	_all(root, nodes)
	return nodes.any(func(n: Node) -> bool: return n is BranchEmblem and (n as BranchEmblem).is_visible_in_tree())
