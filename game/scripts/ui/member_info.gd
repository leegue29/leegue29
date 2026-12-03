class_name MemberInfo
extends CanvasLayer
## 전투 중 직업 정보·장비 창 (2026-12-03 사용자 요청 '전투 화면 UI 2단계').
## 아래 띠의 직업 아이콘을 누르거나(마우스) 일시정지 메뉴 '파티 정보'(키보드·패드)로 엶. 여는 동안 게임을 멈춤.
## 보여 주는 것: 얼굴·이름·등급·레벨·줄·성향, 지금 HP·MP, 능력치, 스킬 5칸, 장비 3칸(이름·등급·강화·옵션).
## 좌우(방향키·LB/RB·◀ ▶ 버튼)로 다른 동료, Esc·취소·닫기 버튼으로 닫음. 리더 교체는 그대로 Tab.

signal closed

const W: float = 440.0
const H: float = 268.0
const SLOT_KEYS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]

var party: Array[Player] = []
var index: int = 0
var _root: Control
var _body: Control
var _was_paused: bool = false


## members: 출전 파티, start: 처음 보여 줄 동료 번호
func setup(members: Array[Player], start: int) -> void:
	party = members
	index = clampi(start, 0, maxi(0, members.size() - 1))


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	get_tree().paused = true
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			close())   # 창 바깥을 누르면 닫음
	_root.add_child(dim)
	_body = Control.new()
	_root.add_child(_body)
	_fit()
	get_viewport().size_changed.connect(_fit)
	_build()
	AudioBus.sfx("pause")


## 화면 가운데 (16:10이면 늘어난 화면 가운데)
func _fit() -> void:
	var vis: Vector2 = get_viewport().get_visible_rect().size
	_body.position = ((Vector2(maxf(vis.x, 640.0), maxf(vis.y, 360.0)) - Vector2(W, H)) / 2.0).round()


## 픽셀 테두리 판 (Hud와 같은 색)
func _frame(parent: Control, pos: Vector2, frame_size: Vector2) -> void:
	for spec: Array in [[Vector2.ZERO, frame_size, Hud.FRAME_OUT],
			[Vector2(1, 1), frame_size - Vector2(2, 2), Hud.FRAME_WOOD],
			[Vector2(1, 1), Vector2(frame_size.x - 2, 1), Hud.FRAME_LIGHT],
			[Vector2(3, 3), frame_size - Vector2(6, 6), Hud.FRAME_OUT],
			[Vector2(4, 4), frame_size - Vector2(8, 8), Color(0.11, 0.08, 0.1, 0.98)]]:
		var r: ColorRect = ColorRect.new()
		r.position = pos + spec[0]
		r.size = spec[1]
		r.color = spec[2]
		r.mouse_filter = Control.MOUSE_FILTER_STOP if spec[1] == frame_size else Control.MOUSE_FILTER_IGNORE
		parent.add_child(r)


func _build() -> void:
	UiKit.clear(_body)
	_frame(_body, Vector2.ZERO, Vector2(W, H))
	if party.is_empty():
		return
	var p: Player = party[index]
	# 위: 제목 + 동료 고르는 얼굴 줄
	var title: Label = UiKit.label(tr("INFO_TITLE"), 10, UiKit.FOCUS)
	title.position = Vector2(12, 7)
	_body.add_child(title)
	for i: int in party.size():
		var b: Button = Button.new()
		b.flat = true
		b.position = Vector2(W - 12 - (party.size() - i) * 30, 6)
		b.custom_minimum_size = Vector2(28, 28)
		b.size = Vector2(28, 28)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_show.bind(i))
		var edge: ColorRect = ColorRect.new()
		edge.size = Vector2(28, 28)
		edge.color = Hud.GOLD if i == index else Hud.FRAME_WOOD
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(edge)
		var face: TextureRect = TextureRect.new()
		var path: String = Hud.PORTRAIT_DIR + party[i].char_id + ".png"
		face.texture = load(path) if ResourceLoader.exists(path) else null
		face.position = Vector2(1, 1)
		face.size = Vector2(26, 26)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.modulate = Color(0.4, 0.4, 0.4) if party[i].is_dead else Color.WHITE
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(face)
		_body.add_child(b)
	# 왼쪽: 키아트(없으면 캐릭터 그림)
	var art: TextureRect = TextureRect.new()
	var art_path: String = "res://assets/ui/keyart/%s.png" % p.class_id
	if ResourceLoader.exists(art_path) and not p.is_sub:
		art.texture = load(art_path)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		art.texture = UiKit.char_icon(p.char_id, 96).texture
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = Vector2(12, 40)
	art.size = Vector2(120, 168)
	art.clip_contents = true
	art.modulate = Color(0.5, 0.5, 0.5) if p.is_dead else Color.WHITE
	_body.add_child(art)
	var edge_l: ColorRect = ColorRect.new()
	edge_l.position = Vector2(12, 207)
	edge_l.size = Vector2(120, 1)
	edge_l.color = Grades.color(p.grade)
	_body.add_child(edge_l)
	var nav: HBoxContainer = UiKit.hbox(4)
	nav.position = Vector2(12, 214)
	_body.add_child(nav)
	nav.add_child(UiKit.button("◀", _step.bind(-1), Vector2(28, 18)))
	var who: Label = UiKit.label("%d / %d" % [index + 1, party.size()], 8, UiKit.DIM)
	who.custom_minimum_size.x = 56
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(who)
	nav.add_child(UiKit.button("▶", _step.bind(1), Vector2(28, 18)))
	var close_b: Button = UiKit.button(tr("INFO_CLOSE"), close, Vector2(120, 18))
	close_b.position = Vector2(12, 238)
	_body.add_child(close_b)
	close_b.grab_focus.call_deferred()
	# 오른쪽: 이름·등급·레벨·줄·성향 / HP·MP / 능력치 / 스킬 / 장비
	var v: VBoxContainer = UiKit.vbox(2)
	v.position = Vector2(142, 40)
	v.custom_minimum_size = Vector2(W - 154, 0)
	_body.add_child(v)
	var head: HBoxContainer = UiKit.hbox(8)
	v.add_child(head)
	head.add_child(UiKit.label(Collection.char_name(p.char_id), 11))
	head.add_child(UiKit.grade_badge(p.grade, false))
	head.add_child(UiKit.label("Lv%d" % p.level, 9, UiKit.FOCUS))
	v.add_child(UiKit.label("%s · %s" % [tr("ROW_ROLE_%d" % p.row), tr("STANCE_" + p.stance.to_upper())], 7, UiKit.DIM))
	v.add_child(UiKit.label(tr("INFO_NOW") % [p.hp, p.max_hp, roundi(p.mp), p.max_mp], 8,
			Color(1, 0.5, 0.5) if p.is_dead else UiKit.TEXT))
	var s: Dictionary = p.stats
	v.add_child(UiKit.label(tr("CHAR_STATS") % [p.max_hp, p.max_mp, roundi(float(s.get("phys_attack", 0))),
			roundi(float(s.get("magic_attack", 0))), roundi(p.defense), float(s.get("crit_rate", 0.0)) * 100.0], 7))
	_section(v, tr("INFO_SKILLS"))
	var skills: HBoxContainer = UiKit.hbox(6)
	v.add_child(skills)
	for slot: String in SLOT_KEYS:
		var col: VBoxContainer = UiKit.vbox(1)
		col.custom_minimum_size.x = 52
		skills.add_child(col)
		var icon: TextureRect = TextureRect.new()
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var sid: String = String(p.skills[slot].get("id", "")) if p.skills.has(slot) else ""
		var ipath: String = Hud.ICON_DIR + sid + ".png"
		icon.texture = load(ipath) if sid != "" and ResourceLoader.exists(ipath) else null
		col.add_child(icon)
		var name_l: Label = UiKit.label(tr("SKILL_" + sid.to_upper()) if sid != "" else tr("SLOT_EMPTY"), 6,
				Hud.GOLD if slot == "ultimate" else UiKit.TEXT)
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_l.custom_minimum_size.x = 52
		col.add_child(name_l)
		col.add_child(UiKit.label(Hud.key_name(slot), 6, UiKit.DIM))
	_section(v, tr("INFO_EQUIP"))
	for slot: String in Collection.SLOTS:
		var it: Dictionary = Collection.equipped(p.member_uid, slot) if p.member_uid > 0 else {}
		var text: String = tr("SLOT_" + slot.to_upper()) + ": " + (tr("SLOT_EMPTY") if it.is_empty() else
				"%s  %s  +%d" % [Collection.item_name(it), Grades.label_of(it, true), int(it.get("enh", 0))])
		v.add_child(UiKit.label(text, 7, UiKit.DIM if it.is_empty() else Grades.color(String(it["grade"]))))
		if not it.is_empty() and EquipOptions.line(it) != "":
			var ol: Label = UiKit.label(EquipOptions.line(it), 6, UiKit.DIM)
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ol.custom_minimum_size.x = W - 160
			v.add_child(ol)
	var hint: Label = UiKit.label(tr("INFO_HINT") % [Hud.key_name("pause"), Hud.key_name("swap_next")], 6, UiKit.DIM)
	hint.position = Vector2(142, H - 16)
	_body.add_child(hint)


func _section(v: VBoxContainer, text: String) -> void:
	var l: Label = UiKit.label(text, 7, Hud.FRAME_LIGHT.lightened(0.3))
	v.add_child(l)


func _show(i: int) -> void:
	index = i
	AudioBus.sfx("ui_select")
	_build()


func _step(d: int) -> void:
	if party.is_empty():
		return
	_show(posmod(index + d, party.size()))


func close() -> void:
	AudioBus.sfx("ui_back")
	get_tree().paused = _was_paused
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("move_left") or event.is_action_pressed("swap_prev"):
		get_viewport().set_input_as_handled()
		_step(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right") or event.is_action_pressed("swap_next"):
		get_viewport().set_input_as_handled()
		_step(1)
	elif UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
