class_name Projectile
extends Node2D
## 투사체 (풀에서 재사용, 동시 상한 60 — 기획서 9-4).
## position = 바닥 위치, height = 날아가는 높이. 맞았는지는 x 반경 + 깊이(y) 차이로 판정.

const FLY_HEIGHT: float = 34.0

var shooter: Node2D = null       # 쏜 쪽 (파티원 또는 몬스터)
var team: String = "party"       # party: 적을 맞힘 / enemy: 아군을 맞힘
var hit_params: Dictionary = {}  # stage.deal_hit에 넘길 값
var velocity: Vector2 = Vector2.ZERO
var radius: float = 10.0
var life: float = 1.0
var pierce: bool = false
var explode: float = 0.0
var lob: bool = false
var shape: String = "orb"
var color: Color = Color.WHITE
var height: float = FLY_HEIGHT
var _time: float = 0.0
var _hit: Array[Node2D] = []
var _done: bool = false


func setup(params: Dictionary) -> void:
	shooter = params.get("shooter", null)
	team = params.get("team", "party")
	hit_params = params.get("hit", {})
	position = params.get("pos", Vector2.ZERO)
	velocity = params.get("velocity", Vector2.ZERO)
	radius = float(params.get("radius", 10.0))
	life = float(params.get("life", 1.0))
	pierce = bool(params.get("pierce", false))
	explode = float(params.get("explode", 0.0))
	lob = bool(params.get("lob", false))
	shape = params.get("shape", "orb")
	color = params.get("color", Color.WHITE)
	height = FLY_HEIGHT
	_time = 0.0
	_hit.clear()
	_done = false
	activate()


func activate() -> void:
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


func deactivate() -> void:
	visible = false
	_done = true
	process_mode = Node.PROCESS_MODE_DISABLED


func is_finished() -> bool:
	return _done


func _physics_process(delta: float) -> void:
	if _done:
		return
	_time += delta
	position += velocity * delta
	if lob:
		# 포물선: 시간의 절반에서 가장 높음
		var t: float = clampf(_time / life, 0.0, 1.0)
		height = 10.0 + sin(t * PI) * 60.0
	var stage: Node = get_tree().get_first_node_in_group("stage")
	if stage == null:
		_done = true
		return
	if team == "enemy":
		if shooter == null or not is_instance_valid(shooter):
			_done = true
			return
		for ally: Node2D in stage.allies():
			if absf(ally.position.x - position.x) <= radius + 8.0 and absf(ally.position.y - position.y) <= stage.depth_tolerance:
				if not (ally as BeltActor).is_invulnerable():
					stage.enemy_attack(shooter, ally, float(hit_params.get("coef", 1.0)), hit_params)
					_done = true
					return
	elif not lob:
		for target: Node2D in stage.enemies():
			if _hit.has(target):
				continue
			# 2026-12-06: 몸 가장자리에 닿으면 맞음 (예전엔 몸 가운데 ±10px라 큰 보스는 몸 안까지 날아가야 맞았음)
			var mt: Monster = target as Monster
			var reach: float = radius + maxf(10.0, mt.body_half() if mt != null else 0.0)
			if absf(target.position.x - position.x) <= reach and absf(target.position.y - position.y) <= stage.depth_tolerance:
				_hit.append(target)
				if explode > 0.0:
					_explode(stage)
					return
				stage.deal_hit(shooter, target, hit_params)
				if not pierce:
					_done = true
					return
		# 화살·단검으로 상자·우리·화약통도 부숨 (기본 공격이 투사체인 직업, 2026-12-06)
		if not _done:
			for b: Breakable in stage.breakables:
				if b.is_dead or _hit.has(b):
					continue
				if absf(b.position.x - position.x) <= radius + 10.0 and absf(b.position.y - position.y) <= stage.depth_tolerance:
					_hit.append(b)
					stage.deal_hit(shooter, b, hit_params)
					if not pierce:
						_done = true
						return
	if _time >= life:
		if explode > 0.0:
			_explode(stage)
		_done = true
	queue_redraw()


func _explode(stage: Node) -> void:
	for target: Node2D in stage.enemies_in_circle(position, explode):
		stage.deal_hit(shooter, target, hit_params)
	stage.spawn_fx({"kind": "burst", "pos": position + Vector2(0, -height + 20), "radius": explode, "color": color, "life": 0.25})
	_done = true


func _draw() -> void:
	draw_circle(Vector2.ZERO, 3.0, Color(0, 0, 0, 0.3))
	var p: Vector2 = Vector2(0, -height)
	var dir: float = signf(velocity.x) if velocity.x != 0.0 else 1.0
	match shape:
		"arrow", "knife":
			draw_line(p - Vector2(10 * dir, 0), p + Vector2(4 * dir, 0), color, 2.0)
			draw_line(p + Vector2(4 * dir, 0), p + Vector2(0, -2), color, 1.0)
			draw_line(p + Vector2(4 * dir, 0), p + Vector2(0, 2), color, 1.0)
		"crescent":
			var start: float = -PI / 2.0 if dir > 0 else PI / 2.0
			draw_arc(p, radius, start, start + PI, 12, color, 2.0)
		"bomb":
			draw_circle(p, 4.0, color)
			draw_circle(p + Vector2(2, -4), 1.5, Color(1, 0.6, 0.2))
		_:
			draw_circle(p, 5.0, color)
			draw_circle(p, 3.0, Color(1, 1, 0.8))
