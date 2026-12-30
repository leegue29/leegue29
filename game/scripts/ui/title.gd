extends Control
## 타이틀: 저장 슬롯 3개(난이도별, 기획서 9-6·8-1) 고르기 → 이어하기 / 새로 시작(직업 고르기, 2-5) → 로비.
## 어려움은 보통 120층(앞서 해보기는 마지막 층)을 한 번 깨야 열림 (기획서 8-1, DifficultyRules.hard_unlock_floor).

const CARD_SIZE: Vector2 = Vector2(180, 142)   # 난이도 카드 한 장
const CARD_GAP: float = 20.0
const CARD_Y: float = 112.0
const DIFF_COLORS: Array[Color] = [Color(0.55, 0.95, 0.6), Color(1.0, 0.85, 0.35), Color(1.0, 0.45, 0.4)]

var _box: Control   # 난이도 카드 3장 + 설정 버튼
var _mode: String = "slots"
var _slot: int = 1
var _picker: ClassPicker
var _cards: Array[Button] = []


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Engine.time_scale = 1.0
	AudioBus.music("lobby")
	GameState.in_battle = false
	# 2026-12-06: 1챕터 배경이 흐르고 직업 6명이 걸어가는 화면 (새 그림체), 카드·리본은 전투 화면 띠와 같은 그림
	var menu: Dictionary = DataDB.get_tuning().get("menu", {})
	var bg: MenuBackdrop = MenuBackdrop.new()
	add_child(bg)
	bg.setup("ch01", menu.get("title_party", []), float(menu.get("title_dim", 0.2)))
	var veil: Control = Control.new()   # 위·아래를 남색으로 물들여 제목과 카드가 또렷하게
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.draw.connect(func() -> void:
		var s: Vector2 = veil.size
		var top: Color = Color(0.015, 0.03, 0.12, 0.85)
		veil.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, 160), Vector2(0, 160)]), PackedColorArray([top, top, Color(top, 0.25), Color(top, 0.25)]))
		veil.draw_polygon(PackedVector2Array([Vector2(0, 160), Vector2(s.x, 160), s, Vector2(0, s.y)]), PackedColorArray([Color(top, 0.25), Color(top, 0.25), Color(top, 0.1), Color(top, 0.1)])))
	add_child(veil)
	var title: Label = UiKit.label(tr("UI_TITLE"), 48, Color(1, 0.93, 0.74))
	title.label_settings.outline_size = 5
	title.label_settings.outline_color = Color(0.2, 0.12, 0.03, 0.9)
	title.label_settings.shadow_size = 14
	title.label_settings.shadow_color = Color(1.0, 0.72, 0.28, 0.22)
	title.label_settings.shadow_offset = Vector2.ZERO
	title.position = Vector2(0, 8)
	title.size = Vector2(640, 62)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.pivot_offset = Vector2(320, 31)
	add_child(title)
	var tw: Tween = title.create_tween().set_loops()   # 제목이 천천히 숨 쉬듯
	tw.tween_property(title, "scale", Vector2(1.02, 1.02), 1.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(title, "scale", Vector2.ONE, 1.8).set_trans(Tween.TRANS_SINE)
	var line: Control = Control.new()
	line.position = Vector2(170, 73)
	line.size = Vector2(300, 2)
	line.draw.connect(func() -> void: UiKit.draw_divider(line, 300.0))
	add_child(line)
	var pick: Label = UiKit.label(tr("TITLE_PICK_SLOT"), 10, UiKit.TEXT)
	pick.position = Vector2(0, 80)
	pick.size = Vector2(640, 18)
	pick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(pick)
	if Demo.is_demo():   # 체험판 표시
		var tag: Label = UiKit.label(tr("UI_DEMO_TAG"), 9, Color(0.6, 1, 0.7))
		tag.position = Vector2(440, 30)
		tag.size = Vector2(190, 16)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(tag)
	_box = Control.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_show_slots()


func _show_slots() -> void:
	_mode = "slots"
	UiKit.clear(_box)
	_cards = []
	var first: Button = null
	var x0: float = (640.0 - CARD_SIZE.x * 3.0 - CARD_GAP * 2.0) / 2.0
	for d: int in SaveManager.SLOT_COUNT:
		var b: Button = _slot_card(d)
		b.position = Vector2(x0 + float(d) * (CARD_SIZE.x + CARD_GAP), CARD_Y)
		_box.add_child(b)
		_cards.append(b)
		if first == null and not b.disabled:
			first = b
	var set_b: Button = UiKit.button(tr("SET_TITLE"), _open_settings, Vector2(74, 20))
	set_b.position = Vector2(558, 6)
	_box.add_child(set_b)
	# 카드끼리 좌우로, 위로 가면 설정
	for i: int in _cards.size():
		_cards[i].focus_neighbor_top = _cards[i].get_path_to(set_b)
	set_b.focus_neighbor_bottom = set_b.get_path_to(_cards[-1] if not _cards[-1].disabled else _cards[0])
	first.grab_focus.call_deferred()


## 난이도 카드: 이름(색) · 별(어려운 정도) · 저장 내용(시작 직업 얼굴·최고 층·금화·캐릭터 수) 또는 '새로 시작' · 설명
func _slot_card(d: int) -> Button:
	var s: Dictionary = SaveManager.slot_summary(d)
	var locked: bool = d == GameState.Difficulty.HARD and s.is_empty() and not DifficultyRules.is_hard_unlocked()
	var b: Button = UiKit.button("", _pick_slot.bind(d), CARD_SIZE)
	b.size = CARD_SIZE
	b.add_theme_stylebox_override("normal", UiKit.panel_box(0.0, true))
	b.add_theme_stylebox_override("hover", UiKit.panel_box(0.0, true))
	b.add_theme_stylebox_override("pressed", UiKit.panel_box(0.0, true))
	b.add_theme_stylebox_override("disabled", UiKit.panel_box(0.0))
	b.disabled = locked
	b.tooltip_text = tr("DIFF_%d" % d)
	var col: Color = DIFF_COLORS[d] if not locked else UiKit.DIM
	var v: VBoxContainer = UiKit.vbox(3)
	v.position = Vector2(10, 10)
	v.size = Vector2(CARD_SIZE.x - 20, CARD_SIZE.y - 16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var name_l: Label = UiKit.label(tr("DIFF_%d" % d), 17, col)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var stars: HBoxContainer = UiKit.hbox(1)
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	for i: int in 3:
		var st: TextureRect = UiKit.icon(UiKit.FRAME_DIR + "icon_star.png", 12.0)
		st.modulate = (Color(1, 1, 1) if not locked else Color(0.6, 0.6, 0.65)) if i <= d else Color(0.2, 0.2, 0.28, 0.8)
		stars.add_child(st)
	v.add_child(stars)
	var mid: HBoxContainer = UiKit.hbox(6)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.custom_minimum_size = Vector2(0, 40)
	v.add_child(mid)
	if locked:
		var lk: Label = UiKit.label(tr("TITLE_HARD_LOCKED") % DifficultyRules.hard_unlock_floor(), 8, UiKit.DIM)
		lk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lk.custom_minimum_size = Vector2(CARD_SIZE.x - 24, 0)
		mid.add_child(lk)
	elif s.is_empty():
		var nl: Label = UiKit.label("+ " + tr("TITLE_NEW"), 11, UiKit.TEXT)
		mid.add_child(nl)
	else:
		var sc: String = String(s.get("start_class", ""))
		if sc != "":
			mid.add_child(UiKit.portrait_slot(sc, 34, true))
		var info: VBoxContainer = UiKit.vbox(0)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		mid.add_child(info)
		info.add_child(UiKit.label(tr("TITLE_SLOT_HIGHEST") % int(s["highest"]), 9, UiKit.FOCUS))
		info.add_child(UiKit.label(tr("TITLE_SLOT_GOLD") % UiKit.num(int(s["gold"])), 8, Color(1, 0.85, 0.3)))
		info.add_child(UiKit.label(tr("TITLE_SLOT_CHARS") % int(s["chars"]), 8, UiKit.TEXT))
	var desc: Label = UiKit.label(tr("DIFF_DESC_%d" % d), 7, UiKit.DIM if locked else Color(0.82, 0.8, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size = Vector2(CARD_SIZE.x - 20, 0)
	v.add_child(desc)
	var act: Label = UiKit.label(tr("TITLE_CONTINUE") if not s.is_empty() else "", 8, UiKit.FOCUS)
	act.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	act.visible = false
	v.add_child(act)
	# 고른 카드는 살짝 떠오르고 '이어하기' 표시
	b.focus_entered.connect(func() -> void:
		act.visible = act.text != ""
		b.create_tween().tween_property(b, "position:y", CARD_Y - 5.0, 0.1))
	b.focus_exited.connect(func() -> void:
		act.visible = false
		b.create_tween().tween_property(b, "position:y", CARD_Y, 0.1))
	b.mouse_entered.connect(b.grab_focus)
	return b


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
	_box.visible = false   # 아래 슬롯 버튼으로 포커스가 새지 않게
	_picker = ClassPicker.new()
	add_child(_picker)
	_picker.picked.connect(_new_game)
	_picker.picked_advance.connect(_new_game)   # 체험판: 전직 갈래를 골라 시작


func _new_game(class_id: String, advance_id: String = "") -> void:
	GameState.new_profile(_slot as GameState.Difficulty, class_id, advance_id)
	SaveManager.save_current()
	TutorialVideo.play_then(get_tree(), "res://scenes/ui/lobby.tscn")   # 이 난이도 슬롯을 처음 시작할 때 조작 안내 영상


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
	elif (event.is_action_pressed("ui_cancel") or event.is_action_pressed("dodge")) and _mode == "classes":
		_picker.queue_free()
		_picker = null
		_box.visible = true
		_show_slots()
		get_viewport().set_input_as_handled()
