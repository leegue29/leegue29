extends Control
## 타이틀: 저장 슬롯 3개(난이도별, 기획서 9-6·8-1) 고르기 → 이어하기 / 새로 시작(직업 고르기, 2-5) → 로비.
## 어려움은 보통 120층(앞서 해보기는 마지막 층)을 한 번 깨야 열림 (기획서 8-1, DifficultyRules.hard_unlock_floor).

var _box: VBoxContainer
var _mode: String = "slots"
var _slot: int = 1


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Engine.time_scale = 1.0
	AudioBus.music("lobby")
	GameState.in_battle = false
	var bg: TextureRect = TextureRect.new()
	bg.texture = load("res://assets/backgrounds/ch01/1sky.png")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED   # 16:10·21:9에서도 빈칸 없이
	add_child(bg)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var title: Label = UiKit.label(tr("UI_TITLE"), 28, Color(1, 0.85, 0.35))
	title.position = Vector2(0, 30)
	title.size = Vector2(640, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	if Demo.is_demo():   # 체험판 표시
		var tag: Label = UiKit.label(tr("UI_DEMO_TAG"), 10, Color(0.6, 1, 0.7))
		tag.position = Vector2(0, 70)
		tag.size = Vector2(640, 16)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(tag)
	_box = UiKit.vbox(6)
	_box.position = Vector2(170, 100)
	_box.custom_minimum_size = Vector2(300, 0)
	add_child(_box)
	_show_slots()


func _show_slots() -> void:
	_mode = "slots"
	UiKit.clear(_box)
	_box.add_child(UiKit.label(tr("TITLE_PICK_SLOT"), 10, UiKit.FOCUS))
	var first: Button = null
	for d: int in SaveManager.SLOT_COUNT:
		var s: Dictionary = SaveManager.slot_summary(d)
		var text: String = tr("DIFF_%d" % d) + "  —  "
		if s.is_empty():
			text += tr("TITLE_NEW")
		else:
			text += tr("TITLE_SLOT_INFO") % [int(s["highest"]), UiKit.num(int(s["gold"])), int(s["chars"])]
		var b: Button = UiKit.button(text, _pick_slot.bind(d), Vector2(300, 24))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if d == GameState.Difficulty.HARD and s.is_empty() and not DifficultyRules.is_hard_unlocked():
			b.disabled = true
			b.text = tr("DIFF_2") + "  —  " + tr("TITLE_HARD_LOCKED") % DifficultyRules.hard_unlock_floor()
		_box.add_child(b)
		_box.add_child(UiKit.label("   " + tr("DIFF_DESC_%d" % d), 7, UiKit.DIM))
		if first == null and not b.disabled:
			first = b
	_box.add_child(UiKit.button(tr("SET_TITLE"), _open_settings, Vector2(300, 18)))
	first.grab_focus.call_deferred()


func _open_settings() -> void:
	var s: SettingsMenu = SettingsMenu.new()
	add_child(s)
	s.closed.connect(func() -> void:
		get_tree().reload_current_scene())   # 언어가 바뀌었을 수 있으니 다시 그림


func _pick_slot(d: int) -> void:
	_slot = d
	var data: Dictionary = SaveManager.load_slot(d)
	if not data.is_empty():
		GameState.load_profile(data)
		get_tree().change_scene_to_file("res://scenes/ui/lobby.tscn")
	else:
		_show_classes()


func _show_classes() -> void:
	_mode = "classes"
	UiKit.clear(_box)
	_box.position = Vector2(60, 90)
	_box.add_child(UiKit.label(tr("TITLE_PICK_CLASS"), 10, UiKit.FOCUS))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_box.add_child(grid)
	var first: Button = null
	for c: String in Collection.class_ids():
		var b: Button = UiKit.button("", _new_game.bind(c), Vector2(166, 74))
		var row: HBoxContainer = UiKit.hbox(4)
		row.position = Vector2(4, 4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon: TextureRect = UiKit.char_icon(c, 64)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var info: VBoxContainer = UiKit.vbox(1)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(UiKit.label(Collection.char_name(c), 10))
		var desc: Label = UiKit.label(tr("CLASS_DESC_" + c.to_upper()), 7, UiKit.DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(90, 0)
		info.add_child(desc)
		row.add_child(info)
		b.add_child(row)
		grid.add_child(b)
		if first == null:
			first = b
	_box.add_child(UiKit.label(tr("TITLE_BACK_HINT"), 7, UiKit.DIM))
	first.grab_focus.call_deferred()


func _new_game(class_id: String) -> void:
	GameState.new_profile(_slot as GameState.Difficulty, class_id)
	SaveManager.save_current()
	get_tree().change_scene_to_file("res://scenes/ui/lobby.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
	elif (event.is_action_pressed("ui_cancel") or event.is_action_pressed("dodge")) and _mode == "classes":
		_box.position = Vector2(170, 100)
		_show_slots()
		get_viewport().set_input_as_handled()
