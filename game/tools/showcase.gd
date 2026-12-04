extends Node
## 확인용 보여주기 (2026-11-30 '테스트 요청'): 게임에 넣은 것을 차례로 보여 줌. 게임 저장은 건드리지 않음.
##  1) 무기 6종 · 2) 방어구 6종 — 등급 C~SSS 아이콘 (v2 그림 + 등급 빛 연출)
##  3) 등급 C → SSS 파티 5명이 스킬·필살기를 차례로 씀 (등급 필드 효과·스킬 연출·필살기 컷인·동료 스킬 이름)
## 아무 키나 누르면 다음으로 넘어감. 끝나면 닫힘.
## 실행 (game 폴더에서, 창 모드):
##   godot --path . res://tools/showcase.tscn
##   -- --class=mage : 한 직업만 (2026-12-01) — 그 직업 무기·방어구 등급표 한 쪽, 그다음 그 캐릭터 혼자 등급 C → SSS로 싸움
##                     (오른쪽 위에 지금 등급의 무기·방어구 아이콘)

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
var _class: String = ""        # --class=mage: 한 직업만 보여 줌
var _gear_box: Control         # 한 직업 모드: 전투 중 오른쪽 위 장비 아이콘
var _shots: String = ""        # --shots=폴더: 1초마다 화면 저장 (확인용)
var _shot_t: float = 0.0
var _total: float = 0.0


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.profile = {}
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--class="):
			_class = a.trim_prefix("--class=")
		elif a.begins_with("--shots="):
			_shots = a.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(_shots)
	if _class != "":
		_step = 1   # 무기·방어구를 한 쪽에 같이 보여 주므로 방어구 쪽은 건너뜀
		_show_class_gear()
		return
	_show_items(DataDB.get_tuning()["class_weapon"], "UI_SHOWCASE_WEAPONS")


## 한 직업 모드: 무기·방어구 두 줄, 등급 C~SSS 큰 아이콘
func _show_class_gear() -> void:
	var t: Dictionary = DataDB.get_tuning()
	_page = Control.new()
	_page.theme = UiKit.theme()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_page)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.add_child(bg)
	var v: VBoxContainer = UiKit.vbox(10)
	v.position = Vector2(24, 24)
	_page.add_child(v)
	v.add_child(UiKit.label(tr("UI_SHOWCASE_CLASS_GEAR") % tr("CLASS_" + _class.to_upper()), 12, UiKit.FOCUS))
	var head: HBoxContainer = UiKit.hbox(4)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(96, 0)
	head.add_child(spacer)
	for g: String in Grades.ORDER:
		var l: Label = UiKit.grade_badge(g, true)
		l.custom_minimum_size = Vector2(70, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(l)
	v.add_child(head)
	for kind: String in [t["class_weapon"][_class], t["class_armor"][_class]]:
		var row: HBoxContainer = UiKit.hbox(4)
		var name: Label = UiKit.label(Collection.item_name({"kind": kind, "element": ""}), 8)
		name.custom_minimum_size = Vector2(96, 70)
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(name)
		for g: String in Grades.ORDER:
			var box: CenterContainer = CenterContainer.new()
			box.custom_minimum_size = Vector2(70, 70)
			box.add_child(UiKit.item_icon({"kind": kind, "grade": g}, 64))
			row.add_child(box)
		v.add_child(row)
	v.add_child(UiKit.label(tr("UI_SHOWCASE_NEXT"), 8, UiKit.DIM))
	_time = 0.0


## 한 직업 모드: 전투 화면 오른쪽 위에 지금 등급의 무기·방어구
func _show_gear_box(g: String) -> void:
	if _gear_box != null:
		_gear_box.queue_free()
	var t: Dictionary = DataDB.get_tuning()
	var panel: PanelContainer = PanelContainer.new()
	panel.theme = UiKit.theme()
	panel.position = Vector2(540, 40)
	var v: VBoxContainer = UiKit.vbox(2)
	panel.add_child(v)
	var badge: Label = UiKit.grade_badge(g, true)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(badge)
	var h: HBoxContainer = UiKit.hbox(2)
	v.add_child(h)
	for kind: String in [t["class_weapon"][_class], t["class_armor"][_class]]:
		h.add_child(UiKit.item_icon({"kind": kind, "grade": g}, 40))
	_layer.add_child(panel)
	_gear_box = panel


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
	_stage.roster_override = [_class] if _class != "" else ROSTER
	_stage.fallback_grade_override = g
	_stage.fallback_level_override = 30
	add_child(_stage)
	_stage._hints = []
	_stage.incoming_damage_mult = 0.0
	for i: int in 4:
		_stage.spawn_monster_at(_stage.leader.position + Vector2(90 + i * 22, -10 + i * 10), 999999)
	if _class != "":
		_stage._hud.show_banner(tr("UI_SHOWCASE_CLASS_GRADE") % [tr("CLASS_" + _class.to_upper()), Grades.label(g, false), tr("GRADE_FX_" + g)], 3.0)
		_show_gear_box(g)
	else:
		_stage._hud.show_banner(tr("UI_SHOWCASE_GRADE") % [Grades.label(g, false), tr("GRADE_FX_" + g)], 3.0)
	_cast_timer = 1.2
	_cast_i = 0
	_time = 0.0


func _process(delta: float) -> void:
	_time += delta
	_total += delta
	_shot_t -= delta
	if _shots != "" and _shot_t <= 0.0 and _total > 0.3:
		_shot_t = 1.0
		get_viewport().get_texture().get_image().save_png(_shots.path_join("s%02d_t%05.1f.png" % [_step + maxi(_grade_i, 0), _total]))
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
		var ult_from: int = 6 if _class != "" else 12   # 혼자일 때는 필살기를 더 일찍
		var slot: String = "ultimate" if _cast_i >= ult_from and _cast_i % 4 == 0 else slots[(_cast_i / members.size()) % slots.size()]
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
