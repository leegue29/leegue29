class_name Campfire
extends Node2D
## 모닥불 (기획서 1-3 빙결 '모닥불에서 해제', 4-3 21층 '눈보라 속 모닥불').
## 곁(타원 radius)에 선 아군은 빙결 스택·얼어붙음이 풀림. 장작 그림(tuning floors.campfire.texture, 2026-12-05) 위에
## 일렁이는 불꽃·불티·따뜻한 빛을 도형으로 겹침. 그림이 없으면 장작도 도형.
## 놓는 자리·반경은 tuning floors.campfires / floors.campfire, 효과는 FloorStage._update_campfires().

const DRAW_SCALE: float = 2.2   # 캐릭터(64~80px) 곁에서 보이도록 불을 키워 그림
var radius: float = 40.0
var tex: Texture2D = null   # 장작 그림 (실제 픽셀 크기로 그림, DRAW_SCALE을 되돌려서)
var _time: float = 0.0


func _ready() -> void:
	scale = Vector2(DRAW_SCALE, DRAW_SCALE)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	# 바닥의 따뜻한 빛 (발밑 타원)
	var glow: float = 0.18 + 0.05 * sin(_time * 7.0)
	var r: float = radius / DRAW_SCALE   # 빛 크기 = 실제 효과 반경
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, r, Color(1.0, 0.55, 0.2, glow * 0.6))
	draw_circle(Vector2.ZERO, r * 0.55, Color(1.0, 0.65, 0.3, glow))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 장작
	if tex != null:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / DRAW_SCALE)
		var ts: Vector2 = HdArt.size_of(tex)
		HdArt.draw(self, tex, Vector2(-ts.x / 2.0, -ts.y * 0.8))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_rect(Rect2(-9, -3, 18, 4), Color(0.35, 0.2, 0.1))
		draw_rect(Rect2(-6, -5, 12, 3), Color(0.45, 0.27, 0.13))
	# 불꽃 세 겹 (높이가 일렁임)
	for i: int in 3:
		var h: float = 14.0 - i * 4.0 + 2.0 * sin(_time * (9.0 + i * 3.0) + i)
		var w: float = 7.0 - i * 2.0
		var col: Color = [Color(1.0, 0.35, 0.1), Color(1.0, 0.65, 0.15), Color(1.0, 0.95, 0.6)][i]
		draw_colored_polygon(PackedVector2Array([Vector2(-w, -4), Vector2(w, -4), Vector2(sin(_time * 6.0 + i) * 1.5, -4 - h)]), col)
	# 불티
	for k: int in 3:
		var t: float = fmod(_time * 0.8 + k * 0.33, 1.0)
		draw_rect(Rect2(sin(k * 2.1 + _time) * 5.0, -8.0 - t * 22.0, 1, 1), Color(1, 0.7, 0.3, 1.0 - t))
