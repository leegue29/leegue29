class_name ClassPicker
extends Control
## 새로 시작할 때 직업 고르기 (기획서 2-5): 왼쪽 직업 목록 → 가운데 3D 캐릭터 → 오른쪽 능력치·스킬 설명.
## 가운데 그림은 있는 것 중 앞의 것을 씀: 회전 영상(assets/video/class_<직업>.ogv, 반복 재생)
## → 3D 그림(assets/ui/class3d/<직업>.png) → 키아트(assets/ui/keyart/<직업>.png).
## 목록에서 포커스가 옮겨지면 오른쪽이 바뀌고, 누르면 그 직업으로 시작.
## 체험판(Demo.picks_advance, 2026-12-10): 목록이 전직 12갈래가 되고, 누르면 그 갈래로 전직한 직업 캐릭터로 시작 (picked_advance).

signal picked(class_id: String)
signal picked_advance(class_id: String, advance_id: String)

const STATS: Array[String] = ["str", "dex", "int", "wis", "con"]
const DIFF_COLORS: Array[Color] = [Color(0.55, 1.0, 0.6), Color(1.0, 0.85, 0.35), Color(1.0, 0.5, 0.45)]
const ART_POS: Vector2 = Vector2(136, 34)
const ART_SIZE: Vector2 = Vector2(192, 288)

var _art: TextureRect
var _video: VideoStreamPlayer
var _detail: VBoxContainer
var _stat_max: int = 1
var _time: float = 0.0
var _shown: String = ""
var _adv_mode: bool = false   # 체험판: 전직 갈래 고르기


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_adv_mode = Demo.picks_advance()
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 1.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	for row: Dictionary in DataDB.get_table("class_base_stats"):
		for s: String in STATS:
			_stat_max = maxi(_stat_max, int(row[s]))
	var head: Label = UiKit.label(tr("DEMO_PICK_ADVANCE" if _adv_mode else "TITLE_PICK_CLASS"), 10, UiKit.FOCUS)
	head.position = Vector2(8, 10)
	add_child(head)
	# 키아트 액자: 테두리 + 그림 (살짝 위아래로 떠 있음)
	var frame: ColorRect = ColorRect.new()
	frame.color = Color(0.85, 0.7, 0.35)
	frame.position = ART_POS - Vector2(2, 2)
	frame.size = ART_SIZE + Vector2(4, 4)
	add_child(frame)
	var clip: Control = Control.new()
	clip.clip_contents = true
	clip.position = ART_POS
	clip.size = ART_SIZE
	add_child(clip)
	_art = TextureRect.new()
	_art.size = ART_SIZE + Vector2(0, 6)
	_art.position = Vector2(0, -3)
	clip.add_child(_art)
	_video = VideoStreamPlayer.new()
	_video.size = ART_SIZE
	_video.expand = true
	_video.loop = true
	_video.volume_db = -80.0
	_video.visible = false
	clip.add_child(_video)
	_detail = UiKit.vbox(1)
	_detail.position = Vector2(342, 28)
	_detail.custom_minimum_size = Vector2(290, 0)
	add_child(_detail)
	var list: VBoxContainer = UiKit.vbox(2 if _adv_mode else 4)
	list.position = Vector2(8, 34)
	add_child(list)
	var first: Button = null
	if _adv_mode:
		first = _advance_list(list)
	for c: String in (Collection.class_ids() if not _adv_mode else []):
		var b: Button = UiKit.button("", picked.emit.bind(c), Vector2(120, 40))
		var row: HBoxContainer = UiKit.hbox(4)
		row.position = Vector2(2, 2)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon: TextureRect = UiKit.char_icon(c, 36)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var name_l: Label = UiKit.label(Collection.char_name(c), 10)
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_l)
		b.add_child(row)
		b.focus_entered.connect(_show.bind(c))
		b.mouse_entered.connect(b.grab_focus)
		list.add_child(b)
		if first == null:
			first = b
	var hint: Label = UiKit.label(tr("DEMO_ADVANCE_HINT" if _adv_mode else "CLASS_START_HINT"), 7, UiKit.DIM)
	hint.position = Vector2(8, 340)
	add_child(hint)
	first.grab_focus.call_deferred()


## 체험판 목록: 직업마다 갈래 2개 (직업 얼굴 + 갈래 문장 + 이름). 돌려줌: 첫 버튼
func _advance_list(list: VBoxContainer) -> Button:
	var first: Button = null
	for c: String in Collection.class_ids():
		for row: Dictionary in DataDB.get_advances_for_class(c):
			var adv_id: String = String(row["id"])
			var b: Button = UiKit.button("", picked_advance.emit.bind(c, adv_id), Vector2(120, 22))
			var line: HBoxContainer = UiKit.hbox(3)
			line.position = Vector2(2, 1)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var icon: TextureRect = UiKit.char_icon(c, 20)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(icon)
			var em: BranchEmblem = BranchEmblem.make(adv_id, 8.0)
			em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(em)
			var name_l: Label = UiKit.label(tr("ADV_" + adv_id.to_upper()), 8)
			name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(name_l)
			b.add_child(line)
			b.focus_entered.connect(_show_advance.bind(c, row))
			b.mouse_entered.connect(b.grab_focus)
			list.add_child(b)
			if first == null:
				first = b
	return first


## 체험판 오른쪽 설명: 갈래 키아트 + 갈래 설명 (AdvanceInfo) + '○○에서 전직'
func _show_advance(c: String, row: Dictionary) -> void:
	var adv_id: String = String(row["id"])
	if adv_id == _shown:
		return
	_shown = adv_id
	_video.stop()
	_video.visible = false
	_art.visible = true
	var art: String = "res://assets/ui/keyart/%s.png" % adv_id
	_art.texture = load(art if ResourceLoader.exists(art) else "res://assets/ui/keyart/%s.png" % c)
	_art.modulate.a = 0.0
	create_tween().tween_property(_art, "modulate:a", 1.0, 0.15)
	UiKit.clear(_detail)
	AdvanceInfo.add_lines(_detail, row, 16)
	_detail.add_child(UiKit.label(tr("DEMO_ADVANCE_FROM") % Collection.char_name(c), 7, UiKit.DIM))
	UiKit.wrap_labels(_detail, 290)


func _process(delta: float) -> void:
	_time += delta
	_art.position.y = roundf(-3.0 + sin(_time * 1.6) * 3.0)   # 픽셀 단위로 떠 있는 움직임


## 오른쪽 설명 다시 그리기
func _show(c: String) -> void:
	if c == _shown:
		return
	_shown = c
	var video: String = "res://assets/video/class_%s.ogv" % c
	var still: String = "res://assets/ui/class3d/%s.png" % c
	_video.stop()
	_video.visible = ResourceLoader.exists(video)
	_art.visible = not _video.visible
	var shown: CanvasItem = _art
	if _video.visible:
		_video.stream = load(video)
		_video.play()
		shown = _video
	else:
		_art.texture = load(still if ResourceLoader.exists(still) else "res://assets/ui/keyart/%s.png" % c)
	shown.modulate.a = 0.0
	create_tween().tween_property(shown, "modulate:a", 1.0, 0.15)
	UiKit.clear(_detail)
	var row: Dictionary = DataDB.get_row("class_base_stats", "class", c)
	_detail.add_child(UiKit.label(Collection.char_name(c), 20, UiKit.FOCUS))
	var diff: int = _difficulty_index(String(row["difficulty"]))
	var mains: PackedStringArray = []
	for s: String in String(row["main_stat"]).split("|"):
		mains.append(tr("STAT_" + s.to_upper()))
	var info: Label = UiKit.label(tr("CLASS_INFO_LINE") % [tr("DIFF_%d" % diff) if diff >= 0 else "-",
			" · ".join(mains), tr("ARMOR_" + String(row["armor"]).to_upper())], 7,
			DIFF_COLORS[diff] if diff >= 0 else UiKit.TEXT)
	_detail.add_child(info)
	# 2026-12-06 전투 거리(근·중·원거리)와 직업 고유 역할 (tuning combat_range.class_band)
	var band: String = String(DataDB.get_tuning().get("combat_range", {}).get("class_band", {}).get(c, "melee"))
	var role: Label = UiKit.label(tr("CLASS_ROLE_LINE") % [tr("BAND_" + band.to_upper()), tr("CLASS_ROLE_" + c.to_upper())], 7, Color(0.75, 0.9, 1.0))
	_detail.add_child(role)
	# 능력치 막대 2열 (주 능력치는 금색)
	var main_ids: PackedStringArray = String(row["main_stat"]).split("|")
	var grid: GridContainer = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 0)
	for s: String in STATS:
		var is_main: bool = main_ids.has(s)
		var col: Color = UiKit.FOCUS if is_main else UiKit.TEXT
		var name_l: Label = UiKit.label(tr("STAT_" + s.to_upper()), 7, col)
		name_l.custom_minimum_size.x = 34
		grid.add_child(name_l)
		var bar: Control = UiKit.bar(float(row[s]) / float(_stat_max), 70,
				Color(1.0, 0.8, 0.3) if is_main else Color(0.45, 0.7, 1.0))
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(bar)
		var v: Label = UiKit.label(str(int(row[s])), 7, col)
		v.custom_minimum_size.x = 22
		grid.add_child(v)
	_detail.add_child(grid)
	# 스킬: 열리는 레벨 순서
	_detail.add_child(UiKit.label(tr("CLASS_SKILLS"), 7, UiKit.FOCUS))
	var skills: Array[Dictionary] = []
	for s: Dictionary in DataDB.get_table("skills"):
		if s["class"] == c:
			skills.append(s)
	skills.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["unlock_level"]) < int(b["unlock_level"]))
	for s: Dictionary in skills:
		var sid: String = String(s["id"]).to_upper()
		var slot: String = String(s["slot"])
		var tag: String = "Lv%d" % int(s["unlock_level"])
		var desc_key: String = "SKILL_DESC_" + sid
		var col: Color = UiKit.TEXT
		if slot == "ultimate":
			tag += " " + tr("ACTION_ULTIMATE")
			col = Color(1.0, 0.6, 0.35)
		elif slot == "passive":
			tag += " " + tr("CLASS_TAG_PASSIVE")
			desc_key = "PASSIVE_DESC_" + sid
			col = Color(0.6, 1.0, 0.7)
		_detail.add_child(UiKit.label("%s  %s" % [tag, tr("SKILL_" + sid)], 7, col))
		var d: Label = UiKit.label("    " + tr(desc_key), 7, UiKit.DIM)
		d.custom_minimum_size.x = 290
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(d)


## 데이터의 직업 난이도(한국어 원본 값)를 게임 난이도 번호로: ko 번역의 DIFF_n과 맞춰 봄 (코드에 한글을 쓰지 않으려고)
func _difficulty_index(value: String) -> int:
	var ko: Translation = TranslationServer.get_translation_object("ko")
	if ko == null:
		return -1
	for d: int in 3:
		if String(ko.get_message("DIFF_%d" % d)) == value:
			return d
	return -1
