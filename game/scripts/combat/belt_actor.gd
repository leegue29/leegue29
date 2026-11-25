class_name BeltActor
extends Node2D
## 벨트스크롤 등장인물 공통 부분.
## - 노드 position = 바닥(발밑) 위치. x는 좌우, y는 깊이. y_sort로 그리기 순서가 정해짐.
## - 점프 높이는 z로 따로 두고, 그림(body)만 위로 올림. 그림자는 바닥에 남음.
## - 공격 판정: Hitbox/Hurtbox(Area2D) 겹침 + 깊이(y) 차이 허용 범위 둘 다 확인.

signal died(actor: BeltActor)

const LAYER_PLAYER_HURT: int = 1
const LAYER_ENEMY_HURT: int = 2

var max_hp: int = 1
var hp: int = 1
var defense: float = 0.0
var facing: int = 1          # 1 = 오른쪽, -1 = 왼쪽
var z: float = 0.0           # 바닥에서 높이 (위가 +)
var z_velocity: float = 0.0
var invulnerable_until: float = 0.0
var is_dead: bool = false
var clock: float = 0.0       # 이 캐릭터의 게임 시간(초). 히트스톱·배속에 맞춰 흐름
var depth_tolerance: float = 12.0

var body: Node2D             # 그림 묶음 (z만큼 위로 올라감)
var hurtbox: Area2D
var hitbox: Area2D
var _hitbox_shape: CollisionShape2D
var _hit_this_swing: Array[BeltActor] = []
var _shadow_size: Vector2 = Vector2(13, 4)


func setup_body(hurt_size: Vector2, hurt_layer: int, hit_mask: int) -> void:
	depth_tolerance = float(DataDB.get_tuning().get("depth_tolerance", 12))
	body = Node2D.new()
	body.name = "Body"
	add_child(body)

	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = hurt_layer
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.set_meta("actor", self)
	var hurt_shape: CollisionShape2D = CollisionShape2D.new()
	var hurt_rect: RectangleShape2D = RectangleShape2D.new()
	hurt_rect.size = hurt_size
	hurt_shape.shape = hurt_rect
	hurt_shape.position = Vector2(0, -hurt_size.y / 2.0)
	hurtbox.add_child(hurt_shape)
	body.add_child(hurtbox)

	hitbox = Area2D.new()
	hitbox.name = "Hitbox"
	hitbox.collision_layer = 0
	hitbox.collision_mask = hit_mask
	hitbox.monitorable = false
	_hitbox_shape = CollisionShape2D.new()
	_hitbox_shape.shape = RectangleShape2D.new()
	_hitbox_shape.disabled = true
	hitbox.add_child(_hitbox_shape)
	body.add_child(hitbox)


## rect = [앞쪽 x 시작, 발밑 기준 y(위가 -), 너비, 높이]
func open_hitbox(rect: Array) -> void:
	var w: float = float(rect[2])
	var h: float = float(rect[3])
	(_hitbox_shape.shape as RectangleShape2D).size = Vector2(w, h)
	_hitbox_shape.position = Vector2((float(rect[0]) + w / 2.0) * facing, float(rect[1]) + h / 2.0)
	_hitbox_shape.set_deferred("disabled", false)
	_hit_this_swing.clear()


func close_hitbox() -> void:
	_hitbox_shape.set_deferred("disabled", true)


## 열린 히트박스에 새로 닿은 상대 목록 (깊이 차이까지 확인, 한 번 휘두를 때 한 번만)
func collect_hits() -> Array[BeltActor]:
	var result: Array[BeltActor] = []
	if _hitbox_shape.disabled:
		return result
	for area: Area2D in hitbox.get_overlapping_areas():
		var target: BeltActor = area.get_meta("actor", null) as BeltActor
		if target == null or target == self or target.is_dead or _hit_this_swing.has(target):
			continue
		if absf(target.position.y - position.y) > depth_tolerance:
			continue
		_hit_this_swing.append(target)
		result.append(target)
	return result


func is_invulnerable() -> bool:
	return is_dead or clock < invulnerable_until


func set_invulnerable(seconds: float) -> void:
	invulnerable_until = maxf(invulnerable_until, clock + seconds)


func update_body_height() -> void:
	body.position.y = -roundf(z)


func set_facing(dir: int) -> void:
	if dir != 0:
		facing = signi(dir)


## 피격 처리는 자식이 구현 (hit = {damage, crit, knockback, knockdown, from_x})
func receive_hit(_hit: Dictionary) -> void:
	pass


func _draw() -> void:
	# 바닥 그림자 (높이 올라갈수록 작고 옅게)
	var t: float = clampf(1.0 - z / 120.0, 0.4, 1.0)
	var points: PackedVector2Array = []
	for i: int in 16:
		var a: float = TAU * i / 16.0
		points.append(Vector2(cos(a) * _shadow_size.x * t, sin(a) * _shadow_size.y * t))
	draw_colored_polygon(points, Color(0, 0, 0, 0.35 * t))
