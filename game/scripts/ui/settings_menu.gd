class_name SettingsMenu
extends CanvasLayer
## 설정 화면 (기획서 9-5). 타이틀·로비·일시정지 어디서나 띄움. 닫으면 계정 데이터에 저장.
## 항목을 누르거나 ←/→로 값을 바꿈. 조작 탭: 동작을 누른 뒤 새 키를 누르면 바뀜(Esc는 취소, 겹치면 서로 바꿈).
## 조작 탭 위쪽 '바꿀 기기'로 키보드 / 컨트롤러를 고름 (처음 값은 마지막으로 쓴 기기).
## 일시정지 중에도 움직이도록 process_mode = ALWAYS.

signal closed

const W: float = 480.0

var _root: Control
var _panel: PanelContainer
var _box: VBoxContainer
var _tab: String = "game"
var _waiting_action: String = ""
var _msg: Label
var _focus_id: String = ""
var _pad_mode: bool = GameInput.using_pad()


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.01, 0.016, 0.06, 0.76)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.panel_box(12.0, true))
	_panel.position = Vector2((640.0 - W) / 2.0, 14)
	_panel.custom_minimum_size = Vector2(W, 332)
	_root.add_child(_panel)
	_box = UiKit.vbox(3)
	_panel.add_child(_box)
	_build()


func _build() -> void:
	UiKit.clear(_box)
	_box.add_child(UiKit.label(tr("SET_TITLE"), 16, UiKit.FOCUS))
	var tabs: HBoxContainer = UiKit.hbox(3)
	_box.add_child(tabs)
	var tab_btn: Button = null
	for t: Dictionary in GameSettings.tabs():
		var id: String = String(t["id"])
		var b: Button = UiKit.button(tr("SET_TAB_" + id.to_upper()), _set_tab.bind(id), Vector2((W - 36.0) / 5.0, 20))
		UiKit.mark_selected(b, id == _tab)
		tabs.add_child(b)
		if id == _tab:
			tab_btn = b
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(W - 24, 206))
	sc.add_child(list)
	_box.add_child(sc)
	var first: Button = null
	var focus_btn: Button = null
	for t: Dictionary in GameSettings.tabs():
		if String(t["id"]) != _tab:
			continue
		for id: String in t["items"]:
			var b: Button = _option_button(id)
			list.add_child(b)
			if first == null:
				first = b
			if id == _focus_id:
				focus_btn = b
	if _tab == "controls":
		var dev: Button = UiKit.button("%s    %s" % [tr("SET_REBIND_DEVICE"), tr("SET_DEVICE_PAD" if _pad_mode else "SET_DEVICE_KEYBOARD")],
				func() -> void:
					_pad_mode = not _pad_mode
					_waiting_action = ""
					_focus_id = "device"
					_build(), Vector2(W - 34, 19))
		dev.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiKit.row_style(dev)
		list.add_child(dev)
		if _focus_id == "device":
			focus_btn = dev
		var pad_dev: String = GameInput.device if GameInput.using_pad() else "xbox"
		if _pad_mode:
			list.add_child(UiKit.label(tr("SET_PAD_COMBO_HELP") % [GameInput.pad_name("skill_modifier", pad_dev),
					GameInput.prompt("skill_1", pad_dev), GameInput.prompt("ultimate", pad_dev)], 7, UiKit.DIM))
		for a: String in (GameSettings.PAD_REBINDABLE if _pad_mode else GameSettings.REBINDABLE):
			var current: String = GameInput.pad_label(GameSettings.pad_of(a), pad_dev) if _pad_mode else GameSettings.key_label(GameSettings.key_of(a))
			var text: String = "%s    %s" % [tr("ACTION_" + a.to_upper()), tr("SET_PRESS_KEY") if a == _waiting_action else current]
			var b: Button = UiKit.button(text, _start_rebind.bind(a), Vector2(W - 34, 18))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			UiKit.row_style(b, a == _waiting_action)
			list.add_child(b)
			if "key_" + a == _focus_id:
				focus_btn = b
		var reset: Button = UiKit.button(tr("SET_RESET_KEYS"), func() -> void:
			GameSettings.reset_keys()
			_msg_text(tr("SET_KEYS_RESET"))
			_build(), Vector2(W - 34, 19))
		list.add_child(reset)
	_msg = UiKit.label("", 7, Color(0.6, 1, 0.7))
	_box.add_child(_msg)
	var back: Button = UiKit.button(tr("SET_BACK"), close, Vector2(130, 21))
	UiKit.make_primary(back, 10)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(back)
	_box.add_child(UiKit.label(tr("SET_HELP"), 7, UiKit.DIM))
	var f: Button = focus_btn if focus_btn != null else (first if first != null else tab_btn)
	if f != null:
		_focus.call_deferred(f)


func _option_button(id: String) -> Button:
	var b: Button = UiKit.button("%s    %s" % [tr("SET_" + id.to_upper()), GameSettings.value_label(id)],
			_change.bind(id, 1), Vector2(W - 34, 19))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiKit.row_style(b)
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev.is_action_pressed("ui_left"):
			_change(id, -1)
			b.accept_event()
		elif ev.is_action_pressed("ui_right"):
			_change(id, 1)
			b.accept_event())
	return b


func _change(id: String, step: int) -> void:
	GameSettings.cycle(id, step)
	_focus_id = id
	_build()


func _set_tab(t: String) -> void:
	_tab = t
	_focus_id = ""
	_waiting_action = ""
	_build()


func _start_rebind(action: String) -> void:
	_waiting_action = action
	_focus_id = "key_" + action
	_build()


func _msg_text(t: String) -> void:
	if _msg != null:
		_msg.text = t


func close() -> void:
	AudioBus.sfx("ui_back")
	SaveManager.save_account()
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	# 키 바꾸기 대기 중: 다음 키(또는 컨트롤러 버튼)를 그 동작에 줌 (키보드 Esc = 취소)
	if _waiting_action == "":
		return
	var is_esc: bool = event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE
	var pad: Dictionary = GameSettings.pad_from_event(event) if _pad_mode else {}
	var key_ok: bool = not _pad_mode and event is InputEventKey and event.pressed and not event.is_echo()
	if not is_esc and pad.is_empty() and not key_ok:
		return
	get_viewport().set_input_as_handled()
	var action: String = _waiting_action
	_waiting_action = ""
	if is_esc:
		_build()
		return
	var swapped: String = GameSettings.bind_pad(action, pad) if _pad_mode \
			else GameSettings.bind_key(action, int((event as InputEventKey).physical_keycode))
	_build()
	if swapped != "":
		_msg_text(tr("SET_KEY_SWAPPED") % tr("ACTION_" + swapped.to_upper()))


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


## 화면을 다시 그리는 사이에 지워진 버튼이면 건너뜀
func _focus(b: Control) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()
