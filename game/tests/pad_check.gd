extends Node
## 컨트롤러·스팀 덱 점검 (기획서 9-5): 기기별 버튼 이름, 기기 감지, LB 조합 스킬, 컨트롤러 버튼 바꾸기,
## 스팀 덱 기본값, 실제 층에서 LB+약공격 = 스킬 1.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/pad_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0
var _device_signal: String = ""


func _ok(cond: bool, text: String) -> void:
	print("[PadCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	SaveManager.device = {}
	GameSettings.apply_all()
	GameState.input_device_changed.connect(func(d: String) -> void: _device_signal = d)
	_labels()
	_rebind()
	_deck()
	_run.call_deferred()


func _labels() -> void:
	_ok(GameInput.prompt("attack_light", "keyboard") == GameSettings.key_label(GameSettings.key_of("attack_light")), "키보드: 약공격 '%s'" % GameInput.prompt("attack_light", "keyboard"))
	var x: Array = [GameInput.prompt("attack_light", "xbox"), GameInput.prompt("skill_1", "xbox"), GameInput.prompt("ultimate", "xbox"),
			GameInput.prompt("guard", "xbox"), GameInput.prompt("swap_prev", "xbox"), GameInput.prompt("pause", "xbox")]
	_ok(x == ["X", "LB+X", "LB+RB", "RT", "LT", "Menu"], "엑스박스: %s" % str(x))
	var ps: Array = [GameInput.prompt("attack_light", "playstation"), GameInput.prompt("jump", "playstation"), GameInput.prompt("skill_4", "playstation")]
	_ok(ps == ["□", "✕", "L1+○"], "플레이스테이션: %s" % str(ps))
	var dk: Array = [GameInput.prompt("skill_2", "deck"), GameInput.prompt("guard", "deck")]
	_ok(dk == ["L1+Y", "R2"], "스팀 덱: %s" % str(dk))
	_ok(GameInput.pad_kind("PS5 Controller") == "playstation" and GameInput.pad_kind("DualSense Wireless Controller") == "playstation"
			and GameInput.pad_kind("Xbox Series X Controller") == "xbox" and GameInput.pad_kind("Steam Deck") == "deck",
			"컨트롤러 이름으로 기기 구분")
	# 기기 감지
	var b: InputEventJoypadButton = InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_A
	b.pressed = true
	GameState._input(b)
	var after_pad: String = GameInput.device
	var k: InputEventKey = InputEventKey.new()
	k.physical_keycode = KEY_A
	k.pressed = true
	GameState._input(k)
	_ok(after_pad != "keyboard" and GameInput.device == "keyboard" and _device_signal == "keyboard",
			"컨트롤러 버튼 → '%s', 키보드 → 'keyboard' (신호도 옴)" % after_pad)


func _rebind() -> void:
	var heavy: Dictionary = GameSettings.pad_of("attack_heavy")
	var potion: Dictionary = GameSettings.pad_of("potion")
	var sw: String = GameSettings.bind_pad("potion", heavy)
	_ok(sw == "attack_heavy" and GameInput.pad_binding("potion") == heavy and GameInput.pad_binding("attack_heavy") == potion,
			"포션에 강공격 버튼을 주면 서로 바뀜 (%s ↔ %s)" % [GameInput.pad_label(heavy, "xbox"), GameInput.pad_label(potion, "xbox")])
	var keys_ok: bool = GameSettings.key_of_map("potion") == GameSettings.default_key("potion")
	_ok(keys_ok, "컨트롤러 버튼을 바꿔도 키보드 키는 그대로")
	var m: InputEventJoypadMotion = InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_TRIGGER_LEFT
	m.axis_value = 0.9
	var trig: Dictionary = GameSettings.pad_from_event(m)
	var stick: InputEventJoypadMotion = InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 1.0
	_ok(trig == {"type": "axis", "axis": 4, "sign": 1} and GameSettings.pad_from_event(stick).is_empty(), "트리거는 받고 스틱은 안 받음")
	GameSettings.bind_pad("dodge", trig)
	_ok(GameInput.prompt("dodge", "xbox") == "LT" and GameInput.prompt("swap_prev", "xbox") == "B", "회피에 LT → 리더 교체(이전)는 B로")
	SaveManager.save_account()
	SaveManager.account = {}
	SaveManager.device = {}
	SaveManager.use_dir("user://test_saves/")
	GameSettings.apply_all()
	_ok(GameInput.prompt("dodge", "xbox") == "LT", "컨트롤러 버튼 바꾼 것도 저장됨")
	GameSettings.reset_keys()
	_ok(GameInput.prompt("dodge", "xbox") == "B" and GameInput.prompt("potion", "xbox") == "RS", "버튼 기본값으로 되돌리기")
	_ok(GameSettings.get_bool("vibration"), "진동 기본 켜짐")


func _deck() -> void:
	OS.set_environment("SteamDeck", "1")
	var mode: Variant = GameSettings.get_value("window_mode")
	var kind: String = GameInput.pad_kind("Generic X-Box pad")
	OS.unset_environment("SteamDeck")
	_ok(mode == "fullscreen" and kind == "deck" and GameSettings.get_value("window_mode") == "windowed",
			"스팀 덱이면 기본 전체 화면, 내장 컨트롤러는 덱 버튼 이름")


func _pad(button: JoyButton, down: bool) -> void:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


## 버튼을 누른 뒤 몇 프레임 동안 just()가 true였던 동작들
func _press_and_watch(button: JoyButton, actions: Array) -> Dictionary:
	_pad(button, true)
	var seen: Dictionary = {}
	for i: int in 4:
		await get_tree().process_frame
		for a: String in actions:
			if GameInput.just(a):
				seen[a] = true
	_pad(button, false)
	await _frames(2)
	return seen


## 실제 입력으로 LB 조합 확인
func _run() -> void:
	_pad(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	var w1: Dictionary = await _press_and_watch(JOY_BUTTON_X, ["skill_1", "attack_light"])
	var w2: Dictionary = await _press_and_watch(JOY_BUTTON_RIGHT_SHOULDER, ["ultimate", "swap_next"])
	_pad(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(2)
	var w3: Dictionary = await _press_and_watch(JOY_BUTTON_X, ["skill_1", "attack_light"])
	var s1: bool = w1.has("skill_1")
	var lt: bool = w1.has("attack_light")
	var ult: bool = w2.has("ultimate")
	var swap: bool = w2.has("swap_next")
	var lt2: bool = w3.has("attack_light")
	var s2: bool = w3.has("skill_1")
	print("[PadCheck] 본 동작: LB+X %s / LB+RB %s / X %s" % [w1.keys(), w2.keys(), w3.keys()])
	_ok(s1 and not lt, "LB 누른 채 X → 스킬 1 (약공격은 안 나감)")
	_ok(ult and not swap, "LB 누른 채 RB → 필살기 (리더 교체는 안 됨)")
	_ok(lt2 and not s2, "LB 없이 X → 약공격")
	# 실제 층: 리더가 LB+X로 스킬 1을 씀
	GameState.profile = {}
	GameState.current_floor = 2
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = 2
	st.auto_waves = false
	add_child(st)
	await _frames(30)
	var leader: Player = st.leader
	var before: int = leader.skills_cast
	_pad(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_pad(JOY_BUTTON_X, true)
	await _frames(3)
	_pad(JOY_BUTTON_X, false)
	_pad(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(30)
	_ok(leader.skills_cast > before, "층에서 LB+X → 리더(%s) 스킬 사용 %d번" % [leader.class_id, leader.skills_cast - before])
	st.queue_free()
	SaveManager.account = {}
	SaveManager.device = {}
	GameSettings.apply_all()
	print("[PadCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
