class_name BossRig
extends RefCounted
## 보스 부위 움직임 (목·팔·꼬리·날개…): config/boss_rigs.json의 부위를 boss_rig.gdshader로 휘게 함.
## Boss가 매 프레임 update(상태, 패턴 종류)를 부르면 역할별 자세표로 각도를 따라가고, 가만히 있을 때는 흔들림을 더함.
## 그림이 rigs 표에 없으면 아무것도 안 함(셰이더도 안 붙임).

const CONFIG: String = "res://config/boss_rigs.json"
const SHADER: Shader = preload("res://scripts/enemies/boss_rig.gdshader")
const MAX_PARTS: int = 6

static var _cfg: Dictionary = {}

var active: bool = false
var tex_size: Vector2 = Vector2(160, 160)
var _sprite: Sprite2D = null
var _mat: ShaderMaterial = null
var _rig: Dictionary = {}
var _parts: Array[Dictionary] = []
var _clock: float = 0.0
var amp_mult: float = 1.0   # 흔들림 배율 (분노 모드에서 커짐)


static func config() -> Dictionary:
	if _cfg.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
		_cfg = parsed if parsed is Dictionary else {"rigs": {}, "roles": {}, "follow": {}}
	return _cfg


static func has_rig(key: String) -> bool:
	return (config()["rigs"] as Dictionary).has(key)


## 그림 키(예: bosses/boss_green_dragon)에 맞는 부위를 붙임
func attach(sprite: Sprite2D, key: String) -> void:
	_sprite = sprite
	_rig = config()["rigs"].get(key, {})
	active = not _rig.is_empty() and sprite.texture != null
	if not active:
		sprite.material = null
		return
	tex_size = HdArt.size_of(sprite.texture)   # 부위 좌표는 옛 그림 칸 기준. 새 그림은 같은 자리에 촘촘하게 그린 것
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	sprite.material = _mat
	_parts = []
	_clock = randf() * 10.0
	amp_mult = 1.0
	_mat.set_shader_parameter("rage", 0.0)   # 풀에서 다시 쓸 때 분노 꺼 둠
	var roles: Dictionary = config()["roles"]
	for p: Dictionary in _rig.get("parts", []):
		if _parts.size() >= MAX_PARTS:
			break
		var role_cfg: Dictionary = roles.get(String(p["role"]), {})
		var idle: Dictionary = (role_cfg.get("idle", {}) as Dictionary).duplicate()
		idle.merge(p.get("idle", {}), true)
		_parts.append({"role": String(p["role"]), "cfg": role_cfg, "idle": idle,
				"pivot": Vector2(float(p["pivot"][0]), float(p["pivot"][1])), "tip": Vector2(float(p["tip"][0]), float(p["tip"][1])),
				"radius": float(p["radius"]), "feather": float(p.get("feather", 10.0)), "angle": 0.0, "stretch": 1.0})
	var segs: PackedVector4Array = []
	for pt: Dictionary in _parts:
		segs.append(Vector4(pt["pivot"].x, pt["pivot"].y, pt["tip"].x, pt["tip"].y))
	_pad(segs)
	_mat.set_shader_parameter("tex_size", tex_size)
	_mat.set_shader_parameter("smooth_art", sprite.texture.resource_path.begins_with(HdArt.HD_ROOT))
	_mat.set_shader_parameter("part_count", _parts.size())
	_mat.set_shader_parameter("part_seg", segs)
	update(0.0, "idle", "", 0.0, 0.0)


## 분노 모드 불꽃 테두리 (0이면 끔)
func set_rage(amount: float, color: Color) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("rage", amount)
	_mat.set_shader_parameter("glow_color", color)


func detach() -> void:
	if _sprite != null:
		_sprite.material = null
	active = false


## mode: idle(다가가기·쉬기) · windup(예고) · attack(실행) · down(그로기)
## kind: 패턴 종류, timer: 지금 상태가 된 뒤 시간, interval: 콤보 타격 간격(휘두르기 반복)
func update(delta: float, mode: String, kind: String, timer: float, interval: float) -> void:
	if not active:
		return
	_clock += delta
	var k: float = 1.0 - exp(-float(config()["follow"].get(mode, 6.0)) * delta) if delta > 0.0 else 1.0
	var shapes: PackedVector4Array = []
	var waves: PackedVector4Array = []
	for pt: Dictionary in _parts:
		var c: Dictionary = pt["cfg"]
		var target: float = 0.0
		var st: float = 1.0
		match mode:
			"windup":
				target = _pick(c.get("windup", {}), kind)
			"attack":
				target = _pick(c.get("attack", {}), kind)
				if bool((c.get("swing", {}) as Dictionary).get(kind, false)) and interval > 0.0:
					# 타격마다 뒤로 젖혔다 내려침 (0→1→0 삼각파)
					var ph: float = fmod(timer / interval, 1.0)
					target = lerpf(_pick(c.get("windup", {}), kind), target, 1.0 - absf(1.0 - 2.0 * ph))
				st = _pick(c.get("stretch", {}), kind, 1.0)
			"down":
				target = float(c.get("down", 0.0))
		pt["angle"] = lerpf(float(pt["angle"]), target, k)
		pt["stretch"] = lerpf(float(pt["stretch"]), st, k)
		var idle: Dictionary = pt["idle"]
		var w: float = TAU * float(idle.get("freq", 0.5))
		if pt["role"] == "wing" and mode == "windup" and kind == "dive":
			w *= 3.0   # 날아오를 때 날갯짓
		var amp: float = amp_mult * float(idle.get("amp", 0.0)) * (0.35 if mode == "attack" else (0.5 if mode == "down" else 1.0))
		var a_deg: float = float(pt["angle"]) + amp * sin(_clock * w + TAU * float(idle.get("phase", 0.0)))
		shapes.append(Vector4(float(pt["radius"]), float(pt["feather"]), deg_to_rad(a_deg), deg_to_rad(float(idle.get("wave", 0.0)))))
		waves.append(Vector4(_clock * w * 1.3, float(idle.get("k", 0.0)), float(pt["stretch"]), 0.0))
	_pad(shapes)
	_pad(waves)
	_mat.set_shader_parameter("part_shape", shapes)
	_mat.set_shader_parameter("part_wave", waves)


static func _pick(table: Variant, kind: String, fallback: float = 0.0) -> float:
	if not table is Dictionary:
		return fallback
	var t: Dictionary = table
	if t.has(kind):
		return float(t[kind])
	return float(t.get("default", fallback))


static func _pad(arr: PackedVector4Array) -> void:
	while arr.size() < MAX_PARTS:
		arr.append(Vector4(0, 0, 1, 1))


## 그림 픽셀 → 보스 노드 기준 좌표 (발밑 원점). flip_h는 같은 칸 안에서 그림만 뒤집음(offset은 그대로)
func point_local(px: Vector2, facing: int) -> Vector2:
	if _sprite == null:
		return Vector2.ZERO
	var x: float = _sprite.offset.x - tex_size.x / 2.0 + (tex_size.x - px.x if facing < 0 else px.x)
	var y: float = _sprite.offset.y - tex_size.y / 2.0 + px.y
	return Vector2(x, y) * _sprite.scale + _sprite.position


## 브레스·포효가 나오는 자리 (rigs의 mouth, 없으면 그림 위쪽 가운데)
func mouth_local(facing: int) -> Vector2:
	var m: Array = _rig.get("mouth", [tex_size.x * 0.75, tex_size.y * 0.45])
	return point_local(Vector2(float(m[0]), float(m[1])), facing)
