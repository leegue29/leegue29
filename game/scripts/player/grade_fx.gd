class_name GradeFx
extends Node2D
## 캐릭터 등급 필드 효과 (기획서 2-2): B 초록 점선 원, A 푸른 원, S 보라 오라, SS 주황 오라+불꽃, SSS 금빛 오라+입자.
## 발밑 원은 플레이어의 첫 자식(그림자 위·캐릭터 그림 아래), 불꽃·입자는 마지막 자식 _front(그림 앞)에 그림. 수치는 tuning grade_fx, 색은 Grades.color.
## 입자는 노드를 만들지 않고 시간으로 위치를 계산해 그림 (전투 중 생성·삭제 없음).
## 밝기는 설정 grade_fx(0~10). 0이면 아무것도 그리지 않음.

const SHADER: Shader = preload("res://scripts/player/grade_aura.gdshader")

var grade: String = "C"
var _player: Player
var _cfg: Dictionary = {}
var _ring: Dictionary = {}
var _aura: Dictionary = {}
var _aura_sprite: AnimatedSprite2D
var _front: Node2D   # 불꽃·입자 (캐릭터 그림 앞)
var _aura_color: Color = Color.WHITE
var _color: Color = Color.WHITE
var _flames: int = 0
var _sparkles: int = 0
var _time: float = 0.0
var _brightness: float = 1.0


func setup(player: Player, char_grade: String, sprite: AnimatedSprite2D) -> void:
	_player = player
	grade = char_grade
	name = "GradeFx"
	_cfg = DataDB.get_tuning().get("grade_fx", {})
	_color = Grades.color(grade)
	_ring = _cfg.get("ring", {}).get(grade, {})
	_aura = _cfg.get("aura", {}).get(grade, {})
	_flames = int(_cfg.get("flames", {}).get(grade, 0))
	_sparkles = int(_cfg.get("sparkles", {}).get(grade, 0))
	_time = randf() * 10.0   # 여러 명이 같은 박자로 깜빡이지 않게
	if not _aura.is_empty():
		_aura_color = Color.html(String(_aura["color"])) if _aura.has("color") else _color
		_aura_sprite = AnimatedSprite2D.new()
		_aura_sprite.name = "GradeAura"
		_aura_sprite.sprite_frames = sprite.sprite_frames
		_aura_sprite.offset = sprite.offset
		_aura_sprite.texture_filter = sprite.texture_filter
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("radius", float(_aura["radius"]))
		mat.set_shader_parameter("art_px", 1.0 / sprite.scale.x)
		_aura_sprite.material = mat
		player.body.add_child(_aura_sprite)
		player.body.move_child(_aura_sprite, 0)   # 진짜 그림 뒤
		# 그림의 프레임이 바뀌는 순간 바로 맞춤 (_process에서 맞추면 한 프레임 늦음)
		sprite.frame_changed.connect(_copy_frame.bind(sprite))
		sprite.animation_changed.connect(_copy_frame.bind(sprite))
		_copy_frame(sprite)
	if _flames > 0 or _sparkles > 0:
		_front = Node2D.new()
		_front.name = "GradeFxFront"
		player.add_child(_front)   # body 뒤에 붙어서 그림 앞에 그려짐
		_front.draw.connect(_draw_front)
	_brightness = _read_brightness()
	visible = has_effect()


## 이 등급에 보이는 효과가 있는지 (C는 없음)
func has_effect() -> bool:
	return not _ring.is_empty() or not _aura.is_empty() or _flames > 0 or _sparkles > 0


static func _read_brightness() -> float:
	return clampf(float(GameSettings.get_value("grade_fx")) / 10.0, 0.0, 1.0)


func _copy_frame(sprite: AnimatedSprite2D) -> void:
	if _aura_sprite.animation != sprite.animation:
		_aura_sprite.animation = sprite.animation
	_aura_sprite.frame = sprite.frame


## 플레이어 _process 끝에서 부름: 오라 방향·크기·밝기를 맞추고 불꽃·입자를 다시 그림
func sync(sprite: AnimatedSprite2D, delta: float) -> void:
	_time += delta
	_brightness = _read_brightness()
	var show: bool = has_effect() and _brightness > 0.0 and not _player.is_dead
	visible = show
	if _aura_sprite != null:
		_aura_sprite.visible = show
		if show:
			_aura_sprite.flip_h = sprite.flip_h
			_aura_sprite.scale = sprite.scale
			var pulse: float = 1.0 - float(_cfg.get("aura_pulse_amount", 0.3)) * (0.5 + 0.5 * sin(_time * TAU * float(_cfg.get("aura_pulse_hz", 0.7))))
			var c: Color = _aura_color
			c.a = float(_aura["alpha"]) * pulse * _brightness * sprite.modulate.a
			(_aura_sprite.material as ShaderMaterial).set_shader_parameter("aura_color", c)
	if _front != null:
		_front.visible = show
		if show:
			_front.queue_redraw()


func _draw() -> void:
	if not visible:
		return
	if not _ring.is_empty():
		_draw_ring()


func _draw_front() -> void:
	var lift: float = -roundf(_player.z)   # 불꽃·입자는 몸을 따라 올라감 (원은 바닥에 남음)
	if _flames > 0:
		_draw_rising(_flames, Color.html(String(_cfg.get("flame_color", "#FFAA28"))), true, lift)
	if _sparkles > 0:
		_draw_rising(_sparkles, Color.html(String(_cfg.get("sparkle_color", "#FFEC96"))), false, lift)


func _draw_ring() -> void:
	var rx: float = float(_ring["rx"])
	var ry: float = float(_ring["ry"])
	var c: Color = _color
	var fill: Color = _color
	fill.a = float(_ring.get("fill_alpha", 0.0)) * _brightness
	var n: int = 24
	var pts: PackedVector2Array = []
	for i: int in n:
		var a: float = TAU * i / n
		pts.append(Vector2(roundf(cos(a) * rx), roundf(sin(a) * ry)))
	if fill.a > 0.0:
		draw_colored_polygon(pts, fill)
	c.a = float(_ring["alpha"]) * _brightness
	var dashes: int = int(_ring.get("dashes", 0))
	var w: float = float(_ring["width"])
	if dashes <= 0:
		pts.append(pts[0])
		draw_polyline(pts, c, w)
		return
	var seg: float = TAU / dashes
	var turn: float = _time * 0.6   # 점선은 천천히 돎
	for d: int in dashes:
		var a0: float = d * seg + turn
		var a1: float = a0 + seg * float(_ring.get("dash_fill", 0.55))
		draw_line(Vector2(cos(a0) * rx, sin(a0) * ry), Vector2(cos(a1) * rx, sin(a1) * ry), c, w)


## 발밑에서 위로 떠오르는 불꽃(삼각형)·입자(점). 개수만큼 시간 차를 두고 되풀이
func _draw_rising(count: int, col: Color, flame: bool, lift: float) -> void:
	var speed: float = float(_cfg.get("rise_speed", 26.0))
	var height: float = float(_cfg.get("rise_height", 48.0))
	var spread: float = float(_cfg.get("spread", 13.0))
	var period: float = height / maxf(speed, 1.0)
	var size: Array = _cfg.get("flame_size", [2.0, 5.0])
	for i: int in count:
		var ph: float = float(i) * 1.618 + (0.37 if flame else 0.71)
		var t: float = fposmod(_time + ph * period, period) / period   # 0 → 1 올라감
		var x: float = sin(ph * 12.9898) * spread + sin(_time * 3.0 + ph) * 1.5
		var y: float = lift - 4.0 - t * height
		var c: Color = col
		c.a = (1.0 - t) * _brightness * (0.9 if flame else 1.0)
		var p: Vector2 = Vector2(roundf(x), roundf(y))
		if flame:
			var s: float = lerpf(float(size[1]), float(size[0]), t)
			_front.draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.5, 0), p + Vector2(0, -s), p + Vector2(s * 0.5, 0)]), c)
		else:
			var twinkle: float = 2.0 if fmod(_time * 6.0 + ph * 3.0, 2.0) < 1.4 else 3.0
			_front.draw_rect(Rect2(p, Vector2(twinkle, twinkle)), c)
