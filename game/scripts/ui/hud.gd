class_name Hud
extends CanvasLayer
## 화면 고정 UI. 글은 모두 번역 키로 씀 (localization/translations.csv).
## - 왼쪽 위: 리더 HP·MP·필살기 게이지·가드 게이지, 스킬 칸 4개 + 필살기 칸 (쿨타임 표시)
## - 오른쪽 위: 파티 5명 HP, 리더 교체 쿨타임
## - 웨이브 표시, GO →, 스킬 이름, 결과 문구

const SLOT_KEYS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]

var _party: Array[Player] = []
var _leader: Player
var _hp: Array[ColorRect] = []
var _mp: Array[ColorRect] = []
var _ult: Array[ColorRect] = []
var _guard: Array[ColorRect] = []
var _name_label: Label
var _hp_text: Label
var _slots: Array = []           # [배경, 쿨타임 덮개, 글자]
var _party_rows: Array = []      # [이름, HP 채움, 리더 표시]
var _swap_label: Label
var _wave_label: Label
var _go_label: Label
var _center_label: Label
var _sub_label: Label
var _skill_label: Label
var _skill_time: float = 0.0
var _go_blink: float = 0.35
var _go_time: float = 0.0


func _ready() -> void:
	layer = 10
	_name_label = _label(Vector2(10, 4), 8, HORIZONTAL_ALIGNMENT_LEFT)
	_hp = _bar(Vector2(10, 16), 120, 5, Color(0.85, 0.2, 0.2))
	_hp_text = _label(Vector2(134, 12), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_mp = _bar(Vector2(10, 23), 120, 3, Color(0.3, 0.5, 1.0))
	_ult = _bar(Vector2(10, 28), 120, 3, Color(1.0, 0.8, 0.2))
	_guard = _bar(Vector2(10, 33), 60, 2, Color(0.7, 0.85, 1.0))
	for i: int in SLOT_KEYS.size():
		var x: float = 10.0 + i * 24.0
		var bg: ColorRect = _rect(Vector2(x, 40), Vector2(20, 14), Color(0.1, 0.08, 0.12, 0.85))
		var cover: ColorRect = _rect(Vector2(x, 40), Vector2(20, 14), Color(0, 0, 0, 0.6))
		var key: Label = _label(Vector2(x, 41), 7, HORIZONTAL_ALIGNMENT_CENTER)
		key.size.x = 20
		key.text = _key_name(SLOT_KEYS[i])
		_slots.append([bg, cover, key])
	_wave_label = _label(Vector2(10, 58), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_swap_label = _label(Vector2(560, 4), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label = _label(Vector2(540, 160), 20, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label.text = tr("UI_GO")
	_go_label.visible = false
	_center_label = _label(Vector2(0, 140), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label.size.x = 640
	_sub_label = _label(Vector2(0, 176), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_label.size.x = 640
	_skill_label = _label(Vector2(0, 96), 12, HORIZONTAL_ALIGNMENT_CENTER)
	_skill_label.size.x = 640


## Input Map에 등록된 첫 키보드 키 이름
func _key_name(action: String) -> String:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return OS.get_keycode_string((ev as InputEventKey).physical_keycode)
	return "?"


func _rect(pos: Vector2, rect_size: Vector2, color: Color) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.position = pos
	r.size = rect_size
	r.color = color
	add_child(r)
	return r


## [배경, 채움] 막대
func _bar(pos: Vector2, width: float, height: float, color: Color) -> Array[ColorRect]:
	var back: ColorRect = _rect(pos - Vector2(1, 1), Vector2(width + 2, height + 2), Color(0.08, 0.05, 0.06, 0.9))
	var fill: ColorRect = _rect(pos, Vector2(width, height), color)
	fill.set_meta("full", width)
	return [back, fill]


func _set_bar(bar: Array[ColorRect], ratio: float) -> void:
	bar[1].size.x = roundf(float(bar[1].get_meta("full")) * clampf(ratio, 0.0, 1.0))


func _label(pos: Vector2, font_size: int, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.position = pos
	l.horizontal_alignment = align
	var s: LabelSettings = LabelSettings.new()
	s.font_size = font_size
	s.outline_size = 3
	s.outline_color = Color(0, 0, 0)
	l.label_settings = s
	add_child(l)
	return l


func bind_party(members: Array[Player]) -> void:
	_party = members
	for i: int in members.size():
		var y: float = 16.0 + i * 11.0
		var name_l: Label = _label(Vector2(540, y - 3), 7, HORIZONTAL_ALIGNMENT_LEFT)
		name_l.text = tr("CLASS_" + members[i].class_id.to_upper())
		var bar: Array[ColorRect] = _bar(Vector2(586, y), 46, 3, Color(0.85, 0.25, 0.25))
		var mark: Label = _label(Vector2(530, y - 3), 7, HORIZONTAL_ALIGNMENT_LEFT)
		mark.text = "▶"
		_party_rows.append([name_l, bar, mark])


func set_leader(p: Player) -> void:
	_leader = p
	if p != null:
		_name_label.text = "%s  Lv%d" % [tr("CLASS_" + p.class_id.to_upper()), p.level]


func set_go_blink(seconds: float) -> void:
	_go_blink = seconds


func set_wave(zone: int, zone_count: int, wave: int, wave_count: int) -> void:
	_wave_label.text = tr("UI_WAVE") % [zone, zone_count, wave, wave_count]


func set_swap_ready(seconds_left: float) -> void:
	_swap_label.text = tr("UI_SWAP_WAIT") % seconds_left if seconds_left > 0.0 else ""


func show_go(on: bool) -> void:
	_go_label.visible = on
	_go_time = 0.0


func show_center(key: String, sub_key: String = "", args: Array = []) -> void:
	_center_label.text = (tr(key) % args if not args.is_empty() else tr(key)) if key != "" else ""
	_sub_label.text = tr(sub_key) if sub_key != "" else ""


func popup_skill(text: String) -> void:
	_skill_label.text = text
	_skill_time = 1.0


func _process(delta: float) -> void:
	if _go_label.visible:
		_go_time += delta
		_go_label.modulate.a = 1.0 if int(_go_time / _go_blink) % 2 == 0 else 0.25
	if _skill_time > 0.0:
		_skill_time -= delta
		_skill_label.modulate.a = clampf(_skill_time * 2.0, 0.0, 1.0)
	if _leader != null:
		var p: Player = _leader
		_set_bar(_hp, float(p.hp) / float(p.max_hp))
		_hp_text.text = "%d / %d" % [p.hp, p.max_hp]
		_set_bar(_mp, p.mp / float(p.max_mp))
		_set_bar(_ult, p.ult / 100.0)
		_set_bar(_guard, p.guard_gauge / 100.0)
		for i: int in SLOT_KEYS.size():
			var slot: String = SLOT_KEYS[i]
			var cover: ColorRect = _slots[i][1]
			if not p.skills.has(slot):
				cover.size.y = 14
				cover.color = Color(0, 0, 0, 0.8)
			elif slot == "ultimate":
				cover.color = Color(0, 0, 0, 0.6)
				cover.size.y = roundf(14.0 * (1.0 - p.ult / 100.0))
			else:
				var cd_total: float = DataDB.parse_number_at(p.skills[slot].get("cooldown", ""), 0, 1.0)
				var left: float = float(p.cooldowns.get(slot, 0.0))
				cover.color = Color(0.1, 0.1, 0.4, 0.7) if p.mp < float(p.skills[slot].get("mp", 0)) and left <= 0.0 else Color(0, 0, 0, 0.6)
				cover.size.y = 14.0 if (p.mp < float(p.skills[slot].get("mp", 0)) and left <= 0.0) else roundf(14.0 * left / maxf(cd_total, 0.01))
	for i: int in _party_rows.size():
		var m: Player = _party[i]
		_set_bar(_party_rows[i][1], float(m.hp) / float(m.max_hp))
		(_party_rows[i][2] as Label).visible = m == _leader
		(_party_rows[i][0] as Label).modulate = Color(0.5, 0.5, 0.5) if m.is_dead else Color.WHITE
