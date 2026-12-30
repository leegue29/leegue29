class_name SkillFx
extends Node2D
## 스킬 연출 (풀에서 재사용). 2026-12-29부터 손그림 연속 그림(assets/hd/fx)이 있는 종류는 그림으로, 없으면 도형으로 그림.
## sheet = 필살기 전용 그림. 나머지 종류와 그림의 짝·크기는 tuning fx_sheets.kinds, 흑백 그림은 fx_tint.gdshader가 color로 물들임.
## 보스 공격 예고(telegraph·tele_rect)는 판정 범위를 보여 주는 것이라 그림으로 바꾸지 않음.
## kind: ring(퍼지는 원), slash(초승달 베기), pillar(빛기둥), cross(십자), bolt(번개 선),
##       trail(잔상 선), telegraph(낙하 예고 원), orb(따라다니는 구슬), burst(작은 터짐),
##       tele_rect(보스 공격 예고 사각형, solid=true면 실제 공격 범위 표시),
##       impact(타격 효과: 흰 섬광 + 속성 색 불꽃 줄기 + 고리, solid=true면 리더 것이라 굵게)
##       보스 스킬 (2026-12-06): breath_stream(입에서 points[1]까지 뿜는 입자, radius=퍼짐), shockwave(바닥 충격파 + 튀는 파편),
##       dust(먼지 뭉치), crack(바닥 균열), flash(섬광), gather(입자가 모여 듦 = 힘 모으기), roar(포효 음파)
##       전직 갈래 연출 (2026-12-08, 어느 스킬에 붙일지는 tuning advance.skill_fx): blade_rain(하늘에서 검·화살 낙하,
##       solid=true면 화살), clock(시계 문양 원, solid=true면 바늘이 거꾸로), x_slash(X자 베기), banner(깃발),
##       dome(빛의 반구), aim_line(앞쪽 조준선 + 과녁), leaf_swirl(잎·바람 소용돌이), tri_orbit(불·얼음·번개 구슬 공전),
##       portal(심연의 문 소용돌이)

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
var sheet: String = ""      # 연속 그림 이름 (assets/hd/fx)
var ground: float = 0.82     # 그 그림에서 바닥 선 높이 (칸 위에서부터 비율)
var _pic: Dictionary = {}   # 이 종류에 짝지은 그림 설정 (tuning fx_sheets.kinds). 비면 도형

const TINT: ShaderMaterial = preload("res://scripts/combat/fx_tint.tres")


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
	sheet = String(params.get("sheet", ""))
	ground = float(params.get("ground", 0.82))
	material = null
	_pic = {} if sheet != "" else kind_cfg(kind, life)
	if not _pic.is_empty():
		sheet = String(_pic["sheet"])
		life = maxf(life, float(_pic.get("min_life", 0.0)))
		if bool(_pic.get("tint", true)):
			material = TINT
			color.v = maxf(color.v, float(_pic.get("min_v", 0.0)))   # 어두운 색은 밝혀서 (심지만 하얗게 뜨지 않게)
		else:
			color = Color.WHITE
	texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if sheet != "":
		tex = sheet_texture(sheet)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	activate()


## 종류에 짝지은 그림 설정. 그림이 없거나 오래 떠 있는 표시(max_life 넘음)면 빈 칸 → 도형
static func kind_cfg(k: String, life_sec: float = 0.0) -> Dictionary:
	var e: Dictionary = DataDB.get_tuning().get("fx_sheets", {}).get("kinds", {}).get(k, {})
	if e.is_empty() or life_sec > float(e.get("max_life", 99.0)) or sheet_texture(String(e["sheet"])) == null:
		return {}
	return e


## 연속 그림의 i번째 칸을 rect에 그림
static func draw_cell(item: CanvasItem, id: String, i: int, r: Rect2, c: Color) -> void:
	var t: Texture2D = sheet_texture(id)
	var m: Dictionary = HdArt.info("fx/" + id)
	var cols: int = int(m.get("cols", 3))
	var cell: Vector2 = t.get_size() / Vector2(cols, int(m.get("rows", 4)))
	item.draw_texture_rect_region(t, r, Rect2(Vector2(i % cols, i / cols) * cell, cell), c)


static var _sheets: Dictionary = {}


## 층을 나갈 때 비움 (그래픽 메모리)
static func clear_sheets() -> void:
	_sheets.clear()


## 연속 그림 불러오기 (한 번 부른 것은 들고 있음 — 전투 중 끊김 방지로 층 시작 때 미리 부름)
static func sheet_texture(id: String) -> Texture2D:
	if not _sheets.has(id):
		var p: String = "res://assets/hd/fx/%s.png" % id
		_sheets[id] = load(p) if ResourceLoader.exists(p) else null
	return _sheets[id]


## 여러 스킬이 함께 쓰는 흑백 그림과 투사체 그림
static func preload_common() -> void:
	var cfg: Dictionary = DataDB.get_tuning().get("fx_sheets", {})
	for k: String in cfg.get("kinds", {}):
		if bool(cfg["kinds"][k].get("tint", true)):
			sheet_texture(String(cfg["kinds"][k]["sheet"]))
	if cfg.has("shots"):
		sheet_texture(String(cfg["shots"]["sheet"]))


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


## 하늘에서 검(또는 화살)이 radius 폭 안으로 차례로 꽂힘. 원점 = 바닥 가운데
func _draw_blade_rain(t: float) -> void:
	var n: int = maxi(count, 8)
	for i: int in n:
		var start: float = _hash(i) * 0.5                    # 칼마다 떨어지기 시작하는 때 (0~0.5)
		var u: float = clampf((t - start) / 0.25, 0.0, 1.0)  # 0 = 하늘, 1 = 꽂힘
		if t < start:
			continue
		var x: float = (_hash(i + 20) - 0.5) * radius * 2.0
		var y: float = (_hash(i + 40) - 0.5) * 24.0
		var tip: Vector2 = Vector2(x, y - 150.0 * (1.0 - u))
		var fade: float = 1.0 if t < 0.8 else (1.0 - t) / 0.2
		var col: Color = Color(color, fade)
		if u < 1.0:   # 떨어지는 동안 위로 긴 잔상
			draw_line(tip + Vector2(0, -34), tip + Vector2(0, -12), Color(color, 0.35 * fade), 3.0 * width)
		var ln: float = 16.0 if solid else 22.0
		draw_line(tip + Vector2(0, -ln), tip, Color(0.1, 0.1, 0.15, 0.7 * fade), 4.0 * width)
		draw_line(tip + Vector2(0, -ln), tip, Color(1, 1, 1, fade).lerp(col, 0.4), 2.0 * width)
		if solid:   # 화살: 깃
			draw_line(tip + Vector2(-3, -ln), tip + Vector2(0, -ln + 4), col, 1.5)
			draw_line(tip + Vector2(3, -ln), tip + Vector2(0, -ln + 4), col, 1.5)
		else:       # 검: 손잡이 가로대
			draw_line(tip + Vector2(-5, -ln + 5), tip + Vector2(5, -ln + 5), col, 2.0)
		if u >= 1.0 and t - start < 0.4:   # 꽂힌 순간 작은 섬광
			var k: float = 1.0 - (t - start - 0.25) / 0.15
			draw_circle(tip, 6.0 * clampf(k, 0.0, 1.0), Color(1, 1, 1, 0.8 * clampf(k, 0.0, 1.0)))


## 시계 문양: 눈금 12개 + 두 바늘이 돎 (solid면 거꾸로 = 시간 역행). 납작하게 그려 바닥에 깔린 듯
func _draw_clock(t: float, c: Color) -> void:
	var grow: float = clampf(t / 0.15, 0.0, 1.0)
	var r: float = radius * (0.4 + 0.6 * grow)
	var cy: float = -r * 0.5
	draw_circle(Vector2(0, cy), r, Color(color, 0.12 * c.a))
	draw_arc(Vector2(0, cy), r, 0, TAU, 40, c, 2.0 * width)
	draw_arc(Vector2(0, cy), r * 0.85, 0, TAU, 32, Color(c, c.a * 0.5), 1.0 * width)
	for i: int in 12:
		var a: float = TAU * i / 12.0
		var d: Vector2 = Vector2(cos(a), sin(a))
		draw_line(Vector2(0, cy) + d * r * 0.72, Vector2(0, cy) + d * r * (0.85 if i % 3 else 0.62), c, 1.5 * width)
	var spin: float = (-1.0 if solid else 1.0) * _time * 6.0
	draw_line(Vector2(0, cy), Vector2(0, cy) + Vector2(cos(spin - PI / 2), sin(spin - PI / 2)) * r * 0.75, Color(1, 1, 1, c.a), 2.0 * width)
	draw_line(Vector2(0, cy), Vector2(0, cy) + Vector2(cos(spin / 12.0 - PI / 2), sin(spin / 12.0 - PI / 2)) * r * 0.5, Color(1, 1, 1, c.a), 3.0 * width)
	draw_circle(Vector2(0, cy), 2.5, Color(1, 1, 1, c.a))


## 깃발: 장대 + 바람에 펄럭이는 천 (radius = 장대 높이)
func _draw_banner(t: float, c: Color) -> void:
	var rise: float = clampf(t / 0.15, 0.0, 1.0)
	var h: float = radius * rise
	var dir: float = float(facing)
	draw_line(Vector2.ZERO, Vector2(0, -h), Color(0.35, 0.25, 0.15, c.a), 3.0)
	draw_circle(Vector2(0, -h), 2.5, Color(1, 0.85, 0.4, c.a))
	var pts: PackedVector2Array = []
	var w: float = radius * 0.6
	for j: int in 6:
		var u: float = j / 5.0
		pts.append(Vector2(dir * w * u, -h + 2.0 + sin(_time * 10.0 - u * 4.0) * 3.0 * u))
	for j: int in range(5, -1, -1):
		var u: float = j / 5.0
		pts.append(Vector2(dir * w * u, -h + radius * 0.4 + sin(_time * 10.0 - u * 4.0) * 3.0 * u))
	draw_colored_polygon(pts, Color(color, c.a * 0.9))
	draw_polyline(pts, Color(1, 0.85, 0.4, c.a), 1.0)


## 심연의 문: 납작한 소용돌이 고리 여러 겹이 돌며 안쪽은 어두움
func _draw_portal(t: float, c: Color) -> void:
	var open: float = clampf(t / 0.2, 0.0, 1.0)
	var close: float = 1.0 if t < 0.8 else (1.0 - t) / 0.2
	var r: float = radius * open * close
	draw_set_transform(Vector2(0, -r * 0.3), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, r, Color(0.05, 0.0, 0.08, 0.75 * c.a))
	for j: int in 4:
		var rr: float = r * (1.0 - j * 0.2)
		var st: float = _time * (3.0 + j) * (1.0 if j % 2 == 0 else -1.0)
		draw_arc(Vector2.ZERO, rr, st, st + PI * 1.3, 24, Color(color.lightened(j * 0.1), c.a * (0.9 - j * 0.15)), 2.5 * width)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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


## 짝지은 그림으로 그림. 설정: k = 그림 폭 / (radius×2), w = 고정 폭, cy = 원점이 놓이는 높이 비율, dy = 옮김,
## line = 두 점을 잇는 종류 (max_h = 굵기 상한, loop = [처음, 끝] 칸을 되풀이)
func _draw_pic(t: float) -> void:
	var n: int = 12
	var i: int = mini(int(t * n), n - 1)
	var c: Color = Color(color, color.a * (1.0 - clampf((t - 0.85) / 0.15, 0.0, 1.0)))
	if bool(_pic.get("line", false)):
		if points.size() < 2:
			return
		if _pic.has("loop"):   # 브레스: 뿜기 시작 → 가운데 칸 되풀이 → 끊김
			var a: int = int(_pic["loop"][0])
			var b: int = int(_pic["loop"][1])
			var sec: float = _time * float(_pic.get("fps", 14.0))
			var left: float = (life - _time) * float(_pic.get("fps", 14.0))
			i = int(sec) if sec < a else a + int(sec - a) % (b - a + 1)
			if left < n - 1 - b:
				i = clampi(n - 1 - int(left), b + 1, n - 1)
		for s: int in points.size() - 1:
			var d: Vector2 = points[s + 1] - points[s]
			var len: float = d.length() / 0.94
			var h: float = minf(len * 9.0 / 16.0, float(_pic.get("max_h", 999.0)))
			if _pic.has("loop"):
				h = maxf(radius * 2.0 * float(_pic.get("k", 1.0)), 40.0)
			# 왼쪽을 향하면 위아래를 뒤집어 그림이 거꾸로 서지 않게
			draw_set_transform(points[s], d.angle(), Vector2(1.0, -1.0 if d.x < 0.0 else 1.0))
			draw_cell(self, sheet, (i + s) % n if _pic.get("vary", false) and i < 8 else i, Rect2(-len * 0.03, -h * 0.5, len, h), c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var w: float = float(_pic.get("w", radius * 2.0 * float(_pic.get("k", 1.0))))
	var h2: float = w * 9.0 / 16.0
	if facing < 0:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
	draw_cell(self, sheet, i, Rect2(-w / 2.0, float(_pic.get("dy", 0.0)) - h2 * float(_pic.get("cy", 0.5)), w, h2), c)


## 연속 그림(assets/hd/fx/<이름>.png) 한 칸을 지금 시각에 맞춰 그림. 발밑(바닥 선)이 원점, radius = 가로 절반
func _draw_sheet(t: float) -> void:
	if tex == null:
		return
	var w: float = radius * 2.0
	var h: float = w * 9.0 / 16.0
	var a: float = 1.0 - clampf((t - 0.85) / 0.15, 0.0, 1.0)
	if facing < 0:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
	draw_cell(self, sheet, mini(int(t * 12.0), 11), Rect2(-w / 2.0, -h * ground, w, h), Color(color, a))


func _draw() -> void:
	var t: float = clampf(_time / maxf(life, 0.001), 0.0, 1.0)
	var c: Color = color
	c.a = 1.0 - t * t
	if not _pic.is_empty():
		_draw_pic(t)
		return
	match kind:
		"sheet":
			_draw_sheet(t)
		"ring", "aura":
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
			if Projectile.draw_shot(self, "orb", color, Vector2(0, -40 + sin(_time * 4.0) * 3.0), 1.0, 0.8):
				return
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
				var ts: Vector2 = HdArt.size_of(tex)
				HdArt.draw(self, tex, Vector2(-ts.x / 2.0, -ts.y), Color(1, 1, 1, a))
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
		"blade_rain":
			_draw_blade_rain(t)
		"clock":
			_draw_clock(t, c)
		"banner":
			_draw_banner(t, c)
		"portal":
			_draw_portal(t, c)
		"x_slash":   # 두 대각선이 차례로 그어짐 (몸통 높이)
			var u1: float = clampf(t / 0.3, 0.0, 1.0)
			var u2: float = clampf((t - 0.15) / 0.3, 0.0, 1.0)
			var r3: float = radius
			var o: Vector2 = Vector2(0, -26)
			for pair: Array in [[Vector2(-r3, -r3), Vector2(r3, r3), u1], [Vector2(r3, -r3), Vector2(-r3, r3), u2]]:
				var a0: Vector2 = o + (pair[0] as Vector2) * 0.8
				var a1: Vector2 = a0.lerp(o + (pair[1] as Vector2) * 0.8, float(pair[2]))
				if float(pair[2]) > 0.0:
					draw_line(a0, a1, Color(color, c.a * 0.5), 6.0 * width)
					draw_line(a0, a1, Color(1, 1, 1, c.a), 2.0 * width)
		"dome":   # 빛의 반구 (납작한 반원 + 옅은 채움)
			var g: float = clampf(t / 0.15, 0.0, 1.0)
			var r4: float = radius * g
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.8))
			draw_arc(Vector2.ZERO, r4, PI, TAU, 32, c, 2.5 * width)
			draw_arc(Vector2.ZERO, r4 * 0.9, PI, TAU, 28, Color(1, 1, 1, c.a * 0.5), 1.0 * width)
			var poly: PackedVector2Array = [Vector2(r4, 0)]
			for j: int in 17:
				var a: float = PI + PI * j / 16.0
				poly.append(Vector2(cos(a), sin(a)) * r4)
			draw_colored_polygon(poly, Color(color, 0.15 * c.a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))   # 바닥에 깔린 납작한 고리
			draw_arc(Vector2.ZERO, r4, 0, TAU, 32, Color(c, c.a * 0.6), 1.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"aim_line":   # 앞쪽 조준선 (점점 진해짐) + 끝의 과녁
			var k: float = clampf(t / 0.7, 0.0, 1.0)
			var e: Vector2 = Vector2(radius * facing, -28)
			draw_line(Vector2(0, -28), e, Color(color, 0.25 + 0.6 * k), 1.0 + 1.5 * k)
			draw_arc(e, 8.0 - 3.0 * k, 0, TAU, 16, Color(color, 0.5 + 0.5 * k), 1.5)
			draw_line(e + Vector2(-10, 0), e + Vector2(10, 0), Color(color, 0.6 * k), 1.0)
			draw_line(e + Vector2(0, -10), e + Vector2(0, 10), Color(color, 0.6 * k), 1.0)
		"leaf_swirl":   # 잎·바람 조각이 돌며 올라감
			for i: int in maxi(count, 10):
				var a: float = _angle + TAU * i / float(maxi(count, 10)) + _time * 7.0
				var lift: float = fmod(_hash(i) + t, 1.0)
				var p: Vector2 = Vector2(cos(a) * radius, sin(a) * radius * 0.35 - 6.0 - lift * 40.0)
				var d: Vector2 = Vector2(-sin(a), cos(a) * 0.35).normalized() * 4.0
				draw_line(p - d, p + d, Color(color, c.a * (1.0 - lift * 0.6)), 2.5 * width)
				draw_circle(p + d, 1.2, Color(1, 1, 1, c.a * 0.7))
		"tri_orbit":   # 불·얼음·번개 구슬 3개가 머리 위를 돎
			for i: int in 3:
				var a: float = _time * 6.0 + TAU * i / 3.0
				var p: Vector2 = Vector2(cos(a) * radius, -46.0 + sin(a) * radius * 0.35)
				var oc: Color = [Color(1, 0.45, 0.2), Color(0.5, 0.8, 1), Color(1, 0.95, 0.4)][i]
				draw_circle(p, 6.0, Color(oc, 0.4 * c.a))
				draw_circle(p, 3.5, Color(oc, c.a))
				draw_circle(p, 1.5, Color(1, 1, 1, c.a))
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
