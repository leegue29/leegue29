class_name GameInput
extends RefCounted
## 컨트롤러 입력 (기획서 9-5). 키보드와 컨트롤러를 같은 Input Map 동작으로 쓰고, 여기서 세 가지를 더함:
##  1) LB 조합: LB(skill_modifier)를 누른 채 약공격·강공격·점프·회피 버튼 = 스킬 1~4, LB + RB(리더 교체) = 필살기.
##     LB를 누르고 있는 동안에는 원래 동작(약공격 등)은 나가지 않음. 키보드는 스킬 키가 따로 있어서 상관없음.
##  2) 마지막으로 쓴 기기(keyboard / xbox / playstation / deck)에 맞춘 버튼 이름 (화면 글자는 tuning input.pad_labels)
##  3) 진동 (설정 'vibration')
## 마지막 기기는 GameState._input()이 note_event()로 알려 줌.

## 기본 동작 → LB 조합으로 나가는 동작
const COMBO: Dictionary = {"attack_light": "skill_1", "attack_heavy": "skill_2", "jump": "skill_3", "dodge": "skill_4",
		"swap_next": "ultimate"}
const PS_WORDS: Array[String] = ["playstation", "ps4", "ps5", "dualshock", "dualsense", "sony", "ps3"]

static var device: String = "deck" if OS.get_environment("SteamDeck") == "1" else "keyboard"
static var pad_id: int = 0


static func cfg() -> Dictionary:
	return DataDB.get_tuning()["input"]


static func modifier_held() -> bool:
	return InputMap.has_action("skill_modifier") and Input.is_action_pressed("skill_modifier")


## 이번 프레임에 눌렸는지 (LB 조합 반영)
static func just(action: String) -> bool:
	if COMBO.has(action):
		return Input.is_action_just_pressed(action) and not modifier_held()
	for base: String in COMBO:
		if COMBO[base] == action and modifier_held() and Input.is_action_just_pressed(base):
			return true
	return Input.is_action_just_pressed(action)


## 입력 이벤트 하나가 이 동작인지 (메뉴·일시정지용, 컨트롤러 버튼 포함)
static func event_is(event: InputEvent, action: String) -> bool:
	return InputMap.has_action(action) and event.is_action_pressed(action) and not event.is_echo()


# ---------------------------------------------------------------- 기기 감지

## 마지막 입력 기기 기록. 바뀌었으면 true
static func note_event(event: InputEvent) -> bool:
	var d: String = device
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		pad_id = event.device
		d = pad_kind(Input.get_joy_name(event.device))
	elif event is InputEventKey or event is InputEventMouseButton:
		d = "keyboard"
	if d == device:
		return false
	device = d
	print("[GameInput] 입력 기기: %s" % device)
	return true


## 컨트롤러 이름 → xbox / playstation / deck (스팀 덱은 SteamDeck 환경 변수도 봄)
static func pad_kind(joy_name: String) -> String:
	var n: String = joy_name.to_lower()
	if n.contains("steam deck") or OS.get_environment("SteamDeck") == "1":
		return "deck"
	for w: String in PS_WORDS:
		if n.contains(w):
			return "playstation"
	return "xbox"


static func is_steam_deck() -> bool:
	return OS.get_environment("SteamDeck") == "1"


static func using_pad() -> bool:
	return device != "keyboard"


# ---------------------------------------------------------------- 화면에 보일 버튼 이름

## 지금 기기에 맞는 이 동작의 이름 (예: 키보드 "A", 엑스박스 "X", 스킬 1 "LB+X", PS "L1+□")
static func prompt(action: String, for_device: String = "") -> String:
	var d: String = for_device if for_device != "" else device
	if d == "keyboard":
		return key_name(action)
	for base: String in COMBO:
		if COMBO[base] == action:
			return "%s+%s" % [pad_name("skill_modifier", d), pad_name(base, d)]
	return pad_name(action, d)


static func key_name(action: String) -> String:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var code: Key = (ev as InputEventKey).physical_keycode
			return "`" if code == KEY_QUOTELEFT else OS.get_keycode_string(code)
	return "?"


## Input Map에 있는 첫 컨트롤러 입력의 이름
static func pad_name(action: String, d: String = "") -> String:
	var b: Dictionary = pad_binding(action)
	return pad_label(b, d if d != "" else (device if device != "keyboard" else "xbox"))


## {type: button, index} / {type: axis, axis, sign} / {} (없음)
static func pad_binding(action: String) -> Dictionary:
	if not InputMap.has_action(action):
		return {}
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			return {"type": "button", "index": int((ev as InputEventJoypadButton).button_index)}
		if ev is InputEventJoypadMotion:
			var m: InputEventJoypadMotion = ev
			return {"type": "axis", "axis": int(m.axis), "sign": 1 if m.axis_value >= 0.0 else -1}
	return {}


static func pad_label(b: Dictionary, d: String) -> String:
	if b.is_empty():
		return "-"
	var table: Dictionary = cfg()["pad_labels"].get(d, cfg()["pad_labels"]["xbox"])
	var key: String = ("b%d" % int(b["index"])) if b["type"] == "button" else ("a%d%s" % [int(b["axis"]), "+" if int(b["sign"]) > 0 else "-"])
	return String(table.get(key, key))


# ---------------------------------------------------------------- 진동

## kind = tuning input.rumble의 이름 (hurt / heavy ...)
static func rumble(kind: String) -> void:
	if not using_pad() or not GameSettings.get_bool("vibration"):
		return
	var r: Array = cfg()["rumble"].get(kind, [])
	if r.size() >= 3:
		Input.start_joy_vibration(pad_id, float(r[0]), float(r[1]), float(r[2]))
