class_name SkillFx
extends Node2D
## 스킬 연출 (풀에서 재사용). 아직 이펙트 그림이 없어서 도형으로 그림.
## kind: ring(퍼지는 원), slash(초승달 베기), pillar(빛기둥), cross(십자), bolt(번개 선),
##       trail(잔상 선), telegraph(낙하 예고 원), orb(따라다니는 구슬), burst(작은 터짐),
##       tele_rect(보스 공격 예고 사각형, solid=true면 실제 공격 범위 표시),
##       impact(타격 효과: 흰 섬광 + 속성 색 불꽃 줄기 + 고리, solid=true면 리더 것이라 굵게)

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
