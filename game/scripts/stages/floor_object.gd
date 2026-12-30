class_name FloorObject
extends Node2D
## 층 전용 바닥 오브젝트 (기획서 5-2 섹터 1 '핵심 내용'). 칠 수 없는 것들만 — 부수는 불타는 수레는 Breakable(cart).
##  - poison_pool(11층 독 지대): 곁에 서면 독
##  - trap(12층 함정 해체): 밟으면 한 번 터짐. 파티에 씨프가 있으면 미리 해체됨(armed = false, 금화 보너스)
##  - trace(8층 실종 주민의 흔적): 리더가 다가가면 이야기 한 줄
## 놓는 자리·수치는 tuning floors.objects, 효과는 FloorStage._update_floor_objects().
## 함정·흔적은 그림(tuning floors.object_textures, FloorStage가 tex에 넣음), 그림이 없거나 독 웅덩이면 도형으로 그림.

var kind: String = ""
var cfg: Dictionary = {}
var radius: float = 20.0
var armed: bool = true       # trap: 아직 안 터졌고 해체도 안 됨 / trace: 아직 안 읽음
var tex: Texture2D = null    # 그림 (발밑 가운데가 원점)
var _time: float = 0.0


func setup(k: String, c: Dictionary, pos: Vector2) -> void:
	kind = k
	cfg = c
	radius = float(c.get("radius", 20.0))
	position = pos


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	match kind:
		"poison_pool":
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, radius, Color(0.35, 0.75, 0.2, 0.45))
			draw_circle(Vector2.ZERO, radius * 0.6, Color(0.45, 0.9, 0.25, 0.4 + 0.1 * sin(_time * 3.0)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i: int in 3:   # 올라오는 거품
				var t: float = fmod(_time * 0.7 + i * 0.33, 1.0)
				draw_circle(Vector2((i - 1) * radius * 0.4, -t * 10.0), 1.5 + i * 0.5, Color(0.6, 1.0, 0.4, 1.0 - t))
		"trap":
			var a: float = 0.9 if not armed or bool(cfg.get("_visible", false)) else 0.35   # 씨프가 없으면 흐리게 (자세히 보면 피할 수 있게)
			if tex != null:   # 해체·터진 함정은 회색으로
				var tint: Color = Color(1, 1, 1, a) if armed else Color(0.5, 0.5, 0.5, 0.6)
				var ts: Vector2 = HdArt.size_of(tex)
				HdArt.draw(self, tex, Vector2(-ts.x / 2.0, -ts.y * 0.7), tint)
				return
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, radius * 0.8, Color(0.35, 0.3, 0.25, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var col: Color = Color(0.75, 0.75, 0.8, a) if armed else Color(0.5, 0.5, 0.5, 0.6)
			for i: int in 4:
				var x: float = -radius * 0.5 + i * radius * 0.33
				var h: float = 6.0 if armed else 2.0
				draw_line(Vector2(x, 0), Vector2(x, -h), col, 2.0)
		"trace":
			if not armed:
				return
			var glow: float = 0.5 + 0.4 * sin(_time * 4.0)
			if tex != null:
				var ts: Vector2 = HdArt.size_of(tex)
				HdArt.draw(self, tex, Vector2(-ts.x / 2.0, -ts.y))
				draw_circle(Vector2(0, -ts.y - 6.0), 2.5, Color(1, 1, 0.7, glow))   # 반짝임
				return
			draw_rect(Rect2(-6, -8, 12, 8), Color(0.85, 0.8, 0.65))   # 떨어진 쪽지·짐 꾸러미
			draw_line(Vector2(-4, -5), Vector2(4, -5), Color(0.4, 0.35, 0.3), 1.0)
			draw_circle(Vector2(0, -16), 2.5, Color(1, 1, 0.7, glow))   # 반짝임
