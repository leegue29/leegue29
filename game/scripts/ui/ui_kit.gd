class_name UiKit
extends RefCounted
## 메뉴 화면 공통 부품 (640x360 픽셀 화면용). 글은 모두 번역 키를 tr()로 바꿔서 넘김.
## 키보드·컨트롤러: 방향키로 이동, Enter·A(약공격)로 고르기, Esc·F(회피)로 뒤로.

const BG: Color = Color(0.07, 0.06, 0.1, 0.96)
const PANEL: Color = Color(0.13, 0.11, 0.18, 0.95)
const BORDER: Color = Color(0.35, 0.3, 0.45)
const FOCUS: Color = Color(1.0, 0.85, 0.35)
const TEXT: Color = Color(0.95, 0.93, 0.88)
const DIM: Color = Color(0.6, 0.58, 0.65)

static var _theme: Theme


static func box(bg: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_content_margin_all(3)
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t: Theme = Theme.new()
	t.default_font_size = 10   # 픽셀 글꼴 기본 크기 (GameFonts가 글꼴과 같이 다시 정함)
	# 2026-12-06 메뉴 화면도 전투 화면(위·아래 띠)과 같은 나무 테두리·남색 바탕 그림으로
	t.set_stylebox("normal", "Button", frame_box())
	t.set_stylebox("hover", "Button", frame_box(Color(1.25, 1.18, 1.05)))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), FOCUS, 1))
	t.set_stylebox("pressed", "Button", frame_box(Color(1.4, 1.2, 0.8)))
	t.set_stylebox("disabled", "Button", frame_box(Color(0.5, 0.5, 0.55, 0.85)))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(0.4, 0.4, 0.42))
	t.set_color("font_focus_color", "Button", FOCUS)
	t.set_color("font_hover_color", "Button", FOCUS)
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", frame_box(Color.WHITE, 6))
	t.set_stylebox("panel", "Panel", box(BG, BORDER))
	_theme = t
	return t


const FRAME_DIR: String = "res://assets/ui/frames/"
const FRAME_MARGIN: int = 6   # 나무 띠 그림(bar.png)의 늘어나지 않는 가장자리 (리벳)


## 나무 테두리 + 남색 바탕 (전투 화면 띠와 같은 그림). 그림이 없으면 예전 단색 상자
static func frame_box(tint: Color = Color.WHITE, content: int = 0) -> StyleBox:
	var path: String = FRAME_DIR + "bar.png"
	if not ResourceLoader.exists(path):
		return box(PANEL, BORDER)
	var s: StyleBoxTexture = StyleBoxTexture.new()
	s.texture = load(path)
	s.set_texture_margin_all(FRAME_MARGIN)
	s.modulate_color = tint
	s.content_margin_left = 7 + content   # 글이 테두리 리벳에 닿지 않게
	s.content_margin_right = 7 + content
	s.content_margin_top = 1 + content
	s.content_margin_bottom = 1 + content
	return s


## 목록 줄 (층 목록·대기 캐릭터처럼 줄이 많은 곳): 나무 테두리 대신 얇은 청동 줄 + 반투명 남색.
## 버튼에 붙이면 normal·hover·focus를 모두 바꿈. picked면 금색 줄
static func row_style(b: Button, picked: bool = false) -> void:
	var line: Color = FOCUS if picked else Color(0.5, 0.36, 0.2)
	var n: StyleBoxFlat = box(Color(0.04, 0.06, 0.14, 0.82), line)
	n.content_margin_left = 5
	b.add_theme_stylebox_override("normal", n)
	var h: StyleBoxFlat = box(Color(0.1, 0.12, 0.24, 0.9), FOCUS)
	h.content_margin_left = 5
	b.add_theme_stylebox_override("hover", h)
	var d: StyleBoxFlat = box(Color(0.04, 0.05, 0.1, 0.6), Color(0.25, 0.22, 0.2))
	d.content_margin_left = 5
	b.add_theme_stylebox_override("disabled", d)


## 빨간 리본 위에 글 (제목·머리말). width는 꼬리까지 포함한 너비
static func ribbon(text: String, width: float, font_size: int = 10) -> Control:
	var root: Control = Control.new()
	root.custom_minimum_size = Vector2(width, 24)
	root.size = root.custom_minimum_size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path: String = FRAME_DIR + "ribbon.png"
	if ResourceLoader.exists(path):
		var n: NinePatchRect = NinePatchRect.new()
		n.texture = load(path)
		n.patch_margin_left = 40   # 꼬리
		n.patch_margin_right = 40
		n.patch_margin_top = 6
		n.patch_margin_bottom = 10
		n.size = Vector2(width, 24)
		n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(n)
	var l: Label = label(text, font_size, Color(1, 0.95, 0.8))
	l.label_settings.outline_color = Color(0.3, 0.04, 0.04)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(30, -1)
	l.size = Vector2(width - 60, 18)
	l.clip_text = true
	root.add_child(l)
	return root


## 금테(gold)·청동테 칸 안의 얼굴 (assets/ui/portraits — 전투 화면 아래 띠와 같은 그림)
static func portrait_slot(char_id: String, size: int = 24, gold: bool = false) -> Control:
	var root: Control = Control.new()
	root.custom_minimum_size = Vector2(size, size)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_path: String = FRAME_DIR + ("slot_gold.png" if gold else "slot_bronze.png")
	# 칸 그림(바탕이 남색으로 칠해져 있음)을 먼저, 얼굴을 그 위에
	if ResourceLoader.exists(frame_path):
		var f: TextureRect = TextureRect.new()
		f.texture = load(frame_path)
		f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		f.stretch_mode = TextureRect.STRETCH_SCALE
		f.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		f.size = Vector2(size, size)
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(f)
	else:
		var back: ColorRect = ColorRect.new()
		back.color = Color(0.05, 0.07, 0.15)
		back.size = Vector2(size, size)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(back)
	var pad: float = maxf(3.0, roundf(float(size) * 0.12))
	var face: TextureRect = TextureRect.new()
	var fp: String = "res://assets/ui/portraits/%s.png" % char_id
	face.texture = load(fp) if ResourceLoader.exists(fp) else null
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # 크게 그려 줄인 그림이라 부드럽게 (전투 화면과 같게)
	face.position = Vector2(pad, pad)
	face.size = Vector2(size - pad * 2.0, size - pad * 2.0)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(face)
	return root


## 작은 그림 아이콘 (assets/ui/frames/icon_*.png 등)
static func icon(path: String, size: float = 12.0) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.texture = load(path) if ResourceLoader.exists(path) else null
	t.custom_minimum_size = Vector2(size, size)
	t.size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func label(text: String, size: int = 8, color: Color = TEXT) -> Label:
	var l: Label = Label.new()
	l.text = text
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(size)
	s.font_color = color
	s.outline_size = 2
	s.outline_color = Color(0, 0, 0, 0.8)
	l.label_settings = s
	return l


## 상자 안 글줄(Label)을 이 너비에서 줄바꿈 (번역이 길어도 배치가 밀리지 않게)
static func wrap_labels(box: Container, width: float) -> void:
	for c: Node in box.get_children():
		if c is Label:
			(c as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			(c as Label).custom_minimum_size.x = width


static func button(text: String, on_press: Callable, min_size: Vector2 = Vector2.ZERO) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	if min_size.x > 0.0:
		# 너비를 정한 버튼은 긴 번역(영어 층 이름 등)이 배치를 밀어내지 않게 잘라서 … 표시
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = text
	b.pressed.connect(on_press)
	b.pressed.connect(AudioBus.sfx.bind("ui_select"))
	b.focus_entered.connect(AudioBus.sfx.bind("ui_move"))
	return b


## 키아트 경로: 전직 키아트(keyart/<전직 id>.png)가 있으면 그것, 없으면 직업 키아트
static func keyart_path(p: Player) -> String:
	var own: String = "res://assets/ui/keyart/%s.png" % p.art_id
	if p.art_id != p.class_id and ResourceLoader.exists(own):
		return own
	return "res://assets/ui/keyart/%s.png" % p.class_id


## 캐릭터 얼굴·몸 (base.png에서 몸통 부분만 잘라 32px 또는 64px로)
static func char_icon(char_id: String, size: int = 32) -> TextureRect:
	var at: AtlasTexture = AtlasTexture.new()
	at.atlas = load("res://assets/characters/%s/base.png" % char_id)
	at.region = Rect2(16, 24, 64, 64)
	var r: TextureRect = TextureRect.new()
	r.texture = at
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


const SHINE: Shader = preload("res://scripts/ui/item_shine.gdshader")


## 장비 아이콘 등급 연출 (tuning item_shine: S 빛줄기, SS 주황 테두리 빛, SSS 금빛 테두리 + 반짝이)
static func _add_shine(r: TextureRect, grade: String) -> void:
	var cfg: Dictionary = DataDB.get_tuning().get("item_shine", {}).get(grade, {})
	if cfg.is_empty():
		return
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHINE
	mat.set_shader_parameter("sweep", float(cfg.get("sweep", 0.0)))
	mat.set_shader_parameter("sweep_speed", float(cfg.get("sweep_speed", 0.5)))
	var gc: Color = Color.html(String(cfg.get("glow", "#00000000")))
	mat.set_shader_parameter("glow_color", gc)
	mat.set_shader_parameter("sparkle", float(cfg.get("sparkle", 0.0)))
	r.material = mat


static func item_icon(item: Dictionary, size: int = 32) -> TextureRect:
	var r: TextureRect = TextureRect.new()
	var path: String = Collection.item_icon(item)
	r.texture = load(path) if ResourceLoader.exists(path) else null
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if item.get("kind", "") != "ring":
		_add_shine(r, String(item.get("grade", "C")))
	return r


## 소모품 아이콘 (강화석·물약 등)
static func consumable_icon(id: String, size: int = 32) -> TextureRect:
	var r: TextureRect = TextureRect.new()
	r.texture = Consumables.icon_texture(id)
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


## 버튼 앞에 작은 소모품 아이콘을 붙임
static func set_consumable_icon(b: Button, id: String, size: int = 16) -> void:
	b.icon = Consumables.icon_texture(id)
	b.add_theme_constant_override("icon_max_width", size)


## 등급 배지: 색 + 글자 (색만으로 구분하지 않게 등급 이름도 같이, 기획서 2-2)
static func grade_badge(grade: String, equipment: bool, stars: int = 0) -> Label:
	var l: Label = label(Grades.label(grade, equipment, stars), 8, Grades.color(grade))
	return l


## 가로 막대 (경험치·합성치)
static func bar(ratio: float, width: int, color: Color) -> Control:
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.05, 0.04, 0.06)
	back.custom_minimum_size = Vector2(width, 4)
	var fill: ColorRect = ColorRect.new()
	fill.color = color
	fill.size = Vector2(roundf(width * clampf(ratio, 0.0, 1.0)), 4)
	back.add_child(fill)
	return back


static func hbox(sep: int = 4) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 3) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func scroll(min_size: Vector2) -> ScrollContainer:
	var s: ScrollContainer = ScrollContainer.new()
	s.custom_minimum_size = min_size
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	return s


static func clear(node: Node) -> void:
	for c: Node in node.get_children():
		node.remove_child(c)
		c.queue_free()


## 숫자에 천 단위 쉼표
static func num(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## 카드 한 장 (보상·상점에서 같이 씀)
static func card_widget(card: Dictionary) -> VBoxContainer:
	var v: VBoxContainer = vbox(2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var type: String = card["type"]
	var icon: TextureRect
	match type:
		"character":
			icon = char_icon(card["id"], 48)
		"equip":
			icon = item_icon({"kind": card["kind"], "grade": card["grade"], "element": card.get("element", "")}, 40)
		_:
			icon = TextureRect.new()
			icon.custom_minimum_size = Vector2(40, 40)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	var kind_key: String = {"character": "CARD_CHARACTER", "equip": "CARD_EQUIP", "gold": "CARD_GOLD",
			"char_pack": "CARD_CHAR_PACK", "equip_pack": "CARD_EQUIP_PACK"}.get(type, "")
	var k: Label = label(TranslationServer.translate(kind_key), 7, DIM)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	var n: Label = label(CardRewards.describe(card), 8)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size = Vector2(96, 0)
	v.add_child(n)
	if type in ["char_pack", "equip_pack"]:
		# 쓰임 알림 (플레이 테스트 보고서 4장 8번): 경험치 양 + 합성 화면에서 씀
		var key: String = ("char_" if type == "char_pack" else "equip_") + String(card["size"])
		var u: Label = label(TranslationServer.translate("CARD_PACK_USE_CHAR" if type == "char_pack" else "CARD_PACK_USE_EQUIP")
				% num(Fusion.pack_exp(key)), 7, Color(0.6, 1, 0.7))
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(u)
		var wh: Label = label(TranslationServer.translate("CARD_PACK_WHERE"), 7, DIM)
		wh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(wh)
	if type in ["character", "equip"]:
		var g: Label = grade_badge(card["grade"], type == "equip")
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(g)
	return v


## 등급 색 테두리 버튼 안에 카드 넣기. face_down이면 뒷면(CardBack)으로 깔고, flip_card()로 뒤집음
static func card_button(card: Dictionary, on_press: Callable, size: Vector2 = Vector2(110, 120), face_down: bool = false) -> Button:
	var b: Button = button("", on_press, size)
	var col: Color = Grades.color(card.get("grade", "C")) if card["type"] in ["character", "equip"] else BORDER
	if card["type"] in ["character", "equip"]:
		b.set_meta("grade", String(card.get("grade", "C")))   # 뒤집을 때 높은 등급이면 빛 연출
	b.add_theme_stylebox_override("normal", box(PANEL, col, 2))
	b.add_theme_stylebox_override("hover", box(Color(0.2, 0.17, 0.27), FOCUS, 2))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), FOCUS, 2))
	var w: VBoxContainer = card_widget(card)
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Node in w.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(w)
	if face_down:
		var front_style: StyleBoxFlat = box(PANEL, col, 2)
		var back_style: StyleBoxFlat = box(PANEL, BORDER, 2)
		b.add_theme_stylebox_override("normal", back_style)
		b.add_theme_stylebox_override("disabled", back_style)
		w.visible = false
		var back: CardBack = CardBack.new()
		b.add_child(back)
		b.set_meta("front", w)
		b.set_meta("back", back)
		b.set_meta("front_style", front_style)
	return b


## 뒷면 카드를 뒤집어 앞면을 보여 줌 (가로로 접혔다 펴짐, 히트스톱·배속과 상관없이 0.24초)
static func flip_card(b: Button) -> void:
	if not b.has_meta("back") or not (b.get_meta("back") as Control).visible:
		return
	b.pivot_offset = b.size / 2.0
	var tw: Tween = b.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(b, "scale:x", 0.0, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		(b.get_meta("back") as Control).visible = false
		(b.get_meta("front") as Control).visible = true
		var st: StyleBoxFlat = b.get_meta("front_style")
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("disabled", st))
	tw.tween_property(b, "scale:x", 1.0, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if b.has_meta("grade"):
		tw.tween_callback(func() -> void: rare_reveal(b, String(b.get_meta("grade"))))


## 희귀 카드 연출 (2026-12-04 UI 3단계): feel.rare_glow_grade 이상이면 카드 뒤에 등급 색 빛이 숨 쉬듯 번지고,
## 카드 위로 등급 글자가 튀어 오름. 빛은 카드 뒤(show_behind_parent)라 글을 가리지 않음
static func rare_reveal(b: Button, grade: String) -> void:
	var feel: Dictionary = DataDB.get_tuning()["feel"]
	if Grades.step(grade) < Grades.step(String(feel.get("rare_glow_grade", "S"))) or b.has_meta("glow"):
		return
	var col: Color = Grades.color(grade)
	var glow: TextureRect = TextureRect.new()
	glow.texture = glow_texture()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.show_behind_parent = true
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pad: float = 18.0 + 6.0 * float(Grades.step(grade) - Grades.step("S"))   # 높은 등급일수록 넓게
	glow.position = Vector2(-pad, -pad)
	glow.size = b.size + Vector2(pad, pad) * 2.0
	glow.modulate = col
	b.add_child(glow)
	b.set_meta("glow", glow)
	var pulse: Tween = glow.create_tween().set_loops()
	pulse.set_ignore_time_scale(true)
	pulse.tween_property(glow, "modulate:a", 0.45, 0.5).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(glow, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	var tag: Label = label(Grades.label(grade, false), 16, col.lightened(0.35))
	tag.label_settings.outline_size = 4
	tag.label_settings.outline_color = Color(0, 0, 0)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.size = Vector2(b.size.x, 24)
	tag.position = Vector2(0, -8)
	tag.pivot_offset = tag.size / 2.0
	tag.scale = Vector2(0.2, 0.2)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tag)
	var tw: Tween = tag.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(tag, "scale", Vector2(1.2, 1.2), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(tag, "position:y", -22.0, 0.16)
	tw.tween_property(tag, "scale", Vector2(1.0, 1.0), 0.1)
	tw.tween_interval(0.7)
	tw.tween_property(tag, "modulate:a", 0.0, 0.3)
	tw.tween_callback(tag.queue_free)
	AudioBus.sfx("level_up")


static var _glow_tex: GradientTexture2D


## 가운데가 밝고 가장자리로 갈수록 투명한 빛 (흰색, modulate로 색을 입힘)
static func glow_texture() -> GradientTexture2D:
	if _glow_tex == null:
		var g: Gradient = Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(0.5, 0.0)
		_glow_tex.width = 64
		_glow_tex.height = 64
	return _glow_tex


## 약공격(A) 키도 '고르기'로 씀: 포커스된 버튼을 누름
static func accept_with_attack(event: InputEvent, viewport: Viewport) -> bool:
	if event.is_action_pressed("attack_light"):
		var f: Control = viewport.gui_get_focus_owner()
		if f is Button and not (f as Button).disabled:
			(f as Button).emit_signal("pressed")
			return true
	return false
