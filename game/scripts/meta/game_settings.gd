class_name GameSettings
extends RefCounted
## 설정 (기획서 9-5). 계정 데이터(SaveManager.account.settings)에 저장해서 난이도 슬롯과 상관없이 같이 씀(9-6).
## 항목·기본값·고를 수 있는 값은 tuning settings.items. 이 파일은 읽기·바꾸기·적용만.
##
## 지금 들어간 탭: 게임(언어·피해 숫자·반복 중 결과 생략), 그래픽(창 모드·창 크기·수직 동기화·프레임 제한),
## 사운드(전체·음악·효과음·음성 볼륨, 창을 내리면 소리 끄기), 조작(키보드 키 바꾸기·가드 토글·기본값),
## 접근성(화면 흔들림 끄기·번쩍임 줄이기·보스 공격 예고 강조).
## 조작 탭은 컨트롤러 버튼 바꾸기(pad_keys)와 진동도 있음. 접근성 탭에 등급 효과 밝기(grade_fx, 0~10)도 있음. 아직 없음: 이펙트 품질, UI 글자 크기.

const AUDIO_BUSES: Array[String] = ["Music", "SFX", "Voice"]

## 키보드로 바꿀 수 있는 동작 (화면 순서). 이동은 방향 4개
const REBINDABLE: Array[String] = ["move_left", "move_right", "move_up", "move_down", "attack_light", "attack_heavy",
		"jump", "dodge", "guard", "skill_1", "skill_2", "skill_3", "skill_4", "ultimate", "swap_next", "swap_prev",
		"potion", "auto_toggle", "speed_toggle", "pause"]

## 컨트롤러로 바꿀 수 있는 동작 (이동은 스틱·방향 패드 고정, 스킬 1~4·필살기는 LB 조합이라 따로 없음)
const PAD_REBINDABLE: Array[String] = ["attack_light", "attack_heavy", "jump", "dodge", "guard", "skill_modifier",
		"swap_next", "swap_prev", "potion", "auto_toggle", "speed_toggle", "pause"]

static var _defaults_saved: bool = false
static var _default_keys: Dictionary = {}   # 동작 -> 처음 Input Map의 키보드 physical_keycode
static var _default_pads: Dictionary = {}   # 동작 -> 처음 Input Map의 컨트롤러 입력 (GameInput.pad_binding 형식)


static func items() -> Dictionary:
	return DataDB.get_tuning()["settings"]["items"]


static func tabs() -> Array:
	return DataDB.get_tuning()["settings"]["tabs"]


static func _store() -> Dictionary:
	if not SaveManager.account.has("settings") or not SaveManager.account["settings"] is Dictionary:
		SaveManager.account["settings"] = {}
	return SaveManager.account["settings"]


## 이 컴퓨터에만 맞는 설정인지 (창 모드·창 크기·수직 동기화·프레임 제한 — tuning settings.device_local).
## 이런 값은 클라우드로 옮겨 다니지 않게 SaveManager.device에 둠
static func is_device_local(id: String) -> bool:
	return Array(DataDB.get_tuning()["settings"].get("device_local", [])).has(id)


## 예전 저장: 계정 데이터에 들어 있던 기기 설정을 기기 파일로 옮김 (기기 파일에 아직 없을 때만). 옮겼으면 true
static func move_device_settings() -> bool:
	var acc: Dictionary = _store()
	var moved: bool = false
	for id: String in DataDB.get_tuning()["settings"].get("device_local", []):
		if acc.has(id):
			var dev: Dictionary = _store_for(id)
			if not dev.has(id):
				dev[id] = acc[id]
			acc.erase(id)
			moved = true
	return moved


static func _store_for(id: String) -> Dictionary:
	if not is_device_local(id):
		return _store()
	if not SaveManager.device.has("settings") or not SaveManager.device["settings"] is Dictionary:
		SaveManager.device["settings"] = {}
	return SaveManager.device["settings"]


## JSON에서 읽은 숫자는 실수(2.0)라서 정수면 정수로 맞춤
static func _norm(v: Variant) -> Variant:
	if v is float and is_equal_approx(v, roundf(v)):
		return int(v)
	return v


static func get_value(id: String) -> Variant:
	var s: Dictionary = _store_for(id)
	if s.has(id):
		return _norm(s[id])
	# 언어를 고른 적이 없으면 Steam 클라이언트 언어 (Steam이 없으면 "" → 기본값)
	if id == "language" and SteamService.steam_language() != "":
		return SteamService.steam_language()
	# 스팀 덱은 기본값이 다름 (전체 화면 등, tuning settings.deck_defaults)
	var deck: Dictionary = DataDB.get_tuning()["settings"].get("deck_defaults", {})
	if GameInput.is_steam_deck() and deck.has(id):
		return _norm(deck[id])
	return _norm(items().get(id, {}).get("default", null))


static func get_bool(id: String) -> bool:
	return bool(get_value(id))


## 값 바꾸고 바로 적용 (저장은 부른 쪽에서 SaveManager.save_account())
static func set_value(id: String, value: Variant) -> void:
	_store_for(id)[id] = value
	apply(id)


## 고를 수 있는 값 목록에서 step만큼 옮김 (끝에서 처음으로 돌아감). bool은 뒤집기
static func cycle(id: String, step: int) -> void:
	var it: Dictionary = items()[id]
	var cur: Variant = get_value(id)
	if it.get("type", "") == "bool":
		set_value(id, not bool(cur))
		return
	var opts: Array = it["options"]
	var i: int = 0
	for k: int in opts.size():
		if str(_norm(opts[k])) == str(cur):
			i = k
	var n: int = i + step
	if it.get("type", "") == "range":
		n = clampi(n, 0, opts.size() - 1)   # 볼륨은 끝에서 멈춤
	else:
		n = posmod(n, opts.size())
	set_value(id, _norm(opts[n]))


## 화면에 보일 값 글자
static func value_label(id: String) -> String:
	var it: Dictionary = items()[id]
	var v: Variant = get_value(id)
	match String(it.get("type", "")):
		"bool":
			return TranslationServer.translate("UI_ON" if bool(v) else "UI_OFF")
		"range":
			return "%d" % int(v)
		_:
			var key: String = "SET_%s_%s" % [id.to_upper(), str(v).to_upper()]
			var t: String = TranslationServer.translate(key)
			return t if t != key else str(v)


static func reset_all() -> void:
	SaveManager.account["settings"] = {}
	SaveManager.device["settings"] = {}
	apply_all()


# ---------------------------------------------------------------- 적용

static func apply_all() -> void:
	if move_device_settings():
		SaveManager.save_account()
	_save_default_keys()
	for id: String in items():
		if not id.begins_with("_"):
			apply(id)
	apply_keys()


static func apply(id: String) -> void:
	var v: Variant = get_value(id)
	match id:
		"language":
			TranslationServer.set_locale(String(v))
			GameFonts.use_locale(String(v))   # 한자 모양이 언어에 맞는 글꼴로
		"window_mode":
			if DisplayServer.get_name() == "headless":
				return
			match String(v):
				"fullscreen":
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
				"borderless":
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
				_:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
					apply("window_scale")
		"window_scale":
			if DisplayServer.get_name() == "headless" or String(get_value("window_mode")) != "windowed":
				return
			var base: Vector2i = Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width")),
					int(ProjectSettings.get_setting("display/window/size/viewport_height")))
			DisplayServer.window_set_size(base * int(v))
			var screen: Rect2i = DisplayServer.screen_get_usable_rect()
			DisplayServer.window_set_position(screen.position + (screen.size - base * int(v)) / 2)
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(v) else DisplayServer.VSYNC_DISABLED)
		"fps_limit":
			Engine.max_fps = int(v)
		"vol_master":
			_set_bus_volume("Master", int(v))
		"vol_music":
			_set_bus_volume("Music", int(v))
		"vol_sfx":
			_set_bus_volume("SFX", int(v))
		"vol_voice":
			_set_bus_volume("Voice", int(v))


## 볼륨 0~10 → dB (0이면 끔)
static func _set_bus_volume(bus: String, level: int) -> void:
	ensure_buses()
	var i: int = AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(i, level <= 0)
	AudioServer.set_bus_volume_db(i, linear_to_db(clampf(float(level) / 10.0, 0.0001, 1.0)))


## 음악·효과음·음성 버스가 없으면 만듦 (모두 Master로 감)
static func ensure_buses() -> void:
	for b: String in AUDIO_BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")


## 창을 내리면(포커스를 잃으면) 소리 끄기
static func on_focus(focused: bool) -> void:
	if get_bool("mute_unfocused"):
		AudioServer.set_bus_mute(0, not focused or int(get_value("vol_master")) <= 0)


# ---------------------------------------------------------------- 키 바꾸기 (키보드)

static func _save_default_keys() -> void:
	if _defaults_saved:
		return
	_defaults_saved = true
	for a: String in REBINDABLE:
		_default_keys[a] = key_of_map(a)
	for a: String in PAD_REBINDABLE:
		_default_pads[a] = GameInput.pad_binding(a)


## Input Map에서 이 동작의 첫 키보드 키 (없으면 0)
static func key_of_map(action: String) -> int:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return int((ev as InputEventKey).physical_keycode)
	return 0


static func default_key(action: String) -> int:
	_save_default_keys()
	return int(_default_keys.get(action, 0))


## 저장된 키 (바꾸지 않았으면 기본 키)
static func key_of(action: String) -> int:
	var keys: Dictionary = get_value("keys") if get_value("keys") is Dictionary else {}
	return int(keys.get(action, default_key(action)))


## 키 하나를 동작에 줌. 이미 그 키를 쓰는 동작이 있으면 서로 바꿈. 돌려줌: 맞바꾼 동작 ("" = 없음)
static func bind_key(action: String, keycode: int) -> String:
	var keys: Dictionary = (get_value("keys") as Dictionary).duplicate() if get_value("keys") is Dictionary else {}
	var old: int = key_of(action)
	var swapped: String = ""
	for a: String in REBINDABLE:
		if a != action and key_of(a) == keycode:
			keys[a] = old
			swapped = a
	keys[action] = keycode
	_store()["keys"] = keys
	apply_keys()
	return swapped


static func reset_keys() -> void:
	_store().erase("keys")
	_store().erase("pad_keys")
	apply_keys()


## 저장된 키보드 키·컨트롤러 버튼으로 Input Map을 다시 씀
static func apply_keys() -> void:
	_save_default_keys()
	for a: String in PAD_REBINDABLE:
		if not InputMap.has_action(a):
			continue
		for ev: InputEvent in InputMap.action_get_events(a):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				InputMap.action_erase_event(a, ev)
		var b: Dictionary = pad_of(a)
		if b.get("type", "") == "button":
			var e: InputEventJoypadButton = InputEventJoypadButton.new()
			e.button_index = int(b["index"]) as JoyButton
			InputMap.action_add_event(a, e)
		elif b.get("type", "") == "axis":
			var m: InputEventJoypadMotion = InputEventJoypadMotion.new()
			m.axis = int(b["axis"]) as JoyAxis
			m.axis_value = 1.0 if int(b["sign"]) > 0 else -1.0
			InputMap.action_add_event(a, m)
	for a: String in REBINDABLE:
		if not InputMap.has_action(a):
			continue
		for ev: InputEvent in InputMap.action_get_events(a):
			if ev is InputEventKey:
				InputMap.action_erase_event(a, ev)
		var code: int = key_of(a)
		if code != 0:
			var k: InputEventKey = InputEventKey.new()
			k.physical_keycode = code as Key
			InputMap.action_add_event(a, k)


# ---------------------------------------------------------------- 버튼 바꾸기 (컨트롤러)

static func default_pad(action: String) -> Dictionary:
	_save_default_keys()
	return _default_pads.get(action, {})


## 저장된 컨트롤러 입력 (바꾸지 않았으면 기본). JSON에서 읽은 숫자는 정수로
static func pad_of(action: String) -> Dictionary:
	var pads: Dictionary = get_value("pad_keys") if get_value("pad_keys") is Dictionary else {}
	var b: Dictionary = pads.get(action, default_pad(action))
	var out: Dictionary = {}
	for k: String in b:
		out[k] = _norm(b[k])
	return out


static func _same_pad(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a.get("type") != b.get("type"):
		return false
	if a["type"] == "button":
		return int(a["index"]) == int(b["index"])
	return int(a["axis"]) == int(b["axis"]) and int(a["sign"]) == int(b["sign"])


## 컨트롤러 입력 하나를 동작에 줌. 겹치면 서로 바꿈. 돌려줌: 맞바꾼 동작
static func bind_pad(action: String, binding: Dictionary) -> String:
	var pads: Dictionary = (get_value("pad_keys") as Dictionary).duplicate() if get_value("pad_keys") is Dictionary else {}
	var old: Dictionary = pad_of(action)
	var swapped: String = ""
	for a: String in PAD_REBINDABLE:
		if a != action and _same_pad(pad_of(a), binding):
			pads[a] = old
			swapped = a
	pads[action] = binding
	_store()["pad_keys"] = pads
	apply_keys()
	return swapped


## 입력 이벤트 → 컨트롤러 입력 ({} = 컨트롤러 입력 아님). 스틱 축은 이동용이라 받지 않고 트리거(4·5)만
static func pad_from_event(event: InputEvent) -> Dictionary:
	if event is InputEventJoypadButton and event.pressed:
		return {"type": "button", "index": int((event as InputEventJoypadButton).button_index)}
	if event is InputEventJoypadMotion:
		var m: InputEventJoypadMotion = event
		if int(m.axis) in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and m.axis_value > 0.6:
			return {"type": "axis", "axis": int(m.axis), "sign": 1}
	return {}


static func key_label(code: int) -> String:
	if code == 0:
		return "-"
	return "`" if code == KEY_QUOTELEFT else OS.get_keycode_string(code as Key)
