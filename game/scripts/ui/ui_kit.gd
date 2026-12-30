class_name UiKit
extends RefCounted
## 메뉴 화면 공통 부품 (640x360 픽셀 화면용). 글은 모두 번역 키를 tr()로 바꿔서 넘김.
## 키보드·컨트롤러: 방향키로 이동, Enter·A(약공격)로 고르기, Esc·F(회피)로 뒤로.

# 달빛 금장 색 (2026-12-30 인터페이스 새 디자인): 짙은 남색 + 가는 금테
const BG: Color = Color(0.03, 0.045, 0.11, 0.97)
const PANEL: Color = Color(0.07, 0.1, 0.21, 0.96)
const BORDER: Color = Color(0.79, 0.64, 0.35, 0.55)
const LINE: Color = Color(0.79, 0.64, 0.35)
const FOCUS: Color = Color(0.96, 0.87, 0.63)
const TEXT: Color = Color(0.95, 0.92, 0.85)
const DIM: Color = Color(0.66, 0.68, 0.79)
const INK: Color = Color(0.17, 0.11, 0.03)   # 금색 버튼 위의 글
const HEAD_SIZE: int = 10                    # 이 크기부터 제목 글꼴(명조)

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
	t.default_font_size = 8   # GameFonts가 글꼴과 같이 다시 정함
	t.set_stylebox("normal", "Button", button_box())
	t.set_stylebox("hover", "Button", button_box(0.09))
	t.set_stylebox("focus", "Button", focus_box())
	t.set_stylebox("pressed", "Button", selected_box())
	t.set_stylebox("disabled", "Button", button_box(-0.03, 0.55))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.47, 0.56))
	t.set_color("icon_disabled_color", "Button", Color(1, 1, 1, 0.4))
	t.set_color("font_focus_color", "Button", FOCUS)
	t.set_color("font_hover_color", "Button", FOCUS)
	t.set_color("font_pressed_color", "Button", FOCUS)
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", panel_box(7))
	t.set_stylebox("panel", "Panel", panel_box(0))
	var tip: LuxBox = panel_box(4)
	tip.inner = 0.0
	t.set_stylebox("panel", "TooltipPanel", tip)
	# 스크롤 막대: 가는 금색
	for bar_type: String in ["VScrollBar", "HScrollBar"]:
		var track: StyleBoxFlat = box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 0)
		track.set_content_margin_all(1.5)
		track.set_corner_radius_all(2)
		t.set_stylebox("scroll", bar_type, track)
		for st: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var g: StyleBoxFlat = box(Color(LINE, 0.55) if st == "grabber" else FOCUS, Color(0, 0, 0, 0), 0)
			g.set_content_margin_all(1.5)
			g.set_corner_radius_all(2)
			t.set_stylebox(st, bar_type, g)
	_theme = t
	return t


const FRAME_DIR: String = "res://assets/ui/frames/"


## 큰 판: 금테 두 줄. content = 안쪽 여백
static func panel_box(content: float = 7.0, gem: bool = false) -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.inner = 2.0
	s.cut = 2.0
	s.gem = gem
	s.shade = 0.35
	s.set_content_margin_all(content)
	return s


## 버튼. lift = 밝게(+)·어둡게(-), alpha = 전체 투명도
static func button_box(lift: float = 0.0, alpha: float = 1.0) -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = Color(0.12 + lift, 0.17 + lift, 0.34 + lift, 0.96 * alpha)
	s.bottom = Color(0.05 + lift * 0.6, 0.075 + lift * 0.6, 0.18 + lift, 0.96 * alpha)
	s.line = Color(LINE.lightened(maxf(0.0, lift * 3.0)), 0.8 * alpha)
	_button_margin(s)
	return s


## 고른 탭·칸: 금빛이 도는 바탕 + 밝은 금테
static func selected_box() -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = Color(0.44, 0.35, 0.18, 0.97)
	s.bottom = Color(0.2, 0.16, 0.12, 0.97)
	s.line = FOCUS
	_button_margin(s)
	return s


## 가장 중요한 버튼 (출진·뽑기): 금색 바탕, 글은 INK
static func primary_box(lift: float = 0.0) -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = Color(0.97, 0.89, 0.67).lightened(lift)
	s.bottom = Color(0.74, 0.54, 0.23).lightened(lift)
	s.line = Color(1.0, 0.95, 0.8)
	s.glow = 0.16 + lift
	s.shade = 0.3
	s.cut = 2.0
	_button_margin(s)
	return s


static func focus_box() -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = Color(0, 0, 0, 0)
	s.bottom = Color(0, 0, 0, 0)
	s.line = Color(1.0, 0.92, 0.7)
	s.line_width = 0.7
	s.glow = 0.12
	return s


static func _button_margin(s: LuxBox) -> void:
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 1
	s.content_margin_bottom = 1


## 버튼을 금색 큰 버튼으로
static func make_primary(b: Button, font_size: int = 12) -> void:
	b.add_theme_stylebox_override("normal", primary_box())
	b.add_theme_stylebox_override("hover", primary_box(0.18))
	b.add_theme_stylebox_override("pressed", primary_box(-0.1))
	b.add_theme_stylebox_override("disabled", button_box(-0.03, 0.55))
	for k: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_font_override("font", GameFonts.heading())
	b.add_theme_font_size_override("font_size", GameFonts.px(font_size))


## 탭 버튼처럼 고른 것 표시
static func mark_selected(b: Button, on: bool) -> void:
	b.add_theme_color_override("font_color", FOCUS if on else TEXT)
	if on:
		b.add_theme_stylebox_override("normal", selected_box())
	else:
		b.remove_theme_stylebox_override("normal")


## 제목 글꼴로 width 안에 한 줄로 들어가는 글자 크기 (size부터 least까지 줄여 봄)
static func fit_size(text: String, width: float, size: int, least: int) -> int:
	var px: int = GameFonts.px(size)
	while px > GameFonts.px(least) and GameFonts.heading().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


## 화면 가운데 뜨는 금테 창. 내용이 늘면 창도 커지고 늘 가운데. 돌려줌: 내용을 넣을 세로 칸
static func dialog(parent: Control, width: float, sep: int = 4) -> VBoxContainer:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_box(12.0, true))
	p.custom_minimum_size = Vector2(width, 0)
	center.add_child(p)
	var v: VBoxContainer = vbox(sep)
	p.add_child(v)
	return v


## 왼쪽 메뉴 버튼: 고르면 금빛이 오른쪽으로 사라지는 바탕 + 왼쪽 금 막대
static func nav_style(b: Button, on: bool) -> void:
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var s: LuxBox = LuxBox.new()
		s.cut = 0.0
		s.line = Color(0, 0, 0, 0)
		s.bottom = Color(0, 0, 0, 0)
		s.fade_right = true
		s.top = Color(0.79, 0.62, 0.3, 0.6) if on else Color(0.5, 0.6, 0.95, 0.0 if st == "normal" else 0.3)
		s.side_bar = 2.0 if on or st == "focus" else 0.0
		if st == "focus":
			s.top = Color(1, 0.9, 0.6, 0.18)
		s.content_margin_left = 9
		s.content_margin_right = 2
		b.add_theme_stylebox_override(st, s)
	b.add_theme_color_override("font_color", FOCUS if on else Color(TEXT, 0.82))


## 가운데 마름모가 있는 가는 금 줄
static func draw_divider(c: CanvasItem, w: float) -> void:
	c.draw_polyline_colors(PackedVector2Array([Vector2(0, 1), Vector2(w / 2.0, 1), Vector2(w, 1)]), PackedColorArray([Color(LINE, 0), LINE, Color(LINE, 0)]), 0.6, true)
	var m: Vector2 = Vector2(w / 2.0, 1)
	c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -2), m + Vector2(2, 0), m + Vector2(0, 2), m + Vector2(-2, 0)]), FOCUS)


## 크기·자리가 정해진 판 + 안쪽 여백을 뺀 내용 칸. 내용은 돌려주는 칸에 넣음
static func panel_at(parent: Node, rect: Rect2, gem: bool = false, pad: float = 7.0) -> VBoxContainer:
	var p: Panel = Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", panel_box(0.0, gem))
	parent.add_child(p)
	var v: VBoxContainer = vbox(3)
	v.position = Vector2(pad, pad)
	v.size = rect.size - Vector2(pad, pad) * 2.0
	p.add_child(v)
	return v


## 아이콘·얼굴이 들어가는 어두운 칸
static func slot_box(gold: bool = false) -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = Color(0.09, 0.13, 0.27, 0.95)
	s.bottom = Color(0.03, 0.045, 0.12, 0.95)
	s.line = FOCUS if gold else Color(LINE, 0.75)
	s.line_width = 0.9 if gold else 0.5
	s.glow = 0.12 if gold else 0.0
	return s


## 목록 줄 (층 목록·캐릭터·아이템처럼 줄이 많은 곳): 테두리 없이 옅은 바탕, 고르면 금 막대.
static func row_style(b: Button, picked: bool = false) -> void:
	for st: String in ["normal", "hover", "disabled", "pressed"]:
		var s: LuxBox = LuxBox.new()
		s.cut = 1.0
		s.line = Color(LINE, 0.9 if picked else 0.22 if st != "hover" else 0.7)
		s.top = Color(0.14, 0.19, 0.36, 0.7) if st != "disabled" else Color(0.07, 0.09, 0.17, 0.6)
		s.bottom = Color(0.07, 0.1, 0.22, 0.7) if st != "disabled" else Color(0.05, 0.06, 0.12, 0.6)
		if st == "hover":
			s.top = Color(0.2, 0.26, 0.46, 0.85)
		if picked:
			s.top = Color(0.42, 0.34, 0.18, 0.85)
			s.bottom = Color(0.2, 0.16, 0.14, 0.85)
			s.side_bar = 1.6
		s.content_margin_left = 6
		s.content_margin_right = 5
		b.add_theme_stylebox_override(st, s)


## 금장 명패 위에 글 (제목·머리말). 양 끝으로 갈수록 가늘어지는 남색 띠 + 금 줄. 마지막 자식이 글(Label)
static func ribbon(text: String, width: float, font_size: int = 10) -> Control:
	var root: Control = Control.new()
	root.custom_minimum_size = Vector2(width, 24)
	root.size = root.custom_minimum_size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(func() -> void: draw_plate(root, Rect2(0, 1, width, 18)))
	var l: Label = label(text, font_size, FOCUS)
	l.label_settings.font = GameFonts.heading()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(20, 1)
	l.size = Vector2(width - 40, 18)
	l.clip_text = true
	root.add_child(l)
	return root


## 명패 그리기: 가운데가 진하고 양 끝이 사라지는 띠, 위아래 금 줄, 가운데 마름모
static func draw_plate(c: CanvasItem, r: Rect2) -> void:
	var dark: Color = Color(0.03, 0.045, 0.12, 0.92)
	var no: Color = Color(dark, 0.0)
	var gold: Color = FOCUS
	var gold0: Color = Color(LINE, 0.0)
	for i: int in 2:
		var x0: float = r.position.x if i == 0 else r.end.x
		var x1: float = r.position.x + r.size.x * (0.28 if i == 0 else 0.72)
		c.draw_polygon(PackedVector2Array([Vector2(x0, r.position.y), Vector2(x1, r.position.y), Vector2(x1, r.end.y), Vector2(x0, r.end.y)]), PackedColorArray([no, dark, dark, no]))
	c.draw_rect(Rect2(r.position.x + r.size.x * 0.28, r.position.y, r.size.x * 0.44, r.size.y), dark)
	for y: float in [r.position.y, r.end.y]:
		var m: Vector2 = Vector2(r.get_center().x, y)
		c.draw_polyline_colors(PackedVector2Array([Vector2(r.position.x, y), m, Vector2(r.end.x, y)]), PackedColorArray([gold0, gold, gold0]), 0.6, true)
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -2.2), m + Vector2(2.2, 0), m + Vector2(0, 2.2), m + Vector2(-2.2, 0)]), gold)


## 금테(gold)·청동테 칸 안의 얼굴 (assets/ui/portraits — 전투 화면 아래 띠와 같은 그림)
static func portrait_slot(char_id: String, size: int = 24, gold: bool = false) -> Control:
	var root: Control = Control.new()
	root.custom_minimum_size = Vector2(size, size)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f: Panel = Panel.new()
	f.add_theme_stylebox_override("panel", slot_box(gold))
	f.size = Vector2(size, size)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(f)
	var pad: float = maxf(1.0, float(size) * 0.05)
	var face: TextureRect = TextureRect.new()
	var fp: String = "res://assets/ui/portraits/%s.png" % char_id
	face.texture = load(HdArt.path(fp)) if ResourceLoader.exists(fp) else null
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # 크게 그려 줄인 그림이라 부드럽게 (전투 화면과 같게)
	face.position = Vector2(pad, pad)
	face.size = Vector2(size - pad * 2.0, size - pad * 2.0)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(face)
	return root


## 작은 그림 아이콘 (assets/ui/frames/icon_*.png 등)
static func icon(path: String, size: float = 12.0) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.texture = load(HdArt.path(path)) if ResourceLoader.exists(path) else null
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # 크기보다 먼저 (아니면 원래 그림 크기로 커짐)
	t.custom_minimum_size = Vector2(size, size)
	t.size = Vector2(size, size)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func label(text: String, size: int = 8, color: Color = TEXT) -> Label:
	var l: Label = Label.new()
	l.text = text
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(size)
	s.font_color = color
	if size >= HEAD_SIZE:
		s.font = GameFonts.heading()
	s.outline_size = 1
	s.outline_color = Color(0.02, 0.02, 0.06, 0.55)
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


## 필살기 띠 그림: 새 키아트에서 얼굴을 크게 자른 것(assets/hd/ui/cutin/), 없으면 키아트
static func cutin_path(p: Player) -> String:
	var cut: String = HdArt.HD_ROOT + "ui/cutin/%s.png" % p.art_id
	return cut if ResourceLoader.exists(cut) else keyart_path(p)


## 캐릭터 얼굴·몸 (base.png에서 몸통 부분만 잘라 32px 또는 64px로)
static func char_icon(char_id: String, size: int = 32) -> TextureRect:
	var at: AtlasTexture = AtlasTexture.new()
	var key: String = "characters/%s/base" % char_id
	at.atlas = load(HdArt.path("res://assets/%s.png" % key))
	at.region = Rect2(16, 24, 64, 64)
	if HdArt.has(key):   # 새 그림은 한 칸이 128이라 자르는 자리가 16씩 밀림
		at.region = Rect2(Vector2(32, 38) * HdArt.px(key), Vector2(68, 68) * HdArt.px(key))
	var r: TextureRect = TextureRect.new()
	r.texture = at
	r.texture_filter = HdArt.filter_for(key)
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
	if path.begins_with(HdArt.HD_ROOT):
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if item.get("kind", "") != "ring":
		_add_shine(r, String(item.get("grade", "C")))
	return r


## 소모품 아이콘 (강화석·물약 등)
static func consumable_icon(id: String, size: int = 32) -> TextureRect:
	var r: TextureRect = TextureRect.new()
	r.texture = Consumables.icon_texture(id)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


static var _small: Dictionary = {}


## 버튼 앞 아이콘용으로 미리 줄인 그림. 버튼은 도트 테두리 때문에 각진 필터라 큰 그림을 그대로 줄이면 거칠어짐
static func small_texture(path: String, size: int) -> Texture2D:
	var key: String = "%s@%d" % [path, size]
	if not _small.has(key):
		var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if tex != null and path.begins_with(HdArt.HD_ROOT):
			var img: Image = tex.get_image()
			if img != null:   # 헤드리스에서는 없을 수 있음
				if img.is_compressed():
					img.decompress()
				img.clear_mipmaps()
				img.resize(size * 3, size * 3, Image.INTERPOLATE_LANCZOS)   # 1080p에서 화면 점과 1:1
				tex = ImageTexture.create_from_image(img)
		_small[key] = tex
	return _small[key] as Texture2D


## 버튼 앞에 작은 소모품 아이콘을 붙임
static func set_consumable_icon(b: Button, id: String, size: int = 16) -> void:
	b.icon = small_texture(Consumables.icon_path(id), size)
	b.add_theme_constant_override("icon_max_width", size)


## 등급 배지: 색 + 글자 (색만으로 구분하지 않게 등급 이름도 같이, 기획서 2-2)
## 어두운 남색 판 위 글자용 등급 색: 보라·빨강처럼 어두운 색은 밝혀서 잘 읽히게
static func grade_color(grade: String) -> Color:
	var c: Color = Grades.color(grade)
	return c.lightened(clampf(0.72 - c.get_luminance(), 0.0, 0.42))


static func grade_badge(grade: String, equipment: bool, stars: int = 0) -> Label:
	var l: Label = label(Grades.label(grade, equipment, stars), 8, grade_color(grade))
	return l


## 가로 막대 (경험치·합성치)
static func bar(ratio: float, width: int, color: Color) -> Control:
	var back: Panel = Panel.new()
	var bs: StyleBoxFlat = box(Color(0.01, 0.015, 0.05, 0.85), Color(LINE, 0.35), 0)
	bs.set_corner_radius_all(2)
	back.add_theme_stylebox_override("panel", bs)
	back.custom_minimum_size = Vector2(width, 4)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill: Panel = Panel.new()
	var fs: StyleBoxFlat = box(color, color, 0)
	fs.set_corner_radius_all(2)
	fill.add_theme_stylebox_override("panel", fs)
	fill.size = Vector2(width * clampf(ratio, 0.0, 1.0), 4)
	fill.visible = ratio > 0.0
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
	s.follow_focus = true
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
		"item":
			icon = consumable_icon(String(card["id"]), 40)
		"gold":
			icon = UiKit.icon("res://assets/ui/gold.png", 40.0)
		_:
			icon = TextureRect.new()
			icon.custom_minimum_size = Vector2(40, 40)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	var kind_key: String = {"character": "CARD_CHARACTER", "equip": "CARD_EQUIP", "item": "CARD_ITEM", "gold": "CARD_GOLD",
			"char_pack": "CARD_CHAR_PACK", "equip_pack": "CARD_EQUIP_PACK"}.get(type, "")
	var k: Label = label(TranslationServer.translate(kind_key), 7, DIM)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	var n: Label = label(CardRewards.describe(card), 8)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size = Vector2(80, 0)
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


## 카드 바탕: 등급 색 테두리 + 위쪽에 등급 색이 옅게 번짐
static func card_box(col: Color, lift: float = 0.0) -> LuxBox:
	var s: LuxBox = LuxBox.new()
	s.top = Color(0.1 + lift, 0.14 + lift, 0.29 + lift, 0.97).lerp(Color(col, 0.97), 0.16)
	s.bottom = Color(0.03 + lift, 0.045 + lift, 0.11 + lift, 0.98)
	s.line = col
	s.line_width = 0.9
	s.inner = 2.2
	s.cut = 3.0
	s.shade = 0.3
	return s


## 등급 색 테두리 버튼 안에 카드 넣기. face_down이면 뒷면(CardBack)으로 깔고, flip_card()로 뒤집음
static func card_button(card: Dictionary, on_press: Callable, size: Vector2 = Vector2(110, 120), face_down: bool = false) -> Button:
	var b: Button = button("", on_press, size)
	var col: Color = Grades.color(card.get("grade", "C")) if card["type"] in ["character", "equip"] else BORDER
	if card["type"] in ["character", "equip"]:
		b.set_meta("grade", String(card.get("grade", "C")))   # 뒤집을 때 높은 등급이면 빛 연출
	b.add_theme_stylebox_override("normal", card_box(col))
	b.add_theme_stylebox_override("disabled", card_box(Color(col, 0.35)))
	b.add_theme_stylebox_override("hover", card_box(col.lightened(0.3), 0.07))
	var w: VBoxContainer = card_widget(card)
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Node in w.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(w)
	if face_down:
		var front_style: StyleBox = card_box(col)
		var back_style: StyleBox = card_box(LINE)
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
		var st: StyleBox = b.get_meta("front_style")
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
