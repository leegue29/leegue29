class_name Hud
extends CanvasLayer
## 화면 고정 UI. 글은 모두 번역 키로 씀 (localization/translations.csv).
## 화면 왼쪽 PANEL_W(128px, 640의 1/5)는 상태 화면으로 떼어 냄 (2026-11-27 요청 ⑤, 같은 날 오른쪽→왼쪽). 싸움 화면은 오른쪽 512px.
## - 상태 화면 위: 층·구역/웨이브·빠름/자동·교체 대기
## - 상태 화면 가운데: 조작 중인 캐릭터 상태 (얼굴·이름·줄/성향, HP·MP·필살기·가드, 스킬 칸 5개, 포션·상태 이상, 공격·방어 수치)
## - 상태 화면 아래: 파티 5명 (얼굴·이름·줄·HP·MP, 조작 중이면 금색 테두리)
## - 싸움 화면: 보스 이름·HP·페이즈·그로기 (위쪽 가운데), GO →, 스킬 이름, 결과 문구, 배너, 튜토리얼 힌트

const PANEL_W: float = 128.0          # 상태 화면 너비 (FloorStage.VIEW_W = 640 - PANEL_W)
const FIELD_W: float = 640.0 - PANEL_W
const FIELD_X: float = PANEL_W       # 싸움 화면이 시작하는 화면 x
const PAD: float = 5.0                # 상태 화면 안쪽 여백
const INNER_W: float = PANEL_W - PAD * 2.0
const SLOT_KEYS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]
const SLOT_W: float = 22.0            # 스킬 칸(아이콘) 한 변
const SLOT_GAP: float = 2.0
const PORTRAIT_SIZE: float = 28.0     # 얼굴 (tools/prepare_portraits.py가 28×28로 자름)
const ICON_DIR: String = "res://assets/ui/skills/"
const POTION_ICON: String = "res://assets/ui/potion.png"
const PORTRAIT_DIR: String = "res://assets/ui/portraits/"
const GOLD: Color = Color(0.85, 0.68, 0.3)
const PANEL_BG: Color = Color(0.06, 0.05, 0.09)
const LINE: Color = Color(0.3, 0.24, 0.16)
const DIM: Color = Color(0.62, 0.6, 0.68)
# 상태 화면 안의 세로 자리 (px)
const Y_INFO: float = 3.0
const Y_LEADER: float = 52.0
const Y_PARTY: float = 202.0
const PARTY_ROW_H: float = 31.0

var _party: Array[Player] = []
var _leader: Player
var _panel: Control
var _root: Node                      # 그리기 도우미가 붙일 부모 (상태 화면 또는 이 레이어)
# 조작 캐릭터
var _hp: Array[ColorRect] = []
var _mp: Array[ColorRect] = []
var _ult: Array[ColorRect] = []
var _guard: Array[ColorRect] = []
var _name_label: Label
var _role_label: Label
var _hp_text: Label
var _stat_atk: Label
var _stat_def: Label
var _status_label: Label
var _portrait: TextureRect
var _portrait_frame: ColorRect
var _portrait_flash: float = 0.0
var _slots: Array = []           # [배경, 쿨타임 덮개, 키 글자, 아이콘]
var _potion_label: Label        # 개수 (×3)
var _potion_key: Label
var _potion_icon: TextureRect
# 파티
var _party_rows: Array = []      # [테두리, 얼굴, 이름, HP 막대, MP 막대, 줄 글자]
# 정보
var _floor_label: Label
var _wave_label: Label
var _run_label: Label
var _swap_label: Label
# 싸움 화면
var _go_label: Label
var _center_label: Label
var _sub_label: Label
var _skill_label: Label
var _skill_time: float = 0.0
# 필살기 컷인 (2026-11-30): 싸움 화면을 가로지르는 띠 + 키아트 + 스킬 이름. 시간은 실제 시간(히트스톱과 상관없이)
var _cut: Control
var _cut_band: ColorRect
var _cut_edge_top: ColorRect
var _cut_edge_bottom: ColorRect
var _cut_art: TextureRect
var _cut_name: Label
var _cut_who: Label
var _cut_start: int = -1
var _go_blink: float = 0.35
var _go_time: float = 0.0
var _boss: Boss
var _boss_name: Label
var _boss_hp: Array[ColorRect] = []
var _boss_groggy: Array[ColorRect] = []
var _boss_phase: Label
var _banner: Label
var _banner_time: float = 0.0
var _hint: Label
var _hint_time: float = 0.0


func _ready() -> void:
	layer = 10
	_root = self
	_build_field()
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_root = _panel
	_build_panel()
	_root = self
	_fit_panel()
	get_viewport().size_changed.connect(_fit_panel)
	GameState.input_device_changed.connect(_on_device_changed)


## 상태 화면은 늘 화면 왼쪽 끝·위아래 끝까지 (16:10이면 아래로 늘어난 화면에 맞춤)
func _fit_panel() -> void:
	var vis: Vector2 = get_viewport().get_visible_rect().size
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(PANEL_W, maxf(vis.y, 360.0))
	(_panel.get_child(0) as ColorRect).size = _panel.size
	(_panel.get_child(1) as ColorRect).size.y = _panel.size.y


## 싸움 화면(오른쪽 512px) 위에 겹치는 글: 가운데 정렬은 싸움 화면 가운데 기준
func _build_field() -> void:
	_go_label = _label(Vector2(FIELD_X + FIELD_W - 100.0, 160), 20, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label.text = tr("UI_GO")
	_go_label.visible = false
	_center_label = _label(Vector2(FIELD_X, 140), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label.size.x = FIELD_W
	_sub_label = _label(Vector2(FIELD_X, 176), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_label.size.x = FIELD_W
	_skill_label = _label(Vector2(FIELD_X, 92), 16, HORIZONTAL_ALIGNMENT_CENTER)   # 20px (스킬을 쓴 게 잘 보이게)
	_skill_label.label_settings.outline_size = 4
	_skill_label.size.x = FIELD_W
	var mid: float = FIELD_X + FIELD_W / 2.0
	_boss_name = _label(Vector2(mid - 150.0, 4), 9, HORIZONTAL_ALIGNMENT_CENTER)
	_boss_name.size.x = 300
	_boss_hp = _bar(Vector2(mid - 140.0, 18), 280, 6, Color(0.8, 0.15, 0.25))
	_boss_groggy = _bar(Vector2(mid - 140.0, 27), 280, 2, Color(1.0, 0.9, 0.4))
	_boss_phase = _label(Vector2(mid + 144.0, 14), 7, HORIZONTAL_ALIGNMENT_LEFT)
	set_boss(null, "")
	_build_cutin()
	_banner = _label(Vector2(FIELD_X, 112), 14, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.size.x = FIELD_W
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint = _label(Vector2(FIELD_X, 330), 9, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.size.x = FIELD_W
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_panel() -> void:
	_rect(Vector2.ZERO, Vector2(PANEL_W, 360), PANEL_BG)        # 바탕 (child 0)
	_rect(Vector2(PANEL_W - 1.0, 0), Vector2(1, 360), GOLD)    # 싸움 화면과의 경계선 (child 1)
	# 정보
	_floor_label = _label(Vector2(PAD, Y_INFO), 9, HORIZONTAL_ALIGNMENT_LEFT)
	_wave_label = _label(Vector2(PAD, Y_INFO + 14), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_run_label = _label(Vector2(PAD, Y_INFO + 25), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_run_label.modulate = Color(0.6, 1.0, 0.7)
	_swap_label = _label(Vector2(PAD, Y_INFO + 35), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_swap_label.modulate = DIM
	_rect(Vector2(PAD, Y_LEADER - 3), Vector2(INNER_W, 1), LINE)
	# 조작 캐릭터 상태: 금색 테두리 얼굴 + 이름·줄/성향
	var y: float = Y_LEADER
	_portrait_frame = _rect(Vector2(PAD - 1, y), Vector2(PORTRAIT_SIZE + 2, PORTRAIT_SIZE + 2), GOLD)
	_rect(Vector2(PAD, y + 1), Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE), Color(0.1, 0.08, 0.14))
	_portrait = _face(Vector2(PAD, y + 1))
	_name_label = _label(Vector2(PAD + PORTRAIT_SIZE + 5, y + 1), 8, HORIZONTAL_ALIGNMENT_LEFT)
	_name_label.size.x = INNER_W - PORTRAIT_SIZE - 5
	_name_label.clip_text = true
	_role_label = _label(Vector2(PAD + PORTRAIT_SIZE + 5, y + 15), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_role_label.modulate = DIM
	y += PORTRAIT_SIZE + 5
	_hp_text = _label(Vector2(PAD, y - 3), 7, HORIZONTAL_ALIGNMENT_RIGHT)
	_hp_text.size.x = INNER_W
	y += 9
	_hp = _bar(Vector2(PAD, y), INNER_W, 5, Color(0.85, 0.2, 0.2))
	_mp = _bar(Vector2(PAD, y + 7), INNER_W, 3, Color(0.3, 0.5, 1.0))
	_ult = _bar(Vector2(PAD, y + 12), INNER_W, 3, Color(1.0, 0.8, 0.2))
	_guard = _bar(Vector2(PAD, y + 17), INNER_W / 2.0, 2, Color(0.7, 0.85, 1.0))
	y += 23
	# 스킬 칸: 아이콘 위에 쿨타임 덮개, 왼쪽 아래에 작은 키 글자
	for i: int in SLOT_KEYS.size():
		var x: float = PAD + i * (SLOT_W + SLOT_GAP)
		var bg: ColorRect = _rect(Vector2(x - 1, y - 1), Vector2(SLOT_W + 2, SLOT_W + 2), Color(0.14, 0.11, 0.17))
		var icon: TextureRect = _icon(Vector2(x, y))
		var cover: ColorRect = _rect(Vector2(x, y), Vector2(SLOT_W, SLOT_W), Color(0, 0, 0, 0.6))
		var key: Label = _key_label(Vector2(x, y))
		key.text = _key_name(SLOT_KEYS[i])
		_slots.append([bg, cover, key, icon])
	y += SLOT_W + 4
	# 포션: 아이콘 + 왼쪽 아래 키 + 오른쪽 개수, 그 옆에 상태 이상
	_potion_icon = _icon(Vector2(PAD, y))
	if ResourceLoader.exists(POTION_ICON):
		_potion_icon.texture = load(POTION_ICON)
	_potion_key = _key_label(Vector2(PAD, y))
	_potion_label = _label(Vector2(PAD + SLOT_W + 1, y + 6), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_status_label = _label(Vector2(PAD + SLOT_W + 22, y + 6), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_status_label.size.x = INNER_W - SLOT_W - 22
	_status_label.clip_text = true
	_status_label.modulate = Color(1.0, 0.7, 0.5)
	y += SLOT_W + 2
	# 공격·방어 수치
	_stat_atk = _label(Vector2(PAD, y), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_stat_def = _label(Vector2(PAD, y + 10), 7, HORIZONTAL_ALIGNMENT_LEFT)
	for l: Label in [_stat_atk, _stat_def]:
		l.modulate = DIM
	_rect(Vector2(PAD, Y_PARTY - 4), Vector2(INNER_W, 1), LINE)


func _face(pos: Vector2) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.position = pos
	t.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	t.stretch_mode = TextureRect.STRETCH_KEEP
	_root.add_child(t)
	return t


## 키보드면 키 이름, 컨트롤러면 그 기기의 버튼 이름 (스킬은 "LB+X"처럼)
static func key_name(action: String) -> String:
	return GameInput.prompt(action)


func _key_name(action: String) -> String:
	return Hud.key_name(action)


func _rect(pos: Vector2, rect_size: Vector2, color: Color) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.position = pos
	r.size = rect_size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(r)
	return r


## [배경, 채움] 막대
func _bar(pos: Vector2, width: float, height: float, color: Color) -> Array[ColorRect]:
	var back: ColorRect = _rect(pos - Vector2(1, 1), Vector2(width + 2, height + 2), Color(0.08, 0.05, 0.06, 0.9))
	var fill: ColorRect = _rect(pos, Vector2(width, height), color)
	fill.set_meta("full", width)
	return [back, fill]


func _set_bar(bar: Array[ColorRect], ratio: float) -> void:
	bar[1].size.x = roundf(float(bar[1].get_meta("full")) * clampf(ratio, 0.0, 1.0))


func _icon(pos: Vector2) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.position = pos
	t.size = Vector2(SLOT_W, SLOT_W)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # 아이콘은 크게 그려 줄인 것이라 부드럽게
	_root.add_child(t)
	return t


## 칸 왼쪽 아래에 붙는 작은 키 글자
func _key_label(slot_pos: Vector2) -> Label:
	var l: Label = _label(slot_pos + Vector2(0, SLOT_W - 12), 6, HORIZONTAL_ALIGNMENT_LEFT)
	l.label_settings.outline_size = 2
	return l


func _label(pos: Vector2, font_size: int, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.position = pos
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(font_size)
	s.outline_size = 3
	s.outline_color = Color(0, 0, 0)
	l.label_settings = s
	_root.add_child(l)
	return l


func bind_party(members: Array[Player]) -> void:
	_party = members
	_root = _panel
	for i: int in members.size():
		var y: float = Y_PARTY + i * PARTY_ROW_H
		var frame: ColorRect = _rect(Vector2(PAD - 1, y - 1), Vector2(PORTRAIT_SIZE + 2, PORTRAIT_SIZE + 2), LINE)
		_rect(Vector2(PAD, y), Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE), Color(0.1, 0.08, 0.14))
		var face: TextureRect = _face(Vector2(PAD, y))
		var path: String = PORTRAIT_DIR + members[i].char_id + ".png"
		face.texture = load(path) if ResourceLoader.exists(path) else null
		var x: float = PAD + PORTRAIT_SIZE + 4
		var w: float = INNER_W - PORTRAIT_SIZE - 4
		var name_l: Label = _label(Vector2(x, y), 7, HORIZONTAL_ALIGNMENT_LEFT)
		name_l.text = Collection.char_name(members[i].char_id)
		name_l.size.x = w - 18   # 긴 이름(영어 등)이 줄 글자를 덮지 않게 자름
		name_l.clip_text = true
		var row_l: Label = _label(Vector2(x, y), 7, HORIZONTAL_ALIGNMENT_RIGHT)
		row_l.size.x = w
		row_l.text = tr("ROW_%d" % members[i].row)
		row_l.modulate = DIM
		var hp: Array[ColorRect] = _bar(Vector2(x, y + 15), w, 4, Color(0.85, 0.25, 0.25))
		var mp: Array[ColorRect] = _bar(Vector2(x, y + 22), w, 2, Color(0.3, 0.5, 1.0))
		_party_rows.append([frame, face, name_l, hp, mp, row_l])
	_root = self


func set_leader(p: Player) -> void:
	_leader = p
	if p != null:
		for i: int in SLOT_KEYS.size():
			var path: String = ICON_DIR + String(p.skills[SLOT_KEYS[i]].get("id", "")) + ".png" if p.skills.has(SLOT_KEYS[i]) else ""
			(_slots[i][3] as TextureRect).texture = load(path) if path != "" and ResourceLoader.exists(path) else null
		_name_label.text = "%s  Lv%d" % [Collection.char_name(p.char_id), p.level]
		_role_label.text = "%s · %s" % [tr("ROW_%d" % p.row), tr("STANCE_" + p.stance.to_upper())]
		var face: String = PORTRAIT_DIR + p.char_id + ".png"   # 하위 캐릭터(견습 검사 등)도 자기 얼굴
		_portrait.texture = load(face) if ResourceLoader.exists(face) else null
		_portrait_flash = 0.25   # 바뀐 순간 테두리가 잠깐 밝게
		_stat_atk.text = tr("PANEL_ATK") % [roundi(float(p.stats["phys_attack"])), roundi(float(p.stats["magic_attack"]))]
		_stat_def.text = tr("PANEL_DEF") % [roundi(float(p.stats["holy_attack"])), roundi(p.defense)]


func set_go_blink(seconds: float) -> void:
	_go_blink = seconds


func set_wave(zone: int, zone_count: int, wave: int, wave_count: int) -> void:
	_wave_label.text = tr("UI_WAVE") % [zone, zone_count, wave, wave_count]


var _potions: int = 0


func set_potions(n: int) -> void:
	_potions = n
	_potion_key.text = _key_name("potion")
	_potion_label.text = "×%d" % n
	_potion_icon.modulate = Color(1, 1, 1) if n > 0 else Color(0.4, 0.4, 0.4)
	_potion_label.modulate = Color(1, 1, 1) if n > 0 else Color(0.5, 0.5, 0.5)


func _on_device_changed(_device: String) -> void:
	refresh_keys()


## 키를 바꾸거나 입력 기기가 바뀐 뒤 화면의 키 글자를 다시 씀
func refresh_keys() -> void:
	for i: int in SLOT_KEYS.size():
		_slots[i][2].text = _key_name(SLOT_KEYS[i])
	set_potions(_potions)


func set_swap_ready(seconds_left: float) -> void:
	_swap_label.text = tr("UI_SWAP_WAIT") % seconds_left if seconds_left > 0.0 else ""


func show_go(on: bool) -> void:
	_go_label.visible = on
	_go_time = 0.0


func show_center(key: String, sub_key: String = "", args: Array = []) -> void:
	_center_label.text = (tr(key) % args if not args.is_empty() else tr(key)) if key != "" else ""
	_sub_label.text = tr(sub_key) if sub_key != "" else ""


## 상태 화면 위: 빠름(×2)·자동 전투 표시
func set_run_state(fast: bool, auto: bool) -> void:
	var parts: Array[String] = []
	if fast:
		parts.append(tr("UI_SPEED_FAST"))
	if auto:
		parts.append(tr("UI_AUTO_ON"))
	_run_label.text = "  ".join(parts)


func set_floor(n: int) -> void:
	_floor_label.text = tr("UI_FLOOR") % n


func show_banner(text: String, seconds: float) -> void:
	_banner.text = text
	_banner_time = seconds


## 일시정지 메뉴가 열려 있는 동안 배너 숨기기 (남은 시간은 그대로)
func set_banner_hidden(hidden: bool) -> void:
	_banner.visible = not hidden


func show_hint(text: String) -> void:
	_hint.text = text
	_hint_time = 3.6


func set_boss(b: Boss, boss_name: String) -> void:
	_boss = b
	var on: bool = b != null
	_boss_name.text = boss_name
	for c: CanvasItem in [_boss_name, _boss_phase, _boss_hp[0], _boss_hp[1], _boss_groggy[0], _boss_groggy[1]]:
		c.visible = on


## tint: 스킬 속성 색
func _build_cutin() -> void:
	_cut = Control.new()
	_cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.position = Vector2(FIELD_X, 118)
	_cut.size = Vector2(FIELD_W, 76)
	_cut.clip_contents = true
	_cut.visible = false
	_root.add_child(_cut)
	_cut_band = ColorRect.new()
	_cut_band.color = Color(0.03, 0.02, 0.06, 0.82)
	_cut_band.size = _cut.size
	_cut_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.add_child(_cut_band)
	_cut_art = TextureRect.new()
	_cut_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cut_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cut_art.size = Vector2(150, 76)
	_cut_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.add_child(_cut_art)
	for i: int in 2:
		var e: ColorRect = ColorRect.new()
		e.size = Vector2(FIELD_W, 2)
		e.position = Vector2(0, 0 if i == 0 else 74)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cut.add_child(e)
		if i == 0:
			_cut_edge_top = e
		else:
			_cut_edge_bottom = e
	_cut_name = Label.new()
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(20)
	s.outline_size = 5
	s.outline_color = Color(0, 0, 0)
	_cut_name.label_settings = s
	_cut_name.position = Vector2(150, 18)
	_cut_name.size = Vector2(FIELD_W - 160, 34)
	_cut_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.add_child(_cut_name)
	_cut_who = Label.new()
	var s2: LabelSettings = LabelSettings.new()
	s2.font_size = GameFonts.px(9)
	s2.outline_size = 3
	s2.outline_color = Color(0, 0, 0)
	_cut_who.label_settings = s2
	_cut_who.position = Vector2(152, 6)
	_cut_who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.add_child(_cut_who)


## 필살기 컷인: 누가 쓰든 (리더·동료). 등급 색 테두리, 직업 키아트가 왼쪽에서 들어옴
func ult_cutin(member: Player, skill_text: String, tint: Color) -> void:
	var art: String = "res://assets/ui/keyart/%s.png" % member.class_id
	var face: String = PORTRAIT_DIR + member.char_id + ".png"
	_cut_art.texture = load(art) if ResourceLoader.exists(art) else (load(face) if ResourceLoader.exists(face) else null)
	var gc: Color = Grades.color(member.grade)
	_cut_edge_top.color = gc
	_cut_edge_bottom.color = gc
	_cut_name.text = skill_text
	_cut_name.label_settings.font_color = tint.lightened(0.35)
	_cut_who.text = "%s  %s" % [Collection.char_name(member.char_id), Grades.label(member.grade, false)]
	_cut_who.label_settings.font_color = gc.lightened(0.2)
	_cut_start = Time.get_ticks_msec()
	_cut.visible = true
	_update_cutin()


func _update_cutin() -> void:
	if _cut_start < 0:
		return
	var cfg: Dictionary = DataDB.get_tuning()["feel"]
	var total: float = float(cfg.get("ult_cutin_time", 1.0))
	var t: float = float(Time.get_ticks_msec() - _cut_start) / 1000.0
	if t >= total:
		_cut.visible = false
		_cut_start = -1
		return
	var k_in: float = clampf(t / 0.15, 0.0, 1.0)
	var k_out: float = clampf((total - t) / 0.2, 0.0, 1.0)
	_cut.modulate.a = minf(k_in, k_out)
	_cut.scale = Vector2(1.0, lerpf(0.2, 1.0, ease(k_in, 0.4)))
	_cut.pivot_offset = _cut.size / 2.0
	_cut_art.position.x = lerpf(-150.0, 0.0, ease(k_in, 0.3)) + t * 8.0
	_cut_name.position.x = lerpf(FIELD_W, 150.0, ease(clampf((t - 0.05) / 0.2, 0.0, 1.0), 0.3))


func popup_skill(text: String, tint: Color = Color(1, 1, 1)) -> void:
	_skill_label.text = text
	_skill_label.modulate = tint
	_skill_time = 1.0


## 상태 이상·버프 한 줄 (화상 2 · 독 1 …)
func _status_text(p: Player) -> String:
	var parts: Array[String] = []
	for s: String in p.status.list():
		var n: int = p.status.stacks(s)
		parts.append(tr("COND_" + s.to_upper()) + (" %d" % n if n > 1 else ""))
	return " · ".join(parts)


func _process(delta: float) -> void:
	if _go_label.visible:
		_go_time += delta
		_go_label.modulate.a = 1.0 if int(_go_time / _go_blink) % 2 == 0 else 0.25
	if _banner_time > 0.0:
		_banner_time -= delta
		_banner.modulate.a = clampf(_banner_time, 0.0, 1.0)
	if _hint_time > 0.0:
		_hint_time -= delta
		_hint.modulate.a = clampf(_hint_time, 0.0, 1.0)
	if _boss != null:
		_set_bar(_boss_hp, float(_boss.hp) / float(maxi(_boss.max_hp, 1)))
		_set_bar(_boss_groggy, _boss.groggy / maxf(_boss.groggy_max, 1.0))
		_boss_phase.text = "%d/%d" % [_boss.phase + 1, _boss.phase_count] + (" !" if _boss.enraged else "") \
				+ ("  " + tr("BOSS_SHIELD") if _boss.shield_active else "") \
				+ ("  " + _boss.parts_text() if not _boss.parts.is_empty() else "")
	_update_cutin()
	if _skill_time > 0.0:
		_skill_time -= delta
		_skill_label.modulate.a = clampf(_skill_time * 2.0, 0.0, 1.0)
	if _portrait_flash > 0.0:
		_portrait_flash = maxf(0.0, _portrait_flash - delta)
		_portrait_frame.color = GOLD.lerp(Color(1, 1, 0.85), _portrait_flash / 0.25)
	if _leader != null:
		var p: Player = _leader
		_portrait.modulate = Color(0.45, 0.45, 0.45) if p.is_dead else Color.WHITE
		_set_bar(_hp, float(p.hp) / float(p.max_hp))
		_hp_text.text = "HP %d / %d" % [p.hp, p.max_hp]
		_set_bar(_mp, p.mp / float(p.max_mp))
		_set_bar(_ult, p.ult / 100.0)
		_set_bar(_guard, p.guard_gauge / 100.0)
		_status_label.text = _status_text(p)
		for i: int in SLOT_KEYS.size():
			var slot: String = SLOT_KEYS[i]
			var cover: ColorRect = _slots[i][1]
			if not p.skills.has(slot):
				cover.size.y = SLOT_W
				cover.color = Color(0, 0, 0, 0.8)
			elif slot == "ultimate":
				cover.color = Color(0, 0, 0, 0.6)
				cover.size.y = roundf(SLOT_W * (1.0 - p.ult / 100.0))
			else:
				var cd_total: float = DataDB.parse_number_at(p.skills[slot].get("cooldown", ""), 0, 1.0)
				var left: float = float(p.cooldowns.get(slot, 0.0))
				cover.color = Color(0.1, 0.1, 0.4, 0.7) if p.mp < float(p.skills[slot].get("mp", 0)) and left <= 0.0 else Color(0, 0, 0, 0.6)
				cover.size.y = SLOT_W if (p.mp < float(p.skills[slot].get("mp", 0)) and left <= 0.0) else roundf(SLOT_W * left / maxf(cd_total, 0.01))
	for i: int in _party_rows.size():
		var m: Player = _party[i]
		var r: Array = _party_rows[i]
		_set_bar(r[3], float(m.hp) / float(m.max_hp))
		_set_bar(r[4], m.mp / float(m.max_mp))
		(r[0] as ColorRect).color = GOLD if m == _leader else LINE
		var shade: Color = Color(0.45, 0.45, 0.45) if m.is_dead else Color.WHITE
		(r[1] as TextureRect).modulate = shade
		(r[2] as Label).modulate = shade
