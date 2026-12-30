class_name Hud
extends CanvasLayer
## 화면 고정 UI. 글은 모두 번역 키로 씀 (localization/translations.csv).
## 2026-12-03 사용자 요청 '전투 화면 UI 1단계': 왼쪽 상태 화면(128px)을 없애고 위·아래 띠로. 싸움 화면은 640px 전체.
## - 위 띠: 층 · 구역/웨이브 · 금화 · 출전 인원(살아 있는/전체) · 빠름/자동 · 교체 대기
## - 아래 띠 왼쪽: 조작 중인 캐릭터 (얼굴·이름·HP·MP·필살기·가드, 스킬 칸 5개, 포션, 상태 이상)
## - 아래 띠 오른쪽: 출전 5명 (얼굴·줄·HP·MP, 조작 중이면 금색 테두리). 누르면 member_clicked → 직업 정보·장비 창 (MemberInfo)
## - 싸움 화면: 보스 이름·HP·페이즈·그로기 (위 띠 아래 가운데), GO →, 스킬 이름, 결과 문구, 배너, 튜토리얼 힌트
## 2026-12-30 '달빛 금장': 띠 그림 대신 위·아래가 남색으로 옅게 물들고 그 위에 금테 칸·막대 (LuxBox)

signal member_clicked(index: int)

const FIELD_W: float = 640.0
const FIELD_X: float = 0.0            # 싸움 화면이 시작하는 화면 x (FloorStage 날씨 좌표용)
const TOP_H: float = 18.0             # 위 띠 높이
const BOTTOM_H: float = 32.0          # 아래 띠 높이
const FIELD_SHIFT_Y: float = 16.0     # 바닥(258~344)이 아래 띠에 가리지 않게 카메라를 아래로 (그림이 16px 위로)
const PAD: float = 4.0
const SLOT_KEYS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]
const SLOT_W: float = 22.0            # 스킬 칸(아이콘) 한 변
const SLOT_GAP: float = 5.0
const PORTRAIT_SIZE: float = 28.0     # 얼굴 (tools/prepare_portraits.py가 28×28로 자름)
const MEMBER_W: float = 54.0          # 아래 띠 오른쪽 파티원 한 칸
const ICON_DIR: String = "res://assets/ui/skills/"
const POTION_ICON: String = "res://assets/ui/potion.png"
const GOLD_ICON: String = "res://assets/ui/gold.png"
const PORTRAIT_DIR: String = "res://assets/ui/portraits/"
const FRAME_DIR: String = "res://assets/ui/frames/"
const ULT_W: float = 28.0             # 필살기 칸은 크게
const LEADER_FACE: float = 38.0       # 조작 캐릭터 얼굴
const GOLD: Color = Color(0.93, 0.79, 0.48)
const DIM: Color = Color(0.72, 0.74, 0.84)
const VEIL: Color = Color(0.015, 0.025, 0.08)

var _party: Array[Player] = []
var _leader: Player
var _top: Control                    # 위 띠
var _bottom: Control                 # 아래 띠 (화면 아래 끝에 붙음)
var _root: Node                      # 그리기 도우미가 붙일 부모
# 조작 캐릭터
var _hp: Array[Panel] = []
var _mp: Array[Panel] = []
var _ult: Array[Panel] = []
var _guard: Array[Panel] = []
var _name_label: Label
var _hp_text: Label
var _status_label: Label
var _portrait: TextureRect
var _aff_star: Label        # 리더 얼굴 위 별: 이 스테이지에 유리한 직업을 조작 중 (2026-12-06)
var _portrait_frame: Control
var _portrait_flash: float = 0.0
var _slots: Array = []           # [배경, 쿨타임 덮개, 키 글자, 아이콘]
var _potion_label: Label        # 개수 (×3)
var _potion_key: Label
var _potion_icon: TextureRect
# 파티
var _party_rows: Array = []      # [테두리, 얼굴, 줄 글자, HP 막대, MP 막대]
# 위 띠 정보
var _floor_label: Label
var _wave_label: Label
var _gold_label: Label
var _gold_shown: float = -1.0    # 금화 숫자가 올라가는 연출
var _members_label: Label
var _run_label: Label
var _swap_label: Label
var _swap_icon: TextureRect
# 싸움 화면
var _go_label: Label
var _center_label: Label
var _sub_label: Label
var _skill_label: Label
var _skill_time: float = 0.0
var _boss_skill: Control        # 보스 스킬 이름 리본 (보스 HP 막대 아래)
var _boss_skill_label: Label
var _boss_skill_time: float = 0.0
var _boss_skill_total: float = 1.0
var _boss_rage: bool = false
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
var _boss_hp: Array[Panel] = []
var _boss_groggy: Array[Panel] = []
var _boss_phase: Label
var _banner: Label
var _banner_time: float = 0.0
var _hint: Label
var _hint_time: float = 0.0
# 화면 가장자리 번쩍임 (2026-12-04 UI 3단계): 리더가 크게 맞으면 빨갛게
var _edge: TextureRect
var _edge_time: float = 0.0
var _edge_total: float = 0.0
var _edge_peak: float = 0.0


func _ready() -> void:
	layer = 10
	_root = self
	_build_field()
	_top = _layer_control()
	_root = _top
	_build_top()
	_bottom = _layer_control()
	_root = _bottom
	_build_bottom()
	move_child(_top, 0)      # 어두운 막이 보스 이름·힌트를 덮지 않게 맨 뒤로
	move_child(_bottom, 0)
	_root = self
	_fit_bars()
	get_viewport().size_changed.connect(_fit_bars)
	GameState.input_device_changed.connect(_on_device_changed)


func _layer_control() -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## 위 띠는 화면 위 끝, 아래 띠는 화면 아래 끝 (16:10이면 늘어난 화면 끝에 붙음). 힌트도 아래 띠 바로 위
func _fit_bars() -> void:
	var vis: Vector2 = get_viewport().get_visible_rect().size
	var h: float = maxf(vis.y, 360.0)
	_top.position = Vector2.ZERO
	_bottom.position = Vector2(0.0, h - BOTTOM_H)
	_hint.position.y = h - BOTTOM_H - 16.0
	_edge.size = Vector2(maxf(vis.x, FIELD_W), h)


## 화면 위(위로 갈수록)·아래(아래로 갈수록)를 남색으로 옅게 물들임. 글과 칸이 어떤 배경에서도 잘 보이게
func _veil(rect: Rect2, down: bool, strength: float) -> void:
	var c: Control = Control.new()
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a: Color = Color(VEIL, 0.0 if down else strength)
	var b: Color = Color(VEIL, strength if down else 0.0)
	c.draw.connect(func() -> void:
		var w: float = maxf(get_viewport().get_visible_rect().size.x, rect.size.x)
		c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, rect.size.y), Vector2(0, rect.size.y)]), PackedColorArray([a, a, b, b])))
	_root.add_child(c)


## 금테 판 (LuxBox)
func _plate(pos: Vector2, plate_size: Vector2, style: StyleBox) -> Panel:
	var p: Panel = Panel.new()
	p.add_theme_stylebox_override("panel", style)
	p.position = pos
	p.size = plate_size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p)
	return p


## 그림 아이콘 (12px). 그림이 없으면 null
func _hud_icon(name: String, pos: Vector2, icon_size: float = 12.0) -> TextureRect:
	var path: String = FRAME_DIR + name + ".png"
	if not ResourceLoader.exists(path):
		return null
	var t: TextureRect = _icon(pos, icon_size)
	t.texture = load(HdArt.path(path))
	return t


## 얼굴·스킬 칸. gold면 밝은 금테
func _slot_box(pos: Vector2, box_size: Vector2, gold: bool) -> Panel:
	var p: Panel = _plate(pos, box_size, UiKit.slot_box(gold))
	p.set_meta("gold", gold)
	return p


## 칸 테두리를 밝은 금테/보통 테로 (리더가 바뀔 때 파티 칸)
func _set_slot_gold(frame: Panel, gold: bool) -> void:
	if bool(frame.get_meta("gold")) == gold:
		return   # 매 프레임 부르므로 바뀔 때만
	frame.set_meta("gold", gold)
	frame.add_theme_stylebox_override("panel", UiKit.slot_box(gold))


## 싸움 화면(640px) 위에 겹치는 글
func _build_field() -> void:
	_edge = TextureRect.new()
	_edge.texture = _edge_texture()
	_edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_edge.stretch_mode = TextureRect.STRETCH_SCALE
	_edge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.size = Vector2(FIELD_W, 360)
	_edge.visible = false
	add_child(_edge)
	_go_label = _label(Vector2(FIELD_W - 100.0, 160), 20, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label.text = tr("UI_GO")
	_go_label.visible = false
	_center_label = _label(Vector2(FIELD_X, 134), 30, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label.size.x = FIELD_W
	_sub_label = _label(Vector2(FIELD_X, 176), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_label.size.x = FIELD_W
	_skill_label = _label(Vector2(FIELD_X, 90), 19, HORIZONTAL_ALIGNMENT_CENTER)
	_skill_label.label_settings.outline_size = 4
	_skill_label.size.x = FIELD_W
	var mid: float = FIELD_X + FIELD_W / 2.0
	var y: float = TOP_H + 3.0
	_boss_name = _label(Vector2(mid - 150.0, y - 3.0), 11, HORIZONTAL_ALIGNMENT_CENTER)
	_boss_name.size.x = 300
	_boss_name.label_settings.font_color = Color(1.0, 0.93, 0.72)
	_boss_name.label_settings.outline_size = 4
	_boss_hp = _bar(Vector2(mid - 146.0, y + 14), 292, 8, Color(0.88, 0.16, 0.26))
	_boss_groggy = _bar(Vector2(mid - 110.0, y + 25), 220, 2.5, Color(1.0, 0.86, 0.36))
	_boss_phase = _label(Vector2(mid + 151.0, y + 12), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_boss_phase.label_settings.outline_size = 3
	_boss_skill = UiKit.ribbon("", 240.0, 11)
	_boss_skill.position = Vector2(mid - 120.0, y + 34)
	_boss_skill.pivot_offset = Vector2(120, 12)
	_boss_skill_label = _boss_skill.get_child(_boss_skill.get_child_count() - 1) as Label
	_boss_skill.visible = false
	_root.add_child(_boss_skill)
	set_boss(null, "")
	_build_cutin()
	_banner = _label(Vector2(FIELD_X, 112), 14, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.size.x = FIELD_W
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint = _label(Vector2(FIELD_X, 360.0 - BOTTOM_H - 16.0), 9, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.size.x = FIELD_W
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## 위: 왼쪽 층·구역/웨이브, 가운데 오른쪽 교체 대기·빠름/자동, 오른쪽 끝 출전 인원·금화
func _build_top() -> void:
	_veil(Rect2(0, 0, FIELD_W, TOP_H + 40.0), false, 0.7)
	_hud_icon("icon_floor", Vector2(6, 3), 14.0)
	_floor_label = _label(Vector2(23, 1), 11, HORIZONTAL_ALIGNMENT_LEFT)
	_floor_label.label_settings.font_color = UiKit.FOCUS
	_hud_icon("icon_wave", Vector2(74, 4), 12.0)
	_wave_label = _label(Vector2(89, 4), 8, HORIZONTAL_ALIGNMENT_LEFT)
	# 오른쪽 끝: 금화 · 출전 인원
	var pill: LuxBox = UiKit.button_box(-0.04, 0.85)
	pill.cut = 5.0
	_plate(Vector2(FIELD_W - 78.0, 3), Vector2(72, 15), pill)
	var gold_icon: TextureRect = _icon(Vector2(FIELD_W - 74.0, 4), 13.0)
	gold_icon.texture = load(HdArt.path(GOLD_ICON)) if ResourceLoader.exists(GOLD_ICON) else null
	_gold_label = _label(Vector2(FIELD_W - 60.0, 4), 8, HORIZONTAL_ALIGNMENT_RIGHT)
	_gold_label.size.x = 48
	_gold_label.label_settings.font_color = Color(1.0, 0.9, 0.62)
	_hud_icon("icon_party", Vector2(FIELD_W - 118.0, 4), 12.0)
	_members_label = _label(Vector2(FIELD_W - 103.0, 4), 8, HORIZONTAL_ALIGNMENT_LEFT)
	# 빠름·자동, 교체 대기
	_run_label = _label(Vector2(FIELD_W - 284.0, 4), 8, HORIZONTAL_ALIGNMENT_RIGHT)
	_run_label.size.x = 158
	_run_label.modulate = Color(0.68, 1.0, 0.78)
	_swap_label = _label(Vector2(FIELD_W - 400.0, 4), 8, HORIZONTAL_ALIGNMENT_RIGHT)
	_swap_label.size.x = 98
	_swap_label.modulate = DIM
	_swap_icon = _hud_icon("icon_swap", Vector2(FIELD_W - 300.0, 4))   # 교체 대기 글 바로 오른쪽
	if _swap_icon != null:
		_swap_icon.visible = false


## 아래: 리더(큰 얼굴·이름·막대) · 스킬 4칸 + 큰 필살기 · 포션 · 상태 이상 | 파티 5명
func _build_bottom() -> void:
	_veil(Rect2(0, -22, FIELD_W, BOTTOM_H + 22.0), true, 0.94)
	# 조작 캐릭터
	var face_at: Vector2 = Vector2(6, BOTTOM_H - LEADER_FACE - 3.0)
	_portrait_frame = _slot_box(face_at - Vector2.ONE, Vector2.ONE * (LEADER_FACE + 2.0), true)
	_portrait = _face(face_at, LEADER_FACE)
	var x: float = 6.0 + LEADER_FACE + 7.0
	var w: float = 104.0
	_name_label = _label(Vector2(x, -9), 8, HORIZONTAL_ALIGNMENT_LEFT)
	_name_label.size.x = w - 34.0   # 오른쪽은 HP 숫자 자리
	_name_label.clip_text = true
	_hp_text = _label(Vector2(x, -8), 7, HORIZONTAL_ALIGNMENT_RIGHT)
	_hp_text.size.x = w
	_hp = _bar(Vector2(x, 5), w, 6, Color(0.9, 0.22, 0.24))
	_mp = _bar(Vector2(x, 14), w, 3.5, Color(0.3, 0.55, 1.0))
	_ult = _bar(Vector2(x, 20.5), w, 2.5, Color(1.0, 0.8, 0.3))
	_guard = _bar(Vector2(x, 26), w / 2.0, 1.5, Color(0.75, 0.88, 1.0))
	# 스킬 칸: 아이콘 위에 쿨타임 덮개, 아래에 작은 키 글자. 필살기는 크게
	x += w + 9.0
	var sx: float = x
	for i: int in SLOT_KEYS.size():
		var sw: float = ULT_W if i == 4 else SLOT_W
		var at: Vector2 = Vector2(sx, BOTTOM_H - 4.0 - sw)
		var bg: Panel = _slot_box(at - Vector2.ONE, Vector2.ONE * (sw + 2.0), i == 4)
		var icon: TextureRect = _icon(at, sw)
		var cover: ColorRect = _rect(at, Vector2(sw, sw), Color(0, 0, 0, 0.6))
		var key: Label = _key_label(at, sw)
		key.text = _key_name(SLOT_KEYS[i])
		_slots.append([bg, cover, key, icon])
		sx += sw + SLOT_GAP
	# 포션: 아이콘 + 키 + 오른쪽 위 개수
	sx += 4.0
	var pa: Vector2 = Vector2(sx, BOTTOM_H - 4.0 - SLOT_W)
	_slot_box(pa - Vector2.ONE, Vector2.ONE * (SLOT_W + 2.0), false)
	_potion_icon = _icon(pa)
	if ResourceLoader.exists(POTION_ICON):
		_potion_icon.texture = load(HdArt.path(POTION_ICON))
	_potion_key = _key_label(pa, SLOT_W)
	_potion_label = _label(pa + Vector2(4, -6), 8, HORIZONTAL_ALIGNMENT_RIGHT)
	_potion_label.size.x = SLOT_W
	# 상태 이상 (화상 2 · 독 1 …): 스킬 칸 위
	_status_label = _label(Vector2(x, -10), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_status_label.size.x = 112
	_status_label.clip_text = true
	_status_label.modulate = Color(1.0, 0.75, 0.55)


func _face(pos: Vector2, face_size: float = PORTRAIT_SIZE) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.position = pos
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = Vector2(face_size, face_size)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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


## [배경, 채움] 막대: 어두운 홈 + 가는 금테, 채움은 위가 밝은 그러데이션
func _bar(pos: Vector2, width: float, height: float, color: Color) -> Array[Panel]:
	var bs: LuxBox = LuxBox.new()
	bs.top = Color(0.0, 0.005, 0.03, 0.85)
	bs.bottom = Color(0.05, 0.065, 0.15, 0.85)
	bs.line = Color(UiKit.LINE, 0.75)
	bs.line_width = 0.4
	bs.cut = minf(1.6, height * 0.4)
	var back: Panel = _plate(pos - Vector2.ONE, Vector2(width + 2.0, height + 2.0), bs)
	var fill: Panel = _plate(pos, Vector2(width, height), _fill_box(color, height))
	fill.set_meta("full", width)
	fill.set_meta("height", height)
	return [back, fill]


func _fill_box(color: Color, height: float) -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = color.lightened(0.38)
	s.bottom = color.darkened(0.28)
	s.line = Color(0, 0, 0, 0)
	s.cut = minf(1.0, height * 0.3)
	return s


func _set_bar(bar: Array[Panel], ratio: float) -> void:
	var w: float = snappedf(float(bar[1].get_meta("full")) * clampf(ratio, 0.0, 1.0), 0.33)
	if bar[1].size.x != w:
		bar[1].size.x = w


func _icon(pos: Vector2, icon_size: float = SLOT_W) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.position = pos
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = Vector2(icon_size, icon_size)
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # 아이콘은 크게 그려 줄인 것이라 부드럽게
	_root.add_child(t)
	return t


## 칸 왼쪽 아래에 붙는 작은 키 글자
func _key_label(slot_pos: Vector2, w: float) -> Label:
	var l: Label = _label(slot_pos + Vector2(1, w - 9.0), 7, HORIZONTAL_ALIGNMENT_LEFT)
	l.label_settings.outline_size = 2
	return l


func _label(pos: Vector2, font_size: int, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.position = pos
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(font_size)
	if font_size >= UiKit.HEAD_SIZE:
		s.font = GameFonts.heading()
	s.outline_size = 2 if font_size < 14 else 4
	s.outline_color = Color(0.01, 0.015, 0.06, 0.85)
	l.label_settings = s
	_root.add_child(l)
	return l


func bind_party(members: Array[Player]) -> void:
	_party = members
	_warm_textures(members)
	_root = _bottom
	var party_x: float = FIELD_W - 6.0 - MEMBER_W * 5.0
	for i: int in members.size():
		var x: float = party_x + i * MEMBER_W
		var frame: Panel = _slot_box(Vector2(x - 1.0, 0), Vector2.ONE * (PORTRAIT_SIZE + 2.0), false)
		var face: TextureRect = _face(Vector2(x, 1))
		var path: String = PORTRAIT_DIR + members[i].art_id + ".png"
		face.texture = load(HdArt.path(path)) if ResourceLoader.exists(path) else null
		var bx: float = x + PORTRAIT_SIZE + 5.0
		var bw: float = MEMBER_W - PORTRAIT_SIZE - 9.0
		var row_l: Label = _label(Vector2(bx - 1.0, 3), 7, HORIZONTAL_ALIGNMENT_LEFT)
		row_l.text = tr("ROW_%d" % members[i].row)
		row_l.modulate = DIM
		var hp: Array[Panel] = _bar(Vector2(bx, 17), bw, 4, Color(0.9, 0.24, 0.26))
		var mp: Array[Panel] = _bar(Vector2(bx, 24), bw, 2.5, Color(0.3, 0.55, 1.0))
		_party_rows.append([frame, face, row_l, hp, mp])
		# 이 스테이지에 유리한 직업이면 얼굴 왼쪽 위에 별 (Tab으로 골라 조작하면 보너스)
		var fav: String = Synergy.favored_class(GameState.current_floor) if members[i].stage == null else Synergy.favored_class(members[i].stage.floor_num)
		if fav != "" and members[i].class_id == fav:
			_star_mark(Vector2(x - 8, -12))
		# 칸 전체를 누르면 그 동료의 정보·장비 창 (2단계). 키보드·패드는 일시정지 메뉴 '파티 정보'
		var hit: Button = Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.position = Vector2(x - 1, 1)
		hit.size = Vector2(MEMBER_W - 2, BOTTOM_H - 2)
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.tooltip_text = tr("INFO_TITLE")
		hit.pressed.connect(func() -> void: member_clicked.emit(i))
		_bottom.add_child(hit)
	_root = self


## 금색 ★ (유리한 직업 표시)
func _star_mark(pos: Vector2) -> Label:
	var l: Label = _label(pos, 16, HORIZONTAL_ALIGNMENT_LEFT)
	l.text = "★"
	l.label_settings.font_color = Color(1, 0.85, 0.25)
	l.label_settings.outline_size = 4
	l.label_settings.outline_color = Color(0.35, 0.15, 0)
	return l


## 유리한 직업으로 바꿨을 때 알림 (스킬 이름 자리, 금색)
func show_affinity(class_name_text: String) -> void:
	var cfg: Dictionary = Synergy.affinity_cfg()
	popup_skill(tr("AFFINITY_ON") % [class_name_text, roundi((float(cfg.get("leader_damage_mult", 1.0)) - 1.0) * 100.0),
			roundi((1.0 - float(cfg.get("leader_cooldown_mult", 1.0))) * 100.0)], Color(1, 0.85, 0.35))


## 리더 바꾸기(Tab·쓰러짐)·필살기 컷인 때 그림을 디스크에서 다시 읽으면 한 프레임이 15~20ms 걸려 끊김 (2026-12-06 측정).
## 출진 때 파티 모두의 스킬 아이콘·얼굴·키아트를 한 번 읽어 두고 층이 끝날 때까지 붙잡아 둠.
var _tex_cache: Dictionary = {}


func _tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _tex_cache.has(path):
		_tex_cache[path] = load(HdArt.path(path)) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


func _warm_textures(members: Array[Player]) -> void:
	for m: Player in members:
		for k: String in SLOT_KEYS:
			if m.skills.has(k):
				_tex(ICON_DIR + String(m.skills[k].get("id", "")) + ".png")
		_tex(PORTRAIT_DIR + m.art_id + ".png")
		_tex(UiKit.cutin_path(m))


func set_leader(p: Player) -> void:
	_leader = p
	if _aff_star == null and _portrait != null:
		_root = _bottom
		_aff_star = _star_mark(Vector2(0, -20))
		_root = self
	if _aff_star != null:
		_aff_star.visible = p != null and p.affinity_active
	if p != null:
		for i: int in SLOT_KEYS.size():
			var path: String = ICON_DIR + String(p.skills[SLOT_KEYS[i]].get("id", "")) + ".png" if p.skills.has(SLOT_KEYS[i]) else ""
			(_slots[i][3] as TextureRect).texture = _tex(path)
		_name_label.text = "%s Lv%d" % [Collection.char_name(p.char_id), p.level]
		var face: String = PORTRAIT_DIR + p.art_id + ".png"   # 하위 캐릭터(견습 검사 등)도 자기 얼굴
		_portrait.texture = _tex(face)
		_portrait_flash = 0.25   # 바뀐 순간 테두리가 잠깐 밝게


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
	if _swap_icon != null:
		_swap_icon.visible = seconds_left > 0.0


func show_go(on: bool) -> void:
	_go_label.visible = on
	_go_time = 0.0


func show_center(key: String, sub_key: String = "", args: Array = []) -> void:
	_center_label.text = (tr(key) % args if not args.is_empty() else tr(key)) if key != "" else ""
	_sub_label.text = tr(sub_key) if sub_key != "" else ""


## 위 띠 오른쪽: 빠름(×2)·자동 전투 표시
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


## 가운데는 비고 가장자리로 갈수록 진해지는 흰 테 (modulate로 색을 입힘). 가장자리에서 안쪽 30%까지만
static func _edge_texture() -> ImageTexture:
	var w: int = 64
	var h: int = 36
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in h:
		for x: int in w:
			var d: float = minf(minf(float(x), float(w - 1 - x)) / float(w - 1), minf(float(y), float(h - 1 - y)) / float(h - 1)) * 2.0
			var a: float = pow(clampf(1.0 - d / 0.3, 0.0, 1.0), 2.0) * 0.9
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## 화면 가장자리 번쩍임. strength 0~1 (설정 '번쩍임 줄이기'면 절반)
func edge_flash(color: Color, strength: float, seconds: float) -> void:
	var peak: float = clampf(strength, 0.0, 1.0) * (0.5 if GameSettings.get_bool("reduce_flash") else 1.0)
	if _edge_time > 0.0 and _edge_peak * (_edge_time / _edge_total) > peak:
		return   # 더 센 번쩍임이 아직 남아 있으면 그대로
	_edge.modulate = Color(color.r, color.g, color.b, peak)
	_edge_peak = peak
	_edge_time = seconds
	_edge_total = seconds
	_edge.visible = true


func show_hint(text: String) -> void:
	_hint.text = text
	_hint_time = 3.6


## 보스 스킬 이름: 리본이 튀어나왔다가 사라짐. rage면 글이 주황
func boss_skill(text: String, color: Color, seconds: float, rage: bool) -> void:
	_boss_skill_label.text = text
	_boss_skill_label.label_settings.font_color = Color(1, 0.75, 0.35) if rage else Color(1, 0.95, 0.8)
	_boss_skill_label.label_settings.outline_color = color.darkened(0.75)
	_boss_skill_time = seconds
	_boss_skill_total = seconds
	_boss_skill.visible = true
	_boss_skill.scale = Vector2(0.4, 0.4)
	var tw: Tween = _boss_skill.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_boss_skill, "scale", Vector2(1.08, 1.08), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_boss_skill, "scale", Vector2.ONE, 0.08)


## 분노 모드: 보스 HP 막대를 주황빛으로
func set_boss_rage(on: bool) -> void:
	_boss_rage = on
	_boss_hp[1].add_theme_stylebox_override("panel", _fill_box(Color(1.0, 0.45, 0.1) if on else Color(0.88, 0.16, 0.26), 8.0))


func set_boss(b: Boss, boss_name: String) -> void:
	_boss = b
	if b == null or not b.raging:
		set_boss_rage(false)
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
	_cut_band.color = Color(0.015, 0.025, 0.09, 0.84)
	_cut_band.size = _cut.size
	_cut_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.add_child(_cut_band)
	_cut_art = TextureRect.new()
	_cut_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cut_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cut_art.size = Vector2(150, 76)
	_cut_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cut_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut.add_child(_cut_art)
	for i: int in 2:
		var e: ColorRect = ColorRect.new()
		e.size = Vector2(FIELD_W, 1.4)
		e.position = Vector2(0, 0 if i == 0 else 74)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cut.add_child(e)
		if i == 0:
			_cut_edge_top = e
		else:
			_cut_edge_bottom = e
	_cut_name = Label.new()
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(26)
	s.font = GameFonts.heading()
	s.outline_size = 5
	s.outline_color = Color(0, 0, 0)
	_cut_name.label_settings = s
	_cut_name.position = Vector2(150, 19)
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


## 필살기 컷인: 누가 쓰든 (리더·동료). 등급 색 테두리, 키아트(전직이면 전직 키아트)가 왼쪽에서 들어옴
func ult_cutin(member: Player, skill_text: String, tint: Color) -> void:
	var art: String = UiKit.cutin_path(member)
	var face: String = PORTRAIT_DIR + member.art_id + ".png"
	_cut_art.texture = _tex(art) if _tex(art) != null else _tex(face)
	var gc: Color = Grades.color(member.grade)
	_cut_edge_top.color = gc
	_cut_edge_bottom.color = gc
	_cut_name.text = skill_text
	_cut_name.label_settings.font_color = tint.lightened(0.35)
	_cut_who.text = "%s  %s" % [Collection.char_name(member.char_id), Grades.label(member.grade, false)]
	_cut_who.label_settings.font_color = gc.lightened(0.2)
	_cut_start = Time.get_ticks_msec()
	for label: Label in [_banner, _hint, _skill_label]:   # 안내 글자가 필살기 이름을 가리지 않게 띠를 그 위에
		if label.get_parent() == _cut.get_parent() and label.get_index() > _cut.get_index():
			_cut.get_parent().move_child(_cut, label.get_index())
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
	_cut_art.position.x = lerpf(-150.0, -8.0, ease(k_in, 0.3)) + t * 8.0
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
	_update_top(delta)
	if _go_label.visible:
		_go_time += delta
		_go_label.modulate.a = 1.0 if int(_go_time / _go_blink) % 2 == 0 else 0.25
	if _banner_time > 0.0:
		_banner_time -= delta
		_banner.modulate.a = clampf(_banner_time, 0.0, 1.0)
	if _edge_time > 0.0:
		_edge_time = maxf(0.0, _edge_time - delta)
		_edge.modulate.a = _edge_peak * (_edge_time / _edge_total)
		_edge.visible = _edge_time > 0.0
	if _hint_time > 0.0:
		_hint_time -= delta
		_hint.modulate.a = clampf(_hint_time, 0.0, 1.0)
	if _boss != null:
		_set_bar(_boss_hp, float(_boss.hp) / float(maxi(_boss.max_hp, 1)))
		_set_bar(_boss_groggy, _boss.groggy / maxf(_boss.groggy_max, 1.0))
		_boss_phase.text = "%d/%d" % [_boss.phase + 1, _boss.phase_count] + (" !" if _boss.enraged else "") \
				+ ("  " + tr("BOSS_RAGE") if _boss.raging else "") \
				+ ("  " + tr("BOSS_SHIELD") if _boss.shield_active else "") \
				+ ("  " + _boss.parts_text() if not _boss.parts.is_empty() else "")
	_update_cutin()
	if _boss_skill_time > 0.0:
		_boss_skill_time -= delta
		_boss_skill.modulate.a = clampf(_boss_skill_time / minf(0.4, _boss_skill_total), 0.0, 1.0)
		_boss_skill.visible = _boss_skill_time > 0.0
	if _skill_time > 0.0:
		_skill_time -= delta
		_skill_label.modulate.a = clampf(_skill_time * 2.0, 0.0, 1.0)
	if _portrait_flash > 0.0:
		_portrait_flash = maxf(0.0, _portrait_flash - delta)
		_portrait_frame.modulate = Color.WHITE.lerp(Color(1.8, 1.8, 1.4), _portrait_flash / 0.25)   # 바뀐 순간 금테가 번쩍
	if _leader != null:
		var p: Player = _leader
		_portrait.modulate = Color(0.45, 0.45, 0.45) if p.is_dead else Color.WHITE
		_set_bar(_hp, float(p.hp) / float(p.max_hp))
		_hp_text.text = "%d/%d" % [p.hp, p.max_hp]
		_set_bar(_mp, p.mp / float(p.max_mp))
		_set_bar(_ult, p.ult / 100.0)
		_set_bar(_guard, p.guard_gauge / 100.0)
		_status_label.text = _status_text(p)
		for i: int in SLOT_KEYS.size():
			var slot: String = SLOT_KEYS[i]
			var cover: ColorRect = _slots[i][1]
			var sw: float = ULT_W if i == 4 else SLOT_W
			if not p.skills.has(slot):
				cover.size.y = sw
				cover.color = Color(0, 0, 0, 0.8)
			elif slot == "ultimate":
				cover.color = Color(0, 0, 0, 0.6)
				cover.size.y = roundf(sw * (1.0 - p.ult / 100.0))
			else:
				var cd_total: float = DataDB.parse_number_at(p.skills[slot].get("cooldown", ""), 0, 1.0)
				var left: float = float(p.cooldowns.get(slot, 0.0))
				cover.color = Color(0.1, 0.1, 0.4, 0.7) if p.mp < float(p.skills[slot].get("mp", 0)) and left <= 0.0 else Color(0, 0, 0, 0.6)
				cover.size.y = sw if (p.mp < float(p.skills[slot].get("mp", 0)) and left <= 0.0) else roundf(sw * left / maxf(cd_total, 0.01))
	for i: int in _party_rows.size():
		var m: Player = _party[i]
		var r: Array = _party_rows[i]
		_set_bar(r[3], float(m.hp) / float(m.max_hp))
		_set_bar(r[4], m.mp / float(m.max_mp))
		_set_slot_gold(r[0] as Panel, m == _leader)
		(r[1] as TextureRect).modulate = Color(0.35, 0.35, 0.35) if m.is_dead else Color.WHITE


## 위 띠: 금화(늘면 숫자가 올라감) · 출전 인원 (살아 있는/전체)
func _update_top(delta: float) -> void:
	var gold: float = float(GameState.profile.get("gold", 0)) if GameState.profile is Dictionary else 0.0
	if _gold_shown < 0.0 or gold < _gold_shown:
		_gold_shown = gold
	elif gold > _gold_shown:
		_gold_shown = minf(gold, _gold_shown + maxf(1.0, (gold - _gold_shown) * minf(1.0, delta * 8.0)))
	_gold_label.text = UiKit.num(roundi(_gold_shown))
	var alive: int = 0
	for m: Player in _party:
		if not m.is_dead:
			alive += 1
	_members_label.text = "%d/%d" % [alive, _party.size()]
