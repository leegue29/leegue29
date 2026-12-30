class_name CardBack
extends Control
## 카드 뒷면 (보상 카드를 뒤집어 놓은 모습). 그림이 없어 도형으로 그림: 테두리 무늬 + 가운데 탑·용 문양.

const INK: Color = Color(0.95, 0.8, 0.5)       # 금색 문양
const INK_DIM: Color = Color(0.85, 0.68, 0.32, 0.35)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size).grow(-5)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([Color(0.11, 0.17, 0.42), Color(0.11, 0.17, 0.42), Color(0.03, 0.045, 0.14), Color(0.03, 0.045, 0.14)]))
	draw_rect(r, INK_DIM, false, 0.7)
	draw_rect(r.grow(-4), INK_DIM, false, 0.7)
	# 대각선 격자 무늬
	var step: float = 10.0
	var x: float = r.position.x - r.size.y
	while x < r.end.x:
		var a: Vector2 = Vector2(maxf(x, r.position.x), r.position.y + maxf(0.0, r.position.x - x))
		var b: Vector2 = Vector2(minf(x + r.size.y, r.end.x), r.position.y + minf(r.size.y, r.end.x - x))
		draw_line(a, b, Color(1, 1, 1, 0.05), 0.7, true)
		x += step
	# 가운데: 탑(마름모) + 양쪽 날개
	var c: Vector2 = size / 2.0
	var tower: PackedVector2Array = [c + Vector2(0, -26), c + Vector2(14, 0), c + Vector2(0, 26), c + Vector2(-14, 0)]
	draw_colored_polygon(tower, Color(0.07, 0.11, 0.3))
	draw_polyline(tower + PackedVector2Array([tower[0]]), INK, 1.0, true)
	draw_circle(c, 5.0, INK)
	for s: float in [-1.0, 1.0]:
		var wing: PackedVector2Array = [c + Vector2(14 * s, -4), c + Vector2(30 * s, -16), c + Vector2(26 * s, 0), c + Vector2(34 * s, 6), c + Vector2(14 * s, 4)]
		draw_polyline(wing, INK, 0.8, true)
	# 모서리 장식
	for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		draw_circle(corner + (c - corner).normalized() * 9.0, 2.0, INK)
