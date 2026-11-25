extends Node2D
## 2단계 확인용 씬: 가공한 그림이 640x360 화면에서 선명하게 보이는지 본다.
## - 섹터 1 배경 4장 패럴랙스 (카메라가 천천히 오른쪽으로 감)
## - 파이터: 동작을 1.5초마다 바꿔 가며 재생
## - 몬스터 1종, 보스 1종: 발밑 원점 확인용
## 방향키 좌우로 카메라를 직접 움직일 수 있음. Tab(swap_next)으로 챕터 배경 바꾸기.

const META_PATH: String = "res://assets/sprite_meta.json"
const BG_DIR: String = "res://assets/backgrounds/ch%02d/"
const BG_LAYERS: Array[String] = ["1sky", "2far", "3near", "4ground"]
const BG_SCROLL: Array[float] = [0.1, 0.35, 0.65, 1.0]
const FLOOR_Y: float = 300.0
const AUTO_SCROLL_SPEED: float = 40.0
const MANUAL_SCROLL_SPEED: float = 160.0
const ANIM_SWITCH_SEC: float = 1.5
const CHAPTER_COUNT: int = 12

var _meta: Dictionary = {}
var _chapter: int = 1
var _bg_root: Node2D
var _camera: Camera2D
var _actors: Node2D
var _fighter: AnimatedSprite2D
var _anim_names: PackedStringArray = []
var _anim_index: int = 0
var _anim_timer: float = 0.0


func _ready() -> void:
	_meta = _load_meta()
	_bg_root = Node2D.new()
	add_child(_bg_root)
	_build_background()
	_camera = Camera2D.new()
	_camera.position = Vector2(320, 180)
	add_child(_camera)
	_actors = Node2D.new()
	_actors.y_sort_enabled = true
	add_child(_actors)
	_fighter = _add_character("fighter", Vector2(-120, 0))
	_add_still("monsters/mob_001", Vector2(40, 0), true)
	_add_still("bosses/boss_green_dragon", Vector2(200, 4), true)
	_anim_names = _fighter.sprite_frames.get_animation_names()
	_play_anim(_anim_names.find("idle"))
	print("[ArtTest] 동작 %d개: %s" % [_anim_names.size(), ", ".join(_anim_names)])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("swap_next"):
		_chapter = _chapter % CHAPTER_COUNT + 1
		_build_background()


func _process(delta: float) -> void:
	var dir: float = Input.get_axis("move_left", "move_right")
	var speed: float = MANUAL_SCROLL_SPEED * dir if dir != 0.0 else AUTO_SCROLL_SPEED
	_camera.position.x += speed * delta
	# 등장인물은 카메라를 따라다님 (배경 흐름만 보기 위해)
	_actors.position = Vector2(roundf(_camera.position.x), FLOOR_Y)
	_anim_timer += delta
	if _anim_timer >= ANIM_SWITCH_SEC:
		_anim_timer = 0.0
		_play_anim((_anim_index + 1) % _anim_names.size())


func _play_anim(index: int) -> void:
	_anim_index = maxi(index, 0)
	_fighter.play(_anim_names[_anim_index])


func _load_meta() -> Dictionary:
	var text: String = FileAccess.get_file_as_string(META_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("[ArtTest] sprite_meta.json을 읽지 못함")
	return {}


func _build_background() -> void:
	for child: Node in _bg_root.get_children():
		child.queue_free()  # 확인용 씬이라 풀링 규칙 예외
	var dir: String = BG_DIR % _chapter
	print("[ArtTest] 배경: %s" % dir)
	for i: int in BG_LAYERS.size():
		var tex: Texture2D = load(dir + BG_LAYERS[i] + ".png")
		var parallax: Parallax2D = Parallax2D.new()
		parallax.scroll_scale = Vector2(BG_SCROLL[i], 1.0)
		parallax.repeat_size = Vector2(tex.get_width(), 0)
		parallax.repeat_times = 2
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = tex
		sprite.centered = false
		parallax.add_child(sprite)
		_bg_root.add_child(parallax)


## 발밑 중앙이 노드 원점이 되도록 offset을 맞춤
func _foot_offset(key: String) -> Vector2:
	var info: Dictionary = _meta.get(key, {})
	var cell: float = info.get("cell", 96)
	var foot: Array = info.get("foot", [cell / 2.0, cell])
	return Vector2(cell / 2.0 - float(foot[0]), cell / 2.0 - float(foot[1]))


func _add_character(char_name: String, pos: Vector2) -> AnimatedSprite2D:
	var key: String = "characters/%s/base" % char_name
	var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	sprite.sprite_frames = load(_meta[key]["sprite_frames"])
	sprite.offset = _foot_offset(key)
	sprite.position = pos
	_actors.add_child(sprite)
	return sprite


func _add_still(key: String, pos: Vector2, face_left: bool) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = load("res://assets/%s.png" % key)
	sprite.offset = _foot_offset(key)
	sprite.position = pos
	sprite.flip_h = face_left
	_actors.add_child(sprite)
