class_name WeatherOverlay
extends CanvasLayer
## 눈보라 (22층 '시야 제한', 기획서 5-2): 화면 전체에 눈발 + 리더 주변만 밝고 나머지는 하얗게 가림.
## 눈송이는 미리 만든 점 목록을 매 프레임 옮겨서 그림 (전투 중 노드를 만들지 않음).
## 강풍(37층)일 때는 눈발 대신 바람 줄무늬를 그림.

const VIEW: Vector2 = Vector2(640, 360)
const FLAKES: int = 90

var center: Vector2 = VIEW / 2.0       # 화면 좌표, 리더 위치
var clear_radius: float = 150.0
var fog: float = 0.0                   # 0이면 안개 없음
var snow: bool = true
var wind: float = 0.0                  # 강풍 세기(-1~1), 줄무늬 방향

var _fog_rect: ColorRect
var _mat: ShaderMaterial
var _drawer: Node2D
var _flakes: PackedVector3Array = PackedVector3Array()   # x, y, 속도
var _time: float = 0.0

const FOG_SHADER: String = """
shader_type canvas_item;
uniform vec2 center = vec2(320.0, 180.0);
uniform float radius = 150.0;
uniform float strength = 0.7;
void fragment() {
	vec2 p = UV * vec2(640.0, 360.0);
	float d = length((p - center) * vec2(1.0, 1.4));
	float a = smoothstep(radius * 0.55, radius, d) * strength;
	COLOR = vec4(0.88, 0.93, 1.0, a);
}
"""


func _ready() -> void:
	layer = 5   # 전투 화면 위, HUD(10) 아래
	_fog_rect = ColorRect.new()
	_fog_rect.size = VIEW
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = FOG_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_fog_rect.material = _mat
	add_child(_fog_rect)
	_drawer = Node2D.new()
	_drawer.draw.connect(_draw_particles)
	add_child(_drawer)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	for i: int in FLAKES:
		_flakes.append(Vector3(rng.randf() * VIEW.x, rng.randf() * VIEW.y, rng.randf_range(0.6, 1.4)))
	_apply()


func setup(cfg: Dictionary) -> void:
	fog = float(cfg.get("fog", 0.0))
	clear_radius = float(cfg.get("clear_radius", 150.0))
	snow = bool(cfg.get("snow", true))
	_apply()


func _apply() -> void:
	if _fog_rect == null:
		return
	_fog_rect.visible = fog > 0.0
	_mat.set_shader_parameter("radius", clear_radius)
	_mat.set_shader_parameter("strength", fog)


func _process(delta: float) -> void:
	_time += delta
	_mat.set_shader_parameter("center", center)
	var drift: float = -40.0 + wind * 260.0
	for i: int in _flakes.size():
		var f: Vector3 = _flakes[i]
		f.x = fposmod(f.x + (drift + sin(_time * 1.3 + i) * 12.0) * f.z * delta, VIEW.x)
		f.y = fposmod(f.y + 55.0 * f.z * delta, VIEW.y)
		_flakes[i] = f
	_drawer.queue_redraw()


func _draw_particles() -> void:
	if snow:
		for f: Vector3 in _flakes:
			var c: Color = Color(1, 1, 1, 0.55 + 0.3 * (f.z - 0.6))
			_drawer.draw_rect(Rect2(Vector2(roundf(f.x), roundf(f.y)), Vector2.ONE * (2.0 if f.z > 1.1 else 1.0)), c)
	if absf(wind) > 0.05:
		for i: int in 24:
			var f: Vector3 = _flakes[i]
			var len: float = 30.0 * absf(wind) * f.z
			_drawer.draw_line(Vector2(f.x, f.y), Vector2(f.x - len * signf(wind), f.y), Color(1, 1, 1, 0.35), 1.0)
