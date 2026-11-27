class_name Hud
extends CanvasLayer
## 화면 고정 UI. 글은 모두 번역 키로 씀 (localization/translations.csv).
## - 왼쪽 위: 조작 중인 캐릭터 얼굴(프로필) + 이름, 그 아래 리더 HP·MP·필살기 게이지·가드 게이지, 스킬 칸 4개 + 필살기 칸 (쿨타임 표시)
## - 오른쪽 위: 파티 5명 HP, 리더 교체 쿨타임
## - 웨이브 표시, GO →, 스킬 이름, 결과 문구
## - 위쪽 가운데: 보스 이름·HP·페이즈·그로기 게이지 / 층 제목·이벤트 배너 / 아래쪽: 튜토리얼 힌트

const SLOT_KEYS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]
const SLOT_W: float = 22.0   # 스킬 칸(아이콘) 한 변
const PORTRAIT_SIZE: float = 28.0   # 프로필 얼굴 (tools/prepare_portraits.py가 28×28로 자름)
const TOP: float = 34.0             # 프로필 아래로 내려간 리더 게이지들의 시작 y
const SLOT_Y: float = TOP + 38.0
const PORTRAIT_DIR: String = "res://assets/ui/portraits/"
const ICON_DIR: String = "res://assets/ui/skills/"
const POTION_ICON: String = "res://assets/ui/potion.png"

var _party: Array[Player] = []
var _leader: Player
var _hp: Array[ColorRect] = []
var _mp: Array[ColorRect] = []
var _ult: Array[ColorRect] = []
var _guard: Array[ColorRect] = []
var _name_label: Label
var _portrait: TextureRect
var _portrait_frame: ColorRect
var _portrait_flash: float = 0.0
var _hp_text: Label
var _slots: Array = []           # [배경, 쿨타임 덮개, 키 글자, 아이콘]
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
var _boss: Boss
var _boss_name: Label
var _boss_hp: Array[ColorRect] = []
var _boss_groggy: Array[ColorRect] = []
var _boss_phase: Label
var _floor_label: Label
var _banner: Label
var _banner_time: float = 0.0
var _hint: Label
var _hint_time: float = 0.0
var _run_label: Label
var _potion_label: Label        # 개수 (×3)
var _potion_key: Label
var _potion_icon: TextureRect


func _ready() -> void:
	layer = 10
	# 프로필: 금색 테두리 + 어두운 바탕 + 얼굴. 누가 조작 중인지 바로 보이게 (2026-11-27 요청 ④)
	_portrait_frame = _rect(Vector2(9, 3), Vector2(PORTRAIT_SIZE + 2, PORTRAIT_SIZE + 2), Color(0.85, 0.68, 0.3))
	_rect(Vector2(10, 4), Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE), Color(0.1, 0.08, 0.14))
	_portrait = TextureRect.new()
	_portrait.position = Vector2(10, 4)
	_portrait.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP
	add_child(_portrait)
	_name_label = _label(Vector2(44, 12), 9, HORIZONTAL_ALIGNMENT_LEFT)
	_hp = _bar(Vector2(10, TOP + 16 - 12), 120, 5, Color(0.85, 0.2, 0.2))
	_hp_text = _label(Vector2(134, TOP), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_mp = _bar(Vector2(10, TOP + 23 - 12), 120, 3, Color(0.3, 0.5, 1.0))
	_ult = _bar(Vector2(10, TOP + 28 - 12), 120, 3, Color(1.0, 0.8, 0.2))
	_guard = _bar(Vector2(10, TOP + 33 - 12), 60, 2, Color(0.7, 0.85, 1.0))
	# 스킬 칸: 아이콘 위에 쿨타임 덮개, 왼쪽 아래에 작은 키 글자
	for i: int in SLOT_KEYS.size():
		var x: float = 10.0 + i * (SLOT_W + 3.0)
		var bg: ColorRect = _rect(Vector2(x - 1, SLOT_Y - 1), Vector2(SLOT_W + 2, SLOT_W + 2), Color(0.1, 0.08, 0.12, 0.85))
		var icon: TextureRect = _icon(Vector2(x, SLOT_Y))
		var cover: ColorRect = _rect(Vector2(x, SLOT_Y), Vector2(SLOT_W, SLOT_W), Color(0, 0, 0, 0.6))
		var key: Label = _key_label(Vector2(x, SLOT_Y))
		key.text = _key_name(SLOT_KEYS[i])
		_slots.append([bg, cover, key, icon])
	# 포션: 아이콘 + 왼쪽 아래 키 + 오른쪽 아래 개수
	var px: float = 10.0 + SLOT_KEYS.size() * (SLOT_W + 3.0) + 4.0
	_potion_icon = _icon(Vector2(px, SLOT_Y))
	if ResourceLoader.exists(POTION_ICON):
		_potion_icon.texture = load(POTION_ICON)
	_potion_key = _key_label(Vector2(px, SLOT_Y))
	_potion_label = _label(Vector2(px + SLOT_W - 1, SLOT_Y + SLOT_W - 13), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_wave_label = _label(Vector2(10, SLOT_Y + 26), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_swap_label = _label(Vector2(560, 4), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label = _label(Vector2(540, 160), 20, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label.text = tr("UI_GO")
	_go_label.visible = false
	_center_label = _label(Vector2(0, 140), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label.size.x = 640
	_sub_label = _label(Vector2(0, 176), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_label.size.x = 640
	_skill_label = _label(Vector2(0, 92), 16, HORIZONTAL_ALIGNMENT_CENTER)   # 20px (스킬을 쓴 게 잘 보이게)
	_skill_label.label_settings.outline_size = 4
	_skill_label.size.x = 640
	_floor_label = _label(Vector2(10, SLOT_Y + 39), 7, HORIZONTAL_ALIGNMENT_LEFT)
	_boss_name = _label(Vector2(170, 4), 9, HORIZONTAL_ALIGNMENT_CENTER)
	_boss_name.size.x = 300
	_boss_hp = _bar(Vector2(180, 18), 280, 6, Color(0.8, 0.15, 0.25))
	_boss_groggy = _bar(Vector2(180, 27), 280, 2, Color(1.0, 0.9, 0.4))
	_boss_phase = _label(Vector2(464, 14), 7, HORIZONTAL_ALIGNMENT_LEFT)
	set_boss(null, "")
	_banner = _label(Vector2(0, 112), 14, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.size.x = 640
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_run_label = _label(Vector2(540, 84), 8, HORIZONTAL_ALIGNMENT_LEFT)
	_hint = _label(Vector2(0, 330), 9, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.size.x = 640
	GameState.input_device_changed.connect(_on_device_changed)


## Input Map에 등록된 첫 키보드 키 이름 (키를 바꾸면 화면 글자도 따라 바뀜)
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


func _icon(pos: Vector2) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.position = pos
	t.size = Vector2(SLOT_W, SLOT_W)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # 아이콘은 크게 그려 줄인 것이라 부드럽게
	add_child(t)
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
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(font_size)
	s.outline_size = 3
	s.outline_color = Color(0, 0, 0)
	l.label_settings = s
	add_child(l)
	return l


func bind_party(members: Array[Player]) -> void:
	_party = members
	for i: int in members.size():
		var y: float = 18.0 + i * 13.0   # 10px 글꼴 줄 높이
		var name_l: Label = _label(Vector2(524, y - 6), 7, HORIZONTAL_ALIGNMENT_LEFT)
		name_l.text = Collection.char_name(members[i].char_id)
		name_l.size.x = 62.0   # 긴 이름(영어 등)이 체력 막대를 덮지 않게 자름
		name_l.clip_text = true
		var bar: Array[ColorRect] = _bar(Vector2(588, y), 44, 3, Color(0.85, 0.25, 0.25))
		var mark: Label = _label(Vector2(514, y - 6), 7, HORIZONTAL_ALIGNMENT_LEFT)
		mark.text = "▶"
		_party_rows.append([name_l, bar, mark])


func set_leader(p: Player) -> void:
	_leader = p
	if p != null:
		for i: int in SLOT_KEYS.size():
			var path: String = ICON_DIR + String(p.skills[SLOT_KEYS[i]].get("id", "")) + ".png" if p.skills.has(SLOT_KEYS[i]) else ""
			(_slots[i][3] as TextureRect).texture = load(path) if path != "" and ResourceLoader.exists(path) else null
		_name_label.text = "%s  Lv%d" % [Collection.char_name(p.char_id), p.level]
		var face: String = PORTRAIT_DIR + p.char_id + ".png"   # 하위 캐릭터(견습 검사 등)도 자기 얼굴
		_portrait.texture = load(face) if ResourceLoader.exists(face) else null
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


func show_go(on: bool) -> void:
	_go_label.visible = on
	_go_time = 0.0


func show_center(key: String, sub_key: String = "", args: Array = []) -> void:
	_center_label.text = (tr(key) % args if not args.is_empty() else tr(key)) if key != "" else ""
	_sub_label.text = tr(sub_key) if sub_key != "" else ""


## 오른쪽 위: 빠름(×2)·자동 전투 표시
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
func popup_skill(text: String, tint: Color = Color(1, 1, 1)) -> void:
	_skill_label.text = text
	_skill_label.modulate = tint
	_skill_time = 1.0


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
	if _skill_time > 0.0:
		_skill_time -= delta
		_skill_label.modulate.a = clampf(_skill_time * 2.0, 0.0, 1.0)
	if _portrait_flash > 0.0:
		_portrait_flash = maxf(0.0, _portrait_flash - delta)
		_portrait_frame.color = Color(0.85, 0.68, 0.3).lerp(Color(1, 1, 0.85), _portrait_flash / 0.25)
	if _leader != null:
		var p: Player = _leader
		_portrait.modulate = Color(0.45, 0.45, 0.45) if p.is_dead else Color.WHITE
		_set_bar(_hp, float(p.hp) / float(p.max_hp))
		_hp_text.text = "%d / %d" % [p.hp, p.max_hp]
		_set_bar(_mp, p.mp / float(p.max_mp))
		_set_bar(_ult, p.ult / 100.0)
		_set_bar(_guard, p.guard_gauge / 100.0)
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
		_set_bar(_party_rows[i][1], float(m.hp) / float(m.max_hp))
		(_party_rows[i][2] as Label).visible = m == _leader
		(_party_rows[i][0] as Label).modulate = Color(0.5, 0.5, 0.5) if m.is_dead else Color.WHITE
