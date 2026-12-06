class_name SkillFx
extends Node2D
## 스킬 연출 (풀에서 재사용). 아직 이펙트 그림이 없어서 도형으로 그림.
## kind: ring(퍼지는 원), slash(초승달 베기), pillar(빛기둥), cross(십자), bolt(번개 선),
##       trail(잔상 선), telegraph(낙하 예고 원), orb(따라다니는 구슬), burst(작은 터짐),
##       tele_rect(보스 공격 예고 사각형, solid=true면 실제 공격 범위 표시),
##       impact(타격 효과: 흰 섬광 + 속성 색 불꽃 줄기 + 고리, solid=true면 리더 것이라 굵게)
##       보스 스킬 (2026-12-06): breath_stream(입에서 points[1]까지 뿜는 입자, radius=퍼짐), shockwave(바닥 충격파 + 튀는 파편),
##       dust(먼지 뭉치), crack(바닥 균열), flash(섬광), gather(입자가 모여 듦 = 힘 모으기), roar(포효 음파)

var kind: String = "ring"
var color: Color = Color.WHITE
var radius: float = 30.0
var life: float = 0.3
var facing: int = 1
var points: PackedVector2Array = []
var follow: Node2D = null
var follow_offset: Vector2 = Vector2.ZERO
var rect: Rect2 = Rect2()
var solid: bool = false
var width: float = 1.0      # 선 굵기 배율 (시전자 등급, Skills.fx)
var count: int = 0         # spark·glitter 개수
var text: String = ""      # label: 머리 위 글
var _time: float = 0.0
var _angle: float = 0.0
var tex: Texture2D = null


func setup(params: Dictionary) -> void:
	kind = params.get("kind", "ring")
	color = params.get("color", Color.WHITE)
	radius = float(params.get("radius", 30.0))
	life = float(params.get("life", 0.3))
	facing = int(params.get("facing", 1))
	points = params.get("points", PackedVector2Array())
	follow = params.get("follow", null)
	follow_offset = params.get("follow_offset", Vector2.ZERO)
	position = params.get("pos", Vector2.ZERO)
	rect = params.get("rect", Rect2())
	solid = bool(params.get("solid", false))
	width = float(params.get("width", 1.0))
	count = int(params.get("count", 0))
	text = String(params.get("text", ""))
	_time = 0.0
	_angle = randf() * TAU
	tex = params.get("texture", null)
	activate()


## 0~1 사이 고정 난수 (같은 i면 같은 값, 이펙트마다 _angle로 달라짐)
func _hash(i: int) -> float:
	return fmod(absf(sin(float(i) * 12.9898 + _angle * 78.233) * 43758.5453), 1.0)


## 브레스: points[0](입)→points[1](바닥 끝)으로 흐르는 입자, 갈수록 넓고 옅어짐
func _draw_breath(t: float) -> void:
	if points.size() < 2:
		return
	var a: Vector2 = points[0]
	var b: Vector2 = points[1]
	var fade: float = 1.0 if t < 0.85 else (1.0 - t) / 0.15
	var n: int = maxi(count, 36)
	draw_line(a, a.lerp(b, 0.85), Color(color, 0.5 * fade), 6.0 * width)
	draw_line(a, a.lerp(b, 0.85), Color(1, 1, 1, 0.6 * fade), 2.0 * width)
	for i: int in n:
		var u: float = fmod(_hash(i) + _time * 2.2, 1.0)
		var off: float = (_hash(i + 50) - 0.5) * 2.0
		var p: Vector2 = a.lerp(b, u) + Vector2(sin(_time * 17.0 + i) * 2.0, off * radius * (0.2 + 0.8 * u))
		var col: Color = color.lerp(Color.WHITE, (1.0 - u) * 0.6)
		col.a = 0.95 * fade * (1.0 - u * 0.5)
		var r2: float = (2.5 + 7.0 * u) * width
		draw_circle(p, r2 + 1.0, Color(color.darkened(0.5), col.a * 0.6))   # 어두운 테두리로 배경과 구분
		draw_circle(p, r2, col)
		draw_circle(p, r2 * 0.45, Color(1, 1, 1, col.a * 0.8))


## 충격파: 납작한 원이 퍼지고, 파편이 튀어 올랐다 떨어짐
func _draw_shockwave(t: float, c: Color) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
	var r: float = radius * (0.2 + 0.8 * sqrt(t))
	draw_arc(Vector2.ZERO, r, 0, TAU, 40, c, 4.0 * width)
	draw_arc(Vector2.ZERO, r * 0.82, 0, TAU, 32, Color(1, 1, 1, c.a * 0.5), 2.0 * width)
	draw_circle(Vector2.ZERO, r * 0.6, Color(color, 0.18 * (1.0 - t)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i: int in maxi(count, 10):
		var a: float = _angle + TAU * i / float(maxi(count, 10))
		var sp: float = radius * (0.35 + 0.4 * _hash(i))
		var up: float = 50.0 + 40.0 * _hash(i + 3)
		var p: Vector2 = Vector2(cos(a) * sp * t, sin(a) * sp * 0.42 * t - up * t + up * 1.6 * t * t)
		var s: float = 2.0 + 2.0 * _hash(i + 9)
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), Color(color.darkened(0.3), 1.0 - t * t))


func activate() -> void:
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


func deactivate() -> void:
	visible = false
	follow = null
	process_mode = Node.PROCESS_MODE_DISABLED


## 접근성 '보스 공격 예고 강조': 예고 선을 굵게
static func _tele_width() -> float:
	return float(DataDB.get_tuning()["settings"]["telegraph_bold_mult"]) if GameSettings.get_bool("telegraph_bold") else 1.0


func is_finished() -> bool:
	return _time >= life or (follow != null and not is_instance_valid(follow))


func _process(delta: float) -> void:
	_time += delta
	if follow != null and is_instance_valid(follow):
		position = follow.position + follow_offset
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_time / maxf(life, 0.001), 0.0, 1.0)
	var c: Color = color
	c.a = 1.0 - t * t
	match kind:
		"ring":
			var r: float = radius * (0.3 + 0.7 * t)
			draw_arc(Vector2(0, -6), r, 0, TAU, 32, c, 2.0 * width)
			draw_arc(Vector2(0, -6), r * 0.7, 0, TAU, 24, Color(c, c.a * 0.5), 1.0 * width)
		"slash":
			# 바라보는 쪽 반원
			var start: float = -PI * 0.5 if facing > 0 else PI * 0.5
			var r2: float = radius * (0.6 + 0.4 * t)
			draw_arc(Vector2(0, -28), r2, start, start + PI, 16, c, 3.0 * width)
			draw_arc(Vector2(0, -28), r2 * 0.75, start + 0.3, start + PI - 0.3, 12, Color(c, c.a * 0.6), 1.0 * width)
		"pillar":
			var w: float = radius * (1.0 - t * 0.5)
			draw_rect(Rect2(-w / 2.0, -200, w, 200), Color(c, c.a * 0.55))
			draw_rect(Rect2(-w / 4.0, -200, w / 2.0, 200), c)
			draw_arc(Vector2.ZERO, radius, 0, TAU, 24, c, 1.5)
		"cross":
			var s: float = radius * (0.6 + 0.4 * t)
			draw_rect(Rect2(-6, -s, 12, s * 2.0), c)
			draw_rect(Rect2(-s * 0.7, -s * 0.45, s * 1.4, 12), c)
		"bolt", "trail":
			if points.size() >= 2:
				draw_polyline(points, c, (2.0 if kind == "bolt" else 4.0) * width)
		"telegraph":
			var blink: float = 0.4 + 0.6 * absf(sin(_time * 12.0))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(c, blink), 1.5 * _tele_width())
			draw_arc(Vector2.ZERO, radius * t, 0, TAU, 32, Color(c, 0.5), 1.0)
		"orb":
			draw_circle(Vector2(0, -40 + sin(_time * 4.0) * 3.0), 4.0, color)
			draw_arc(Vector2(0, -40 + sin(_time * 4.0) * 3.0), 6.0, 0, TAU, 16, Color(color, 0.5), 1.0)
		"tele_rect":
			if solid:
				draw_rect(rect, Color(color, 0.45 * (1.0 - t * 0.5)))
			else:
				var blink: float = 0.15 + 0.2 * absf(sin(_time * 14.0))
				draw_rect(rect, Color(color, blink))
				draw_rect(rect, Color(color, 0.9), false, 1.0 * _tele_width())
				# 예고 시간이 줄어드는 것을 안쪽 막대로 보여 줌
				var fill: Rect2 = rect
				fill.size.x = rect.size.x * t
				if rect.position.x < 0.0:
					fill.position.x = rect.end.x - fill.size.x
				draw_rect(fill, Color(color, 0.25))
		"sprite":   # 그림 한 장이 잠깐 보였다 흐려짐 (열린 상자). 발밑 가운데가 원점
			if tex != null:
				var a: float = 1.0 if t < 0.6 else 1.0 - (t - 0.6) / 0.4
				draw_texture(tex, Vector2(-tex.get_width() / 2.0, -tex.get_height()), Color(1, 1, 1, a))
		"impact":
			var w: float = (3.0 if solid else 2.0) * width
			if t < 0.5:   # 속성 색 번짐 + 가운데 흰 섬광 (빠르게 작아짐)
				var k: float = 1.0 - t / 0.5
				draw_circle(Vector2.ZERO, radius * 0.8 * (0.6 + 0.4 * t), Color(color, 0.35 * k))
				draw_circle(Vector2.ZERO, radius * 0.5 * k, Color(1, 1, 1, k))
			for i: int in 8:
				var a: float = _angle + TAU * i / 8.0
				var dir: Vector2 = Vector2(cos(a), sin(a) * 0.7)
				var ln: float = radius * (0.5 if i % 2 == 1 else 1.0)
				draw_line(dir * ln * (0.2 + 0.8 * t), dir * ln * (0.5 + 0.7 * sqrt(t)), c, w)
			draw_arc(Vector2.ZERO, radius * (0.4 + 0.8 * t), 0, TAU, 20, Color(c, c.a * 0.6), w * 0.75)
		"breath_stream":
			_draw_breath(t)
		"shockwave":
			_draw_shockwave(t, c)
		"dust":
			for i: int in maxi(count, 6):
				var a: float = _angle + TAU * i / float(maxi(count, 6))
				var sp: float = radius * (0.5 + 0.5 * _hash(i))
				var p: Vector2 = Vector2(cos(a) * sp * sqrt(t), sin(a) * sp * 0.35 * sqrt(t) - 6.0 - 14.0 * t)
				draw_circle(p, (3.0 + 7.0 * t) * (0.7 + 0.6 * _hash(i + 7)), Color(color, 0.55 * (1.0 - t)))
		"crack":
			var grow: float = clampf(t / 0.2, 0.0, 1.0)
			var fade: float = 1.0 if t < 0.6 else 1.0 - (t - 0.6) / 0.4
			for i: int in maxi(count, 5):
				var a: float = _angle + TAU * i / float(maxi(count, 5)) + (_hash(i) - 0.5) * 0.6
				var pts: PackedVector2Array = [Vector2.ZERO]
				var seg: int = 4
				for j: int in seg:
					var r: float = radius * grow * float(j + 1) / seg * (0.7 + 0.3 * _hash(i * 3 + j))
					var jit: float = (_hash(i * 7 + j * 3) - 0.5) * 0.5
					pts.append(Vector2(cos(a + jit) * r, sin(a + jit) * r * 0.42))
				draw_polyline(pts, Color(0.1, 0.08, 0.1, 0.8 * fade), 2.0)
				draw_polyline(pts, Color(color, 0.7 * fade), 1.0)
		"flash":
			var k2: float = (1.0 - t) * (1.0 - t)
			draw_circle(Vector2.ZERO, radius * (0.6 + 0.4 * t), Color(color, 0.45 * k2))
			draw_circle(Vector2.ZERO, radius * 0.45 * (1.0 - t * 0.5), Color(1, 1, 1, 0.8 * k2))
		"gather":
			for i: int in maxi(count, 10):
				var a: float = _angle + TAU * i / float(maxi(count, 10))
				var u: float = fmod(_hash(i) + _time * 1.6, 1.0)
				var p: Vector2 = Vector2(cos(a), sin(a)) * radius * (1.0 - u)
				draw_line(p, p * 0.8, Color(color, 0.9 * u), 2.0)
			draw_circle(Vector2.ZERO, 2.0 + radius * 0.18 * t, Color(color, 0.7))
			draw_circle(Vector2.ZERO, 1.0 + radius * 0.08 * t, Color(1, 1, 1, 0.9))
		"roar":
			var st2: float = -PI * 0.45 if facing > 0 else PI * 0.55
			for j: int in 3:
				var u2: float = fmod(t * 2.5 + float(j) / 3.0, 1.0)
				draw_arc(Vector2.ZERO, 8.0 + radius * u2, st2, st2 + PI * 0.9, 14, Color(color, 0.8 * (1.0 - u2)), 2.0)
		"burst":
			for i: int in 6:
				var a: float = TAU * i / 6.0
				draw_line(Vector2(0, -20), Vector2(0, -20) + Vector2(cos(a), sin(a)) * radius * t, c, 2.0 * width)
		"spark":   # 등급 불꽃 파편: 사방으로 튀며 떨어짐
			for i: int in count:
				var a: float = _angle + TAU * i / maxf(count, 1)
				var sp: float = radius * (0.6 + 0.4 * fmod(float(i) * 0.618, 1.0))
				var p: Vector2 = Vector2(cos(a) * sp * t, -24.0 + sin(a) * sp * 0.6 * t + 30.0 * t * t)
				var s: float = 3.0 * (1.0 - t) + 1.0
				draw_colored_polygon(PackedVector2Array([p + Vector2(-s, 0), p + Vector2(0, -s * 1.6), p + Vector2(s, 0), p + Vector2(0, s)]), c)
		"glitter":   # 금빛 반짝이: 자리를 지키며 깜빡임
			for i: int in count:
				var h: float = fmod(float(i) * 0.7548 + _angle, 1.0)
				var p: Vector2 = Vector2((h - 0.5) * radius * 2.0, -10.0 - fmod(float(i) * 0.5698, 1.0) * radius * 1.4 - t * 12.0)
				var on: float = 1.0 if sin(_time * 18.0 + float(i) * 2.1) > -0.2 else 0.3
				var s2: float = 2.0 if i % 3 == 0 else 1.0
				draw_rect(Rect2(p - Vector2(s2, s2) * 0.5, Vector2(s2, s2)), Color(c, c.a * on))
				if i % 3 == 0:
					draw_line(p - Vector2(3, 0), p + Vector2(3, 0), Color(c, c.a * on * 0.7), 1.0)
					draw_line(p - Vector2(0, 3), p + Vector2(0, 3), Color(c, c.a * on * 0.7), 1.0)
		"label":   # 동료 스킬 이름: 머리 위로 떠올랐다 사라짐
			var font: Font = ThemeDB.fallback_font
			var fs: int = GameFonts.px(8)
			var a2: float = 1.0 if t < 0.7 else 1.0 - (t - 0.7) / 0.3
			var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pos2: Vector2 = Vector2(-tw / 2.0, -80.0 - t * 10.0)
			draw_string_outline(font, pos2, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, a2))
			draw_string(font, pos2, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(color, a2))
