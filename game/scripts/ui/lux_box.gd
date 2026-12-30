class_name LuxBox
extends StyleBox
## 달빛 금장 틀 (2026-12-30 인터페이스 새 디자인): 남색 그러데이션 + 가는 금테 두 줄 + 모서리 깎임.
## 그림 파일 없이 그려서 어느 해상도에서도 선명함. 만드는 곳은 UiKit.panel_box / button_box / selected_box / primary_box.

var top: Color = Color(0.09, 0.13, 0.27, 0.95)
var bottom: Color = Color(0.03, 0.05, 0.12, 0.96)
var line: Color = Color(0.79, 0.64, 0.35)
var line_width: float = 0.5
var inner: float = 0.0        # 안쪽 줄까지 거리 (0 = 없음)
var cut: float = 1.5          # 모서리를 깎는 크기
var gem: bool = false         # 위 가운데 금 마름모
var glow: float = 0.0         # 둘레 금빛 번짐 (고른 것·중요한 버튼)
var shade: float = 0.0        # 아래로 지는 그림자
var side_bar: float = 0.0     # 왼쪽 금 막대 너비 (고른 메뉴)
var fade_right: bool = false  # 바탕이 오른쪽으로 갈수록 투명 (고른 메뉴)


func _shape(r: Rect2, c: float) -> PackedVector2Array:
	var a: Vector2 = r.position
	var b: Vector2 = r.end
	var k: float = minf(c, minf(r.size.x, r.size.y) * 0.5)
	return PackedVector2Array([Vector2(a.x + k, a.y), Vector2(b.x - k, a.y), Vector2(b.x, a.y + k), Vector2(b.x, b.y - k),
			Vector2(b.x - k, b.y), Vector2(a.x + k, b.y), Vector2(a.x, b.y - k), Vector2(a.x, a.y + k)])


func _outline(to: RID, r: Rect2, c: float, col: Color, w: float) -> void:
	var p: PackedVector2Array = _shape(r, c)
	p.append(p[0])
	RenderingServer.canvas_item_add_polyline(to, p, PackedColorArray([col]), w, true)


func _draw(to: RID, rect: Rect2) -> void:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return
	if shade > 0.0:
		for i: int in 3:
			var s: Rect2 = Rect2(rect.position + Vector2(0, 1.0 + float(i)), rect.size).grow(float(i) * 0.7)
			RenderingServer.canvas_item_add_polygon(to, _shape(s, cut + 1.0), PackedColorArray([Color(0, 0, 0, shade / 3.0)]))
	if glow > 0.0:
		for i: int in 4:
			_outline(to, rect.grow(0.6 + float(i)), cut + float(i), Color(1.0, 0.85, 0.5, glow * (1.0 - float(i) / 4.0)), 1.2)
	var p: PackedVector2Array = _shape(rect, cut)
	var cols: PackedColorArray = PackedColorArray()
	for v: Vector2 in p:
		if fade_right:
			cols.append(Color(top, top.a * (1.0 - (v.x - rect.position.x) / rect.size.x)))
		else:
			cols.append(top.lerp(bottom, (v.y - rect.position.y) / rect.size.y))
	RenderingServer.canvas_item_add_polygon(to, p, cols)
	if line.a > 0.0:
		_outline(to, rect.grow(-line_width * 0.5), cut, line, line_width)
		if inner > 0.0 and rect.size.y > inner * 4.0:
			_outline(to, rect.grow(-inner), cut, Color(line, line.a * 0.4), 0.34)
	if side_bar > 0.0:
		RenderingServer.canvas_item_add_rect(to, Rect2(rect.position, Vector2(side_bar, rect.size.y)), Color(0.95, 0.86, 0.63))
	if gem:
		var c: Vector2 = Vector2(rect.get_center().x, rect.position.y)
		RenderingServer.canvas_item_add_polygon(to, PackedVector2Array([c + Vector2(0, -3.2), c + Vector2(3.2, 0), c + Vector2(0, 3.2), c + Vector2(-3.2, 0)]),
				PackedColorArray([Color(1.0, 0.95, 0.8), Color(0.9, 0.73, 0.4), Color(0.68, 0.49, 0.18), Color(0.95, 0.83, 0.55)]))
