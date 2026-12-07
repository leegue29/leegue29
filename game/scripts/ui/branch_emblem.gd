class_name BranchEmblem
extends Control
## 전직 갈래 문장 (전직기획 1장 '표시'): 카드 이름 옆·출진 칸에 작은 문장. 그림 없이 코드로 그림.
## 갈래 A = 마름모, B = 원. 색은 tuning advance.emblem_colors[전직 id]

var advance_id: String = ""
var _color: Color = Color.WHITE
var _branch: String = "A"


static func make(adv_id: String, size: float = 10.0) -> BranchEmblem:
	var e: BranchEmblem = BranchEmblem.new()
	e.advance_id = adv_id
	e.custom_minimum_size = Vector2(size, size)
	e.size = Vector2(size, size)
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hex: String = String(DataDB.get_tuning().get("advance", {}).get("emblem_colors", {}).get(adv_id, "ffffff"))
	e._color = Color.html(hex)
	e._branch = String(DataDB.get_advance(adv_id).get("branch", "A"))
	e.tooltip_text = TranslationServer.translate("ADV_" + adv_id.to_upper())
	return e


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 0.5
	if _branch == "A":
		var outer: PackedVector2Array = [c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]
		draw_colored_polygon(outer, Color(0.08, 0.06, 0.05))
		var k: float = r - 1.5
		var inner: PackedVector2Array = [c + Vector2(0, -k), c + Vector2(k, 0), c + Vector2(0, k), c + Vector2(-k, 0)]
		draw_colored_polygon(inner, _color)
		draw_circle(c, maxf(1.0, k * 0.3), _color.lightened(0.6))
	else:
		draw_circle(c, r, Color(0.08, 0.06, 0.05))
		draw_circle(c, r - 1.5, _color)
		draw_circle(c, maxf(1.0, (r - 1.5) * 0.35), _color.lightened(0.6))
