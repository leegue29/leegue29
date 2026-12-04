extends Node
## 설정·일시정지·포션 점검 (기획서 9-5): 설정 값 바꾸기·저장, 언어, 볼륨 버스, 키 바꾸기(겹치면 맞바꿈),
## 피해 숫자 끄기·줄이기, 화면 흔들림 끄기, 포션 회복·개수·쿨타임, 일시정지 메뉴, 설정 화면 탭 전부 그리기.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/settings_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[SettingsCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	SaveManager.device = {}
	GameSettings.apply_all()
	_values()
	_keys()
	_save_load()
	_stage_checks.call_deferred()


func _values() -> void:
	# Steam이 켜져 있으면 언어 기본값은 Steam 언어 (시험 앱 480은 영어)
	var lang: String = SteamService.steam_language() if SteamService.steam_language() != "" else "ko"
	_ok(GameSettings.get_value("language") == lang and GameSettings.get_value("window_scale") is int and GameSettings.get_value("window_scale") == 2,
			"기본값: 언어 %s, 창 크기 ×2 (정수)" % lang)
	var seen: Array = []
	for i: int in 3:
		GameSettings.cycle("damage_numbers", 1)
		seen.append(GameSettings.get_value("damage_numbers"))
	_ok(seen == ["reduced", "off", "on"], "피해 숫자: %s (돌아감)" % str(seen))
	GameSettings.cycle("vol_master", 1)
	var top: int = GameSettings.get_value("vol_master")
	GameSettings.cycle("vol_master", -1)
	_ok(top == 10 and GameSettings.get_value("vol_master") == 9, "볼륨은 10에서 멈추고 ←로 9")
	_ok(AudioServer.get_bus_index("Music") >= 0 and AudioServer.get_bus_index("SFX") >= 0 and AudioServer.get_bus_index("Voice") >= 0,
			"음악·효과음·음성 버스 있음")
	_ok(AudioServer.get_bus_volume_db(0) < -0.5, "전체 볼륨 9 → Master %.1f dB" % AudioServer.get_bus_volume_db(0))
	GameSettings.set_value("vol_music", 0)
	_ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "음악 0 → 음악 버스 끔")
	GameSettings.set_value("language", "en")
	var en: String = tr("PAUSE_TITLE")
	GameSettings.set_value("language", "zh_CN")
	var zh: String = tr("PAUSE_TITLE")
	GameSettings.set_value("language", "ko")
	_ok(en == "Paused" and zh == "暂停" and tr("PAUSE_TITLE") == "일시정지", "언어 바꾸기: %s / %s / %s" % [en, zh, tr("PAUSE_TITLE")])
	GameSettings.set_value("fps_limit", 30)
	_ok(Engine.max_fps == 30, "프레임 제한 30")
	GameSettings.cycle("fps_limit", 3)
	_ok(GameSettings.value_label("fps_limit") == tr("SET_FPS_LIMIT_0") and Engine.max_fps == 0, "프레임 제한 → '%s'" % GameSettings.value_label("fps_limit"))
	_ok(GameSettings.value_label("window_mode") == tr("SET_WINDOW_MODE_WINDOWED") and GameSettings.value_label("vsync") == tr("UI_ON"),
			"값 글자: 창 모드 '%s', 수직 동기화 '%s'" % [GameSettings.value_label("window_mode"), GameSettings.value_label("vsync")])
	# 모든 항목에 번역 키가 있는지
	var missing: Array = []
	for t: Dictionary in GameSettings.tabs():
		if tr("SET_TAB_" + String(t["id"]).to_upper()) == "SET_TAB_" + String(t["id"]).to_upper():
			missing.append(t["id"])
		for id: String in t["items"]:
			if tr("SET_" + id.to_upper()) == "SET_" + id.to_upper():
				missing.append(id)
	for a: String in GameSettings.REBINDABLE:
		if tr("ACTION_" + a.to_upper()) == "ACTION_" + a.to_upper():
			missing.append(a)
	_ok(missing.is_empty(), "설정·동작 이름 번역 키 빠짐 없음 %s" % str(missing))


func _keys() -> void:
	var light: int = GameSettings.key_of("attack_light")
	var heavy: int = GameSettings.key_of("attack_heavy")
	var swapped: String = GameSettings.bind_key("attack_light", heavy)
	_ok(swapped == "attack_heavy" and GameSettings.key_of_map("attack_light") == heavy and GameSettings.key_of_map("attack_heavy") == light,
			"약공격에 강공격 키(%s)를 주면 서로 바뀜" % GameSettings.key_label(heavy))
	_ok(Hud.key_name("attack_light") == GameSettings.key_label(heavy), "화면 키 글자도 바뀜 (%s)" % Hud.key_name("attack_light"))
	var pad: int = 0
	for ev: InputEvent in InputMap.action_get_events("attack_light"):
		if ev is InputEventJoypadButton:
			pad += 1
	_ok(pad > 0, "컨트롤러 버튼은 그대로")
	GameSettings.bind_key("potion", KEY_V)
	_ok(GameSettings.key_of_map("potion") == KEY_V, "포션 키 → V")
	GameSettings.reset_keys()
	_ok(GameSettings.key_of_map("attack_light") == light and GameSettings.key_of_map("potion") == GameSettings.default_key("potion"), "키 기본값으로 되돌리기")


func _save_load() -> void:
	GameSettings.set_value("reduce_flash", true)
	GameSettings.bind_key("jump", KEY_K)
	SaveManager.save_account()
	SaveManager.account = {}
	SaveManager.device = {}
	SaveManager.use_dir("user://test_saves/")
	GameSettings.apply_all()
	_ok(GameSettings.get_bool("reduce_flash") and GameSettings.key_of_map("jump") == KEY_K, "설정이 계정 데이터에 저장되고 다시 읽힘")
	# Steam 클라우드 (2026-12-04): 창 설정은 기기 파일(device.json)에만, 계정 데이터(클라우드)에는 없음
	GameSettings.set_value("window_scale", 3)
	GameSettings.set_value("damage_numbers", "reduced")
	SaveManager.save_account()
	var acc_s: Dictionary = SaveManager.account["settings"]
	_ok(not acc_s.has("window_scale") and acc_s.get("damage_numbers") == "reduced" and SaveManager.device["settings"].get("window_scale") == 3,
			"창 크기는 기기 파일, 피해 숫자는 계정 데이터(클라우드)에")
	SaveManager.account = {}
	SaveManager.device = {}
	SaveManager.use_dir("user://test_saves/")
	_ok(GameSettings.get_value("window_scale") == 3 and GameSettings.get_value("damage_numbers") == "reduced", "기기 설정·계정 설정 다시 읽힘")
	# 다른 컴퓨터에서 클라우드로 온 계정 데이터: 기기 파일이 없으면 창 설정은 이 컴퓨터 기본값
	SaveManager.device = {}
	_ok(GameSettings.get_value("window_scale") == int(GameSettings.items()["window_scale"]["default"]), "기기 파일이 없으면 창 크기는 기본값 (클라우드로 덮이지 않음)")
	# 예전 저장: 계정 데이터에 있던 창 설정은 기기 파일로 옮김
	SaveManager.account["settings"]["window_mode"] = "borderless"
	GameSettings.move_device_settings()
	_ok(not SaveManager.account["settings"].has("window_mode") and SaveManager.device["settings"].get("window_mode") == "borderless",
			"예전 계정 데이터의 창 모드 → 기기 파일로 옮김")
	GameSettings.reset_all()
	_ok(not GameSettings.get_bool("reduce_flash") and GameSettings.key_of_map("jump") == GameSettings.default_key("jump"), "설정 전부 기본값")


func _make_stage(floor_num: int) -> FloorStage:
	GameState.profile = {}
	GameState.current_floor = floor_num
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = floor_num
	st.auto_waves = false
	add_child(st)
	return st


func _stage_checks() -> void:
	var st: FloorStage = _make_stage(2)
	var cfg: Dictionary = DataDB.get_tuning()["potion"]
	_ok(st.potions_left == int(cfg["per_floor"]), "층 시작 포션 %d개" % st.potions_left)
	var p: Player = st.leader
	_ok(not st.use_potion(p), "HP가 가득이면 쓰지 않음")
	p.hp = p.max_hp / 4
	var before: int = p.hp
	_ok(st.use_potion(p) and p.hp - before == roundi(p.max_hp * float(cfg["heal_ratio"])), "포션: HP %d → %d (최대 %d)" % [before, p.hp, p.max_hp])
	p.hp = 1
	_ok(not st.use_potion(p), "쿨타임 동안은 못 씀")
	var used: int = 1
	for i: int in 10:
		st._game_time += float(cfg["cooldown"]) + 0.1
		p.hp = 1
		if st.use_potion(p):
			used += 1
	_ok(used == int(cfg["per_floor"]) and st.potions_left == 0, "층마다 %d개까지만 (%d번 씀)" % [int(cfg["per_floor"]), used])
	# 피해 숫자
	var m: Monster = st._monster_pool.acquire(true) as Monster
	m.position = p.position + Vector2(40, 0)
	var n0: int = st._number_pool.active_count()
	GameSettings.set_value("damage_numbers", "off")
	st.show_number(m, 10, "crit")
	var n_off: int = st._number_pool.active_count() - n0
	GameSettings.set_value("damage_numbers", "reduced")
	st.show_number(m, 10, "normal")
	var n_red_normal: int = st._number_pool.active_count() - n0
	st.show_number(m, 10, "crit")
	st.show_number(p, 10, "normal")
	var n_red: int = st._number_pool.active_count() - n0
	GameSettings.set_value("damage_numbers", "on")
	_ok(n_off == 0 and n_red_normal == 0 and n_red == 2, "피해 숫자 끄기 0개 / 줄이기: 일반 0개, 치명·리더 피해 %d개" % n_red)
	# 화면 흔들림
	GameSettings.set_value("screen_shake", false)
	st.add_shake(8.0)
	st._update_camera(0.016)
	var off_ok: bool = st._camera.offset == Vector2(0.0, Hud.FIELD_SHIFT_Y)   # 아래 띠 몫만큼만 밀림
	GameSettings.set_value("screen_shake", true)
	_ok(off_ok, "화면 흔들림 끄기 → 카메라 그대로")
	# 일시정지
	st.phase = FloorStage.Phase.FIGHT
	st.open_pause()
	var menu: PauseMenu = st._pause_menu
	_ok(menu != null and get_tree().paused, "Esc → 일시정지 메뉴, 게임 멈춤")
	menu._open_settings()
	var sm: SettingsMenu = menu._settings
	var tabs_ok: bool = sm != null
	for t: Dictionary in GameSettings.tabs():
		sm._set_tab(String(t["id"]))
		tabs_ok = tabs_ok and sm._box.get_child_count() > 3
	sm._start_rebind("dodge")
	sm.close()
	_ok(tabs_ok and menu._settings == null, "일시정지 → 설정 화면 탭 5개 그림 → 닫기")
	menu._ask("lobby")
	_ok(menu._confirm == "lobby" and get_tree().paused, "로비로 돌아가기는 한 번 더 눌러야 나감")
	# 파티 정보 (2026-12-03 UI 2단계): 일시정지 메뉴 → 정보 창, 닫으면 메뉴로 (아직 멈춤)
	menu._confirm = ""
	menu._build()
	menu._open_info()
	var info: MemberInfo = menu._info
	var info_ok: bool = info != null and info.party.size() == st.party.size() and get_tree().paused
	info._step(1)
	info_ok = info_ok and info.index == 1 % st.party.size()
	info.close()
	_ok(info_ok and menu._info == null and get_tree().paused and menu._root.visible, "일시정지 → 파티 정보 창 (좌우로 동료 바꿈) → 닫으면 메뉴, 계속 멈춤")
	menu.resume()
	_ok(not get_tree().paused and st._pause_menu == null, "계속하기 → 게임 다시 움직임")
	# 아래 띠 동료 칸을 누르면 그 동료 정보 창, 닫으면 게임 다시 움직임
	st._hud.member_clicked.emit(st.party.size() - 1)
	var info2: MemberInfo = st._member_info
	_ok(info2 != null and info2.index == st.party.size() - 1 and get_tree().paused, "아래 띠 동료 칸 → 그 동료 정보 창, 게임 멈춤")
	info2.close()
	_ok(not get_tree().paused and st._member_info == null, "정보 창 닫기 → 게임 다시 움직임")
	st.phase = FloorStage.Phase.CLEAR
	st.open_pause()
	_ok(st._pause_menu == null, "클리어 화면에서는 일시정지 메뉴를 열지 않음")
	st.free()
	SaveManager.account = {}
	SaveManager.device = {}
	GameSettings.apply_all()
	print("[SettingsCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
