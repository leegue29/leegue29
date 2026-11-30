extends Node
## 확인용 보여주기 (2026-11-30 '테스트 요청'): 게임에 넣은 것을 차례로 보여 줌. 게임 저장은 건드리지 않음.
##  1) 무기 6종 · 2) 방어구 6종 — 등급 C~SSS 아이콘 (v2 그림 + 등급 빛 연출)
##  3) 등급 C → SSS 파티 5명이 스킬·필살기를 차례로 씀 (등급 필드 효과·스킬 연출·필살기 컷인·동료 스킬 이름)
## 아무 키나 누르면 다음으로 넘어감. 끝나면 닫힘.
## 실행 (game 폴더에서, 창 모드):
##   godot --path . res://tools/showcase.tscn

const PAGE_TIME: float = 9.0
const GRADE_TIME: float = 11.0
const ROSTER: Array = ["fighter", "paladin", "elf", "dwarf", "mage"]

var _step: int = 0
var _time: float = 0.0
var _page: Control
var _stage: FloorStage
var _grade_i: int = -1
var _cast_timer: float = 0.0
var _cast_i: int = 0
var _layer: CanvasLayer


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	GameState.profile = {}
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_show_items(DataDB.get_tuning()["class_weapon"], "UI_SHOWCASE_WEAPONS")


func _show_items(kinds: Dictionary, title_key: String) -> void:
	if _page != null:
		_page.queue_free()
	_page = Control.new()
	_page.theme = UiKit.theme()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_page)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.add_child(bg)
	var v: VBoxContainer = UiKit.vbox(4)
	v.position = Vector2(40, 10)
	_page.add_child(v)
	v.add_child(UiKit.label(tr(title_key), 12, UiKit.FOCUS))
	var head: HBoxContainer = UiKit.hbox(6)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(110, 0)
	head.add_child(spacer)
	for g: String in Grades.ORDER:
		var l: Label = UiKit.grade_badge(g, true)
		l.custom_minimum_size = Vector2(72, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(l)
	v.add_child(head)
	for cls: String in kinds:
		var row: HBoxContainer = UiKit.hbox(6)
		var name: Label = UiKit.label(Collection.item_name({"kind": kinds[cls], "element": ""}), 8)
		name.custom_minimum_size = Vector2(110, 44)
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name)
		for g: String in Grades.ORDER:
			var box: CenterContainer = CenterContainer.new()
			box.custom_minimum_size = Vector2(72, 44)
			box.add_child(UiKit.item_icon({"kind": kinds[cls], "grade": g}, 44))
			row.add_child(box)
		v.add_child(row)
	v.add_child(UiKit.label(tr("UI_SHOWCASE_NEXT"), 8, UiKit.DIM))
	_time = 0.0


func _next() -> void:
	_step += 1
	_time = 0.0
	match _step:
		1:
			_show_items(DataDB.get_tuning()["class_armor"], "UI_SHOWCASE_ARMOR")
		2:
			_page.queue_free()
			_page = null
			_next_grade()
		_:
			_next_grade()


func _next_grade() -> void:
	_grade_i += 1
	if _grade_i >= Grades.ORDER.size():
		get_tree().quit()
		return
	if _stage != null:
		_stage.queue_free()
	var g: String = Grades.ORDER[_grade_i]
	GameState.current_floor = 5
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = 5
	_stage.auto_waves = false
	_stage.roster_override = ROSTER
	_stage.fallback_grade_override = g
	_stage.fallback_level_override = 30
	add_child(_stage)
	_stage._hints = []
	_stage.incoming_damage_mult = 0.0
	for i: int in 4:
		_stage.spawn_monster_at(_stage.leader.position + Vector2(90 + i * 22, -10 + i * 10), 999999)
	_stage._hud.show_banner(tr("UI_SHOWCASE_GRADE") % [Grades.label(g, false), tr("GRADE_FX_" + g)], 3.0)
	_cast_timer = 1.2
	_cast_i = 0
	_time = 0.0


func _process(delta: float) -> void:
	_time += delta
	if _step < 2:
		if _time > PAGE_TIME:
			_next()
		return
	if _stage == null:
		return
	if _time > GRADE_TIME:
		_next()
		return
	# 파티가 돌아가며 스킬 1~4, 마지막에 필살기
	_cast_timer -= delta
	if _cast_timer <= 0.0:
		_cast_timer = 0.55
		var members: Array = _stage.party
		var m: Player = members[_cast_i % members.size()]
		var slots: Array = ["skill_1", "skill_2", "skill_3", "skill_4"]
		var slot: String = "ultimate" if _cast_i >= 12 and _cast_i % 4 == 0 else slots[(_cast_i / members.size()) % slots.size()]
		m.mp = float(m.max_mp)
		for k: String in m.cooldowns:
			m.cooldowns[k] = 0.0
		if slot == "ultimate":
			m.ult = 100.0
		if not m.try_skill(slot):
			m.try_skill("skill_1")
		_cast_i += 1


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed():
		get_viewport().set_input_as_handled()
		_next()
