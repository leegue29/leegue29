class_name PauseMenu
extends CanvasLayer
## 일시정지 메뉴 (기획서 9-5 Esc). 여는 동안 게임 트리를 멈춤.
## 계속하기 / 파티 정보 / 설정 / 로비로 돌아가기 / 타이틀로 — 돌아가기는 한 번 더 눌러 확인 (이 층 진행은 사라짐, 9-6 전투 중 저장 안 함).

signal closed
signal retreat(to_title: bool)

var _root: Control
var _box: VBoxContainer
var _confirm: String = ""
var _settings: SettingsMenu
var _info: MemberInfo
var party: Array[Player] = []   # 파티 정보 창에 보여 줄 출전 파티 (FloorStage가 넣음, 비면 버튼 없음)
var _was_paused: bool = false


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	get_tree().paused = true
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_box = UiKit.vbox(5)
	_box.position = Vector2(220, 150)   # 층 배너(112~140) 아래
	_box.custom_minimum_size = Vector2(200, 0)
	_root.add_child(_box)
	_build()
	print("[PauseMenu] 일시정지")


func _build(focus: int = 0) -> void:
	UiKit.clear(_box)
	var title: Label = UiKit.label(tr("PAUSE_TITLE"), 14, UiKit.FOCUS)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(title)
	var buttons: Array[Button] = []
	buttons.append(UiKit.button(tr("PAUSE_RESUME"), resume, Vector2(200, 20)))
	if not party.is_empty():
		buttons.append(UiKit.button(tr("PAUSE_PARTY"), _open_info, Vector2(200, 20)))
	buttons.append(UiKit.button(tr("PAUSE_SETTINGS"), _open_settings, Vector2(200, 20)))
	buttons.append(UiKit.button(tr("PAUSE_CONFIRM") if _confirm == "lobby" else tr("PAUSE_LOBBY"), _ask.bind("lobby"), Vector2(200, 20)))
	buttons.append(UiKit.button(tr("PAUSE_CONFIRM") if _confirm == "title" else tr("PAUSE_TITLE_SCREEN"), _ask.bind("title"), Vector2(200, 20)))
	for b: Button in buttons:
		_box.add_child(b)
	var note: Label = UiKit.label(tr("PAUSE_LOSE_NOTE") if _confirm != "" else "", 7, Color(1, 0.6, 0.5))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(note)
	_focus.call_deferred(buttons[focus])


func resume() -> void:
	AudioBus.sfx("ui_back")
	get_tree().paused = _was_paused
	closed.emit()
	queue_free()


func _open_settings() -> void:
	_settings = SettingsMenu.new()
	add_child(_settings)
	_root.visible = false
	_settings.closed.connect(func() -> void:
		_settings = null
		_root.visible = true
		_build(_index_of("settings")))


## 파티 정보 창 (직업 정보·장비). 닫으면 메뉴로 돌아옴
func _open_info() -> void:
	_info = MemberInfo.new()
	_info.setup(party, 0)
	add_child(_info)
	_root.visible = false
	_info.closed.connect(func() -> void:
		_info = null
		_root.visible = true
		_build(_index_of("party")))


## 버튼 순서 (파티 정보 버튼은 파티가 있을 때만)
func _index_of(what: String) -> int:
	var order: Array[String] = ["resume"]
	if not party.is_empty():
		order.append("party")
	order.append_array(["settings", "lobby", "title"])
	return order.find(what)


## 돌아가기: 처음 누르면 확인 문구, 한 번 더 누르면 나감
func _ask(where: String) -> void:
	if _confirm == where:
		get_tree().paused = false
		retreat.emit(where == "title")
		queue_free()
		return
	_confirm = where
	_build(_index_of(where))


func _unhandled_input(event: InputEvent) -> void:
	if _settings != null or _info != null:
		return
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		resume()


## 화면을 다시 그리는 사이에 지워진 버튼이면 건너뜀
func _focus(b: Control) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()
