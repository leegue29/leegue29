class_name MenuBackdrop
extends Control
## 메뉴 화면 뒤 배경 (2026-12-06): 챕터 배경 4장을 천천히 흘려 보내고(패럴랙스), 그 위를 파티가 걸어감.
## 타이틀은 직업 6명이 걷고, 로비는 출진 명단이 걸음. 빠르기·어둡게·인원은 tuning menu.

const LAYERS: Array[String] = ["1sky", "2far", "3near", "4ground"]
const BG_W: float = 1680.0   # 배경 그림 너비 (좌우가 이어지는 그림)
const BG_H: float = 360.0

var _layers: Array[TextureRect] = []
var _speeds: Array = []
var _walkers: Array[AnimatedSprite2D] = []
var _shadows: Control
var _dim: ColorRect
var _sky_fill: ColorRect
var _time: float = 0.0
var _cfg: Dictionary = {}
var _party: Array = []
var _chapter: String = ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


## chapter: ch01 등, party: 걸어갈 캐릭터 id 목록, dim: 0~1 어둡게
func setup(chapter: String, party: Array, dim: float) -> void:
	_cfg = DataDB.get_tuning().get("menu", {})
	_party = party.slice(0, int(_cfg.get("max_walkers", 6)))
	_sky_fill = ColorRect.new()
	_sky_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky_fill)
	_speeds = _cfg.get("scroll", [3, 8, 16, 28])
	for i: int in LAYERS.size():
		var t: TextureRect = TextureRect.new()
		t.stretch_mode = TextureRect.STRETCH_TILE
		t.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.size = Vector2(BG_W * 2.0, BG_H)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_layers.append(t)
	set_chapter(chapter)
	_shadows = Control.new()
	_shadows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shadows.draw.connect(_draw_shadows)
	add_child(_shadows)
	for id: Variant in _party:
		var s: AnimatedSprite2D = AnimatedSprite2D.new()
		s.sprite_frames = Player.frames_for(String(id))
		s.offset = Player._foot_offset("characters/%s/base" % String(id))
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var anim: String = "walk" if s.sprite_frames != null and s.sprite_frames.has_animation("walk") else "idle"
		s.play(anim)
		s.frame = randi() % maxi(s.sprite_frames.get_frame_count(anim), 1) if s.sprite_frames != null else 0
		add_child(s)
		_walkers.append(s)
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.01, 0.05, dim)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_layout()


## 배경 챕터만 바꿈 (로비에서 층을 고를 때)
func set_chapter(chapter: String) -> void:
	if chapter == _chapter or _layers.is_empty():
		return
	_chapter = chapter
	for i: int in LAYERS.size():
		var path: String = "res://assets/backgrounds/%s/%s.png" % [chapter, LAYERS[i]]
		_layers[i].texture = load(path) if ResourceLoader.exists(path) else null
	# 16:10에서 위로 늘어난 부분은 하늘 맨 위 색으로 채움
	var sky: Texture2D = _layers[0].texture
	_sky_fill.color = sky.get_image().get_pixel(4, 1) if sky != null else Color.BLACK


func _layout() -> void:
	var vis: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(640, 360)
	var h: float = maxf(vis.y, BG_H)
	_sky_fill.size = Vector2(maxf(vis.x, 640.0), h)
	for t: TextureRect in _layers:
		t.position.y = h - BG_H   # 땅은 늘 화면 아래 끝
	var n: int = _walkers.size()
	if n == 0:
		return
	var gap: float = float(_cfg.get("walker_gap", 52))
	var cx: float = maxf(vis.x, 640.0) * float(_cfg.get("walker_center", 0.5))
	var foot: float = h - float(_cfg.get("walker_foot_from_bottom", 14))
	for i: int in n:
		# 앞사람이 오른쪽 (오른쪽으로 걸어감), 지그재그로 깊이를 조금 줌
		var x: float = cx + (float(n - 1) / 2.0 - float(i)) * gap
		var y: float = foot - (6.0 if i % 2 == 1 else 0.0)
		_walkers[i].position = Vector2(roundf(x), roundf(y))
		_walkers[i].z_index = 0 if i % 2 == 1 else 1
	_shadows.queue_redraw()


func _draw_shadows() -> void:
	for w: AnimatedSprite2D in _walkers:
		_shadows.draw_set_transform(w.position, 0.0, Vector2(1.0, 0.32))
		_shadows.draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.35))
	_shadows.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _process(delta: float) -> void:
	_time += delta
	for i: int in _layers.size():
		var sp: float = float(_speeds[i]) if i < _speeds.size() else 0.0
		_layers[i].position.x = -roundf(fmod(_time * sp, BG_W))
	if _time < 0.05:   # 첫 프레임에 화면 크기(16:10 등)를 알고 다시 배치
		_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not _layers.is_empty():
		_layout()
