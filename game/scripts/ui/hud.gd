class_name Hud
extends CanvasLayer
## 화면 고정 UI. 글은 모두 번역 키로 씀 (localization/translations.csv).
## 2026-12-03 사용자 요청 '전투 화면 UI 1단계': 왼쪽 상태 화면(128px)을 없애고 위·아래 띠로. 싸움 화면은 640px 전체.
## - 위 띠: 층 · 구역/웨이브 · 금화 · 출전 인원(살아 있는/전체) · 빠름/자동 · 교체 대기
## - 아래 띠 왼쪽: 조작 중인 캐릭터 (얼굴·이름·HP·MP·필살기·가드, 스킬 칸 5개, 포션, 상태 이상)
## - 아래 띠 오른쪽: 출전 5명 (얼굴·줄·HP·MP, 조작 중이면 금색 테두리). 누르면 member_clicked → 직업 정보·장비 창 (MemberInfo)
## - 싸움 화면: 보스 이름·HP·페이즈·그로기 (위 띠 아래 가운데), GO →, 스킬 이름, 결과 문구, 배너, 튜토리얼 힌트
## 띠 테두리는 코드로 그린 임시 픽셀 테두리 (3단계에서 그림으로 바꿈)

signal member_clicked(index: int)

const FIELD_W: float = 640.0
const FIELD_X: float = 0.0            # 싸움 화면이 시작하는 화면 x (FloorStage 날씨 좌표용)
const TOP_H: float = 18.0             # 위 띠 높이
const BOTTOM_H: float = 32.0          # 아래 띠 높이
const FIELD_SHIFT_Y: float = 16.0     # 바닥(258~344)이 아래 띠에 가리지 않게 카메라를 아래로 (그림이 16px 위로)
const PAD: float = 4.0
const SLOT_KEYS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]
const SLOT_W: float = 22.0            # 스킬 칸(아이콘) 한 변
const SLOT_GAP: float = 6.0          # 칸 테두리 그림(3px)이 겹치지 않게
const PORTRAIT_SIZE: float = 28.0     # 얼굴 (tools/prepare_portraits.py가 28×28로 자름)
const MEMBER_W: float = 54.0          # 아래 띠 오른쪽 파티원 한 칸
const ICON_DIR: String = "res://assets/ui/skills/"
const POTION_ICON: String = "res://assets/ui/potion.png"
const GOLD_ICON: String = "res://assets/ui/gold.png"
const PORTRAIT_DIR: String = "res://assets/ui/portraits/"
# 테두리·아이콘 그림 (2026-12-04 UI 3단계, tools/prepare_ui_frames.py). 없으면 예전처럼 색 사각형
const FRAME_DIR: String = "res://assets/ui/frames/"
const BAR_MARGIN: int = 6             # 띠 테두리 그림의 늘어나지 않는 가장자리 (리벳)
const SLOT_FRAME_PAD: float = 3.0     # 칸 테두리 그림이 칸 바깥으로 나오는 폭
const GOLD: Color = Color(0.85, 0.68, 0.3)
const DIM: Color = Color(0.62, 0.6, 0.68)
# 픽셀 테두리 색 (어두운 갈색·보라 바탕 + 금색 강조)
const FRAME_OUT: Color = Color(0.03, 0.02, 0.03)
const FRAME_WOOD: Color = Color(0.36, 0.24, 0.14)
const FRAME_LIGHT: Color = Color(0.62, 0.45, 0.24)
const FRAME_BG: Color = Color(0.11, 0.08, 0.1, 0.94)
const SLOT_BG: Color = Color(0.07, 0.05, 0.07)

var _party: Array[Player] = []
var _leader: Player
var _top: Control                    # 위 띠
var _bottom: Control                 # 아래 띠 (화면 아래 끝에 붙음)
var _root: Node                      # 그리기 도우미가 붙일 부모
# 조작 캐릭터
var _hp: Array[ColorRect] = []
var _mp: Array[ColorRect] = []
var _ult: Array[ColorRect] = []
var _guard: Array[ColorRect] = []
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
var _boss_hp: Array[ColorRect] = []
var _boss_groggy: Array[ColorRect] = []
var _boss_phase: Label
var _boss_frame: Control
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


## 띠 테두리: 나무 띠 그림을 늘려 그림 (NinePatch). 그림이 없으면 아래 _frame
func _bar_frame(pos: Vector2, frame_size: Vector2) -> Control:
	var tex: String = FRAME_DIR + "bar.png"
	if not ResourceLoader.exists(tex):
		_frame(pos, frame_size)
		return null
	var n: NinePatchRect = NinePatchRect.new()
	n.texture = load(tex)
	n.patch_margin_left = BAR_MARGIN
	n.patch_margin_right = BAR_MARGIN
	n.patch_margin_top = BAR_MARGIN
	n.patch_margin_bottom = BAR_MARGIN
	n.position = pos
	n.size = frame_size
	n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(n)
	return n


## 그림 아이콘 (12px). 그림이 없으면 null
func _hud_icon(name: String, pos: Vector2, icon_size: float = 12.0) -> TextureRect:
	var path: String = FRAME_DIR + name + ".png"
	if not ResourceLoader.exists(path):
		return null
	var t: TextureRect = _icon(pos, icon_size)
	t.texture = load(path)
	return t


## 픽셀 테두리 판: 바깥 검은 줄 · 나무색 2px · 안쪽 밝은 줄(위·왼쪽) · 바탕
func _frame(pos: Vector2, frame_size: Vector2, bg: Color = FRAME_BG) -> void:
	_rect(pos, frame_size, FRAME_OUT)
	_rect(pos + Vector2(1, 1), frame_size - Vector2(2, 2), FRAME_WOOD)
	_rect(pos + Vector2(1, 1), Vector2(frame_size.x - 2, 1), FRAME_LIGHT)
	_rect(pos + Vector2(3, 3), frame_size - Vector2(6, 6), FRAME_OUT)
	_rect(pos + Vector2(4, 4), frame_size - Vector2(8, 8), bg)


## 테두리 작은 칸 (얼굴·스킬 칸). border가 GOLD면 금테, 아니면 청동테 그림.
## 돌려주는 것: 테두리 (그림이면 TextureRect — 색 대신 modulate·set_slot_gold로 바꿈)
func _slot_box(pos: Vector2, box_size: Vector2, border: Color) -> Control:
	var tex: String = FRAME_DIR + ("slot_gold.png" if border == GOLD else "slot_bronze.png")
	var b: Control
	if ResourceLoader.exists(tex):
		var t: TextureRect = TextureRect.new()
		t.texture = load(tex)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.position = pos - Vector2(SLOT_FRAME_PAD, SLOT_FRAME_PAD)
		t.size = box_size + Vector2(SLOT_FRAME_PAD, SLOT_FRAME_PAD) * 2.0
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(t)
		b = t
	else:
		b = _rect(pos - Vector2(1, 1), box_size + Vector2(2, 2), border)
	_rect(pos, box_size, SLOT_BG)
	return b


## 칸 테두리를 금테/청동테로 (리더가 바뀔 때 파티 칸)
func _set_slot_gold(frame: Control, gold: bool) -> void:
	if frame is TextureRect:
		if frame.has_meta("gold") and bool(frame.get_meta("gold")) == gold:
			return   # 매 프레임 부르므로 바뀔 때만
		frame.set_meta("gold", gold)
		var tex: String = FRAME_DIR + ("slot_gold.png" if gold else "slot_bronze.png")
		(frame as TextureRect).texture = load(tex)
	elif frame is ColorRect:
		(frame as ColorRect).color = GOLD if gold else FRAME_LIGHT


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
	_center_label = _label(Vector2(FIELD_X, 140), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label.size.x = FIELD_W
	_sub_label = _label(Vector2(FIELD_X, 176), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_label.size.x = FIELD_W
	_skill_label = _label(Vector2(FIELD_X, 92), 16, HORIZONTAL_ALIGNMENT_CENTER)   # 20px (스킬을 쓴 게 잘 보이게)
	_skill_label.label_settings.outline_size = 4
	_skill_label.size.x = FIELD_W
	var mid: float = FIELD_X + FIELD_W / 2.0
	var y: float = TOP_H + 3.0
	_boss_frame = _bar_frame(Vector2(mid - 146.0, y + 9), Vector2(292, 20))
	_boss_name = _label(Vector2(mid - 150.0, y), 9, HORIZONTAL_ALIGNMENT_CENTER)
	_boss_name.size.x = 300
	_boss_hp = _bar(Vector2(mid - 140.0, y + 14), 280, 6, Color(0.8, 0.15, 0.25))
	_boss_groggy = _bar(Vector2(mid - 140.0, y + 23), 280, 2, Color(1.0, 0.9, 0.4))
	_boss_phase = _label(Vector2(mid + 144.0, y + 10), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_boss_skill = UiKit.ribbon("", 240.0, 11)
	_boss_skill.position = Vector2(mid - 120.0, y + 32)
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


## 위 띠: [층] 구역·웨이브 | 금화 | 출전 인원 | 빠름·자동 · 교체 대기
func _build_top() -> void:
	if _bar_frame(Vector2(0, -BAR_MARGIN), Vector2(FIELD_W, TOP_H + BAR_MARGIN)) == null:   # 위 테두리는 화면 밖으로
		_rect(Vector2.ZERO, Vector2(FIELD_W, TOP_H), FRAME_BG)
		_rect(Vector2(0, TOP_H - 2), Vector2(FIELD_W, 1), FRAME_WOOD)
		_rect(Vector2(0, TOP_H - 1), Vector2(FIELD_W, 1), FRAME_OUT)
	# 층 배지: 탑 아이콘 + 층 (금색)
	var tower: TextureRect = _hud_icon("icon_floor", Vector2(PAD + 2, 2))
	if tower != null:
		tower.modulate = Color(1.7, 1.7, 1.8)   # 어두운 돌탑이 남색 띠에 묻혀서 밝게
	var fx: float = PAD + (14.0 if tower != null else 0.0)
	_floor_label = _label(Vector2(fx, 1), 9, HORIZONTAL_ALIGNMENT_LEFT)
	_floor_label.label_settings.font_color = GOLD.lightened(0.3)
	# 구역·웨이브: 칼 아이콘
	var swords: TextureRect = _hud_icon("icon_wave", Vector2(PAD + 54, 2))
	_wave_label = _label(Vector2(PAD + 54 + (14.0 if swords != null else 0.0), 3), 7, HORIZONTAL_ALIGNMENT_LEFT)
	# 가운데: 금화 · 출전 인원
	var gold_icon: TextureRect = _icon(Vector2(232, 2), 13.0)
	gold_icon.texture = load(GOLD_ICON) if ResourceLoader.exists(GOLD_ICON) else null
	_gold_label = _label(Vector2(247, 3), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_gold_label.label_settings.font_color = GOLD.lightened(0.35)
	if _hud_icon("icon_party", Vector2(314, 2)) == null:
		_person_icon(Vector2(318, 4))
	_members_label = _label(Vector2(328, 3), 7, HORIZONTAL_ALIGNMENT_LEFT)
	# 오른쪽: 빠름·자동, 교체 대기
	_run_label = _label(Vector2(FIELD_W - PAD - 160, 3), 7, HORIZONTAL_ALIGNMENT_RIGHT)
	_run_label.size.x = 160
	_run_label.modulate = Color(0.6, 1.0, 0.7)
	_swap_label = _label(Vector2(FIELD_W - PAD - 260, 3), 7, HORIZONTAL_ALIGNMENT_RIGHT)
	_swap_label.size.x = 95
	_swap_label.modulate = DIM
	_swap_icon = _hud_icon("icon_swap", Vector2(FIELD_W - PAD - 165 + 2, 2))   # 교체 대기 글 바로 오른쪽
	if _swap_icon != null:
		_swap_icon.visible = false


## 사람 모양 작은 아이콘 (머리 + 몸, 픽셀)
func _person_icon(pos: Vector2) -> void:
	_rect(pos + Vector2(2, 0), Vector2(4, 4), Color(0.85, 0.85, 0.9))
	_rect(pos + Vector2(0, 5), Vector2(8, 5), Color(0.85, 0.85, 0.9))


## 아래 띠: 리더(얼굴·이름·막대) · 스킬 5칸 · 포션 · 상태 이상 | 파티 5명
func _build_bottom() -> void:
	_bar_frame(Vector2.ZERO, Vector2(FIELD_W, BOTTOM_H + BAR_MARGIN))   # 아래 테두리는 화면 밖으로
	var y: float = 4.0
	# 조작 캐릭터: 금색 테두리 얼굴 + 이름·HP·MP·필살기·가드
	_portrait_frame = _slot_box(Vector2(6, 2), Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE), GOLD)
	_portrait = _face(Vector2(6, 2))
	var x: float = 6.0 + PORTRAIT_SIZE + 6.0
	var w: float = 100.0
	_name_label = _label(Vector2(x, 1), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_name_label.size.x = w - 34.0   # 오른쪽은 HP 숫자 자리
	_name_label.clip_text = true
	_hp_text = _label(Vector2(x, 1), 6, HORIZONTAL_ALIGNMENT_RIGHT)
	_hp_text.size.x = w
	_hp = _bar(Vector2(x, y + 9), w, 4, Color(0.85, 0.2, 0.2))
	_mp = _bar(Vector2(x, y + 15), w, 2, Color(0.3, 0.5, 1.0))
	_ult = _bar(Vector2(x, y + 19), w, 2, Color(1.0, 0.8, 0.2))
	_guard = _bar(Vector2(x, y + 23), w / 2.0, 1, Color(0.7, 0.85, 1.0))
	# 스킬 칸: 아이콘 위에 쿨타임 덮개, 왼쪽 아래에 작은 키 글자
	x += w + 6.0
	for i: int in SLOT_KEYS.size():
		var sx: float = x + i * (SLOT_W + SLOT_GAP)
		var bg: Control = _slot_box(Vector2(sx, y), Vector2(SLOT_W, SLOT_W), FRAME_LIGHT if i < 4 else GOLD)
		var icon: TextureRect = _icon(Vector2(sx, y))
		var cover: ColorRect = _rect(Vector2(sx, y), Vector2(SLOT_W, SLOT_W), Color(0, 0, 0, 0.6))
		var key: Label = _key_label(Vector2(sx, y))
		key.text = _key_name(SLOT_KEYS[i])
		_slots.append([bg, cover, key, icon])
	x += SLOT_KEYS.size() * (SLOT_W + SLOT_GAP) + 4.0
	# 포션: 아이콘 + 왼쪽 아래 키 + 오른쪽 개수
	_slot_box(Vector2(x, y), Vector2(SLOT_W, SLOT_W), FRAME_LIGHT)
	_potion_icon = _icon(Vector2(x, y))
	if ResourceLoader.exists(POTION_ICON):
		_potion_icon.texture = load(POTION_ICON)
	_potion_key = _key_label(Vector2(x, y))
	_potion_label = _label(Vector2(x + SLOT_W + 2, y + 7), 7, HORIZONTAL_ALIGNMENT_LEFT)
	# 상태 이상 (화상 2 · 독 1 …): 포션 오른쪽, 파티 칸 앞까지
	var party_x: float = FIELD_W - 6.0 - MEMBER_W * 5.0
	_status_label = _label(Vector2(x + SLOT_W + 22, y + 7), 6, HORIZONTAL_ALIGNMENT_LEFT)
	_status_label.size.x = party_x - (x + SLOT_W + 22) - 4.0
	_status_label.clip_text = true
	_status_label.modulate = Color(1.0, 0.7, 0.5)
	_rect(Vector2(party_x - 4.0, 4), Vector2(1, BOTTOM_H - 8), FRAME_WOOD)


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


func _icon(pos: Vector2, icon_size: float = SLOT_W) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.position = pos
	t.size = Vector2(icon_size, icon_size)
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
	_warm_textures(members)
	_root = _bottom
	var party_x: float = FIELD_W - 6.0 - MEMBER_W * 5.0
	for i: int in members.size():
		var x: float = party_x + i * MEMBER_W
		var frame: Control = _slot_box(Vector2(x, 2), Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE), FRAME_LIGHT)
		var face: TextureRect = _face(Vector2(x, 2))
		var path: String = PORTRAIT_DIR + members[i].char_id + ".png"
		face.texture = load(path) if ResourceLoader.exists(path) else null
		var bx: float = x + PORTRAIT_SIZE + 5.0
		var bw: float = MEMBER_W - PORTRAIT_SIZE - 9.0
		var row_l: Label = _label(Vector2(bx, 2), 6, HORIZONTAL_ALIGNMENT_LEFT)
		row_l.text = tr("ROW_%d" % members[i].row)
		row_l.modulate = DIM
		var hp: Array[ColorRect] = _bar(Vector2(bx, 17), bw, 4, Color(0.85, 0.25, 0.25))
		var mp: Array[ColorRect] = _bar(Vector2(bx, 24), bw, 2, Color(0.3, 0.5, 1.0))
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
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


func _warm_textures(members: Array[Player]) -> void:
	for m: Player in members:
		for k: String in SLOT_KEYS:
			if m.skills.has(k):
				_tex(ICON_DIR + String(m.skills[k].get("id", "")) + ".png")
		_tex(PORTRAIT_DIR + m.char_id + ".png")
		_tex("res://assets/ui/keyart/%s.png" % m.class_id)


func set_leader(p: Player) -> void:
	_leader = p
	if _aff_star == null and _portrait != null:
		_root = _bottom
		_aff_star = _star_mark(Vector2(-2, -12))
		_root = self
	if _aff_star != null:
		_aff_star.visible = p != null and p.affinity_active
	if p != null:
		for i: int in SLOT_KEYS.size():
			var path: String = ICON_DIR + String(p.skills[SLOT_KEYS[i]].get("id", "")) + ".png" if p.skills.has(SLOT_KEYS[i]) else ""
			(_slots[i][3] as TextureRect).texture = _tex(path)
		_name_label.text = "%s Lv%d" % [Collection.char_name(p.char_id), p.level]
		var face: String = PORTRAIT_DIR + p.char_id + ".png"   # 하위 캐릭터(견습 검사 등)도 자기 얼굴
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
	(_boss_hp[1] as ColorRect).color = Color(1.0, 0.45, 0.1) if on else Color(0.8, 0.15, 0.25)


func set_boss(b: Boss, boss_name: String) -> void:
	_boss = b
	if b == null or not b.raging:
		set_boss_rage(false)
	var on: bool = b != null
	_boss_name.text = boss_name
	for c: CanvasItem in [_boss_name, _boss_phase, _boss_hp[0], _boss_hp[1], _boss_groggy[0], _boss_groggy[1]]:
		c.visible = on
	if _boss_frame != null:
		_boss_frame.visible = on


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
	_cut_art.texture = _tex(art) if _tex(art) != null else _tex(face)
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
		if _portrait_frame is ColorRect:
			(_portrait_frame as ColorRect).color = GOLD.lerp(Color(1, 1, 0.85), _portrait_flash / 0.25)
		else:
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
		_set_slot_gold(r[0] as Control, m == _leader)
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
