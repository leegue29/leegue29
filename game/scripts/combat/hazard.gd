class_name Hazard
extends Node2D
## 바닥 장판 (독구름·거미줄·포자 등). 풀에서 재사용. 일정 간격으로 안에 있는 아군에게 피해·상태이상.
## params = {owner, radius, duration, tick_coef, status, extra_status, color}

var owner_monster: Node2D = null
var radius: float = 40.0
var duration: float = 5.0
var tick_coef: float = 0.2
var status: Array = []
var extra_status: Array = []
var color: Color = Color(0.5, 0.9, 0.4)
var _time: float = 0.0
var _tick_time: float = 0.0
var _tick: float = 0.5


func setup(owner: Node2D, pos: Vector2, params: Dictionary, tick: float) -> void:
	owner_monster = owner
	position = pos
	radius = float(params.get("radius", 40))
	duration = float(params.get("duration", 5))
	tick_coef = float(params.get("tick_coef", 0.2))
	status = params.get("status", [])
	extra_status = params.get("extra_status", [])
	color = Color.html(params.get("color", "80e060"))
	_tick = tick
	_time = 0.0
	_tick_time = 0.0
	activate()


func activate() -> void:
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


func deactivate() -> void:
	visible = false
	owner_monster = null
	process_mode = Node.PROCESS_MODE_DISABLED


func is_finished() -> bool:
	return _time >= duration


func _physics_process(delta: float) -> void:
	_time += delta
	_tick_time += delta
	if _tick_time >= _tick:
		_tick_time -= _tick
		var stage: Node = get_tree().get_first_node_in_group("stage")
		if stage == null or owner_monster == null or not is_instance_valid(owner_monster):
			return
		for a: Node2D in stage.allies():
			if stage.in_ellipse(a.position, position, radius):
				stage.enemy_attack(owner_monster, a, tick_coef, {"knockback": 0.0, "stagger": 0.0, "status": status, "no_flinch": true})
				if extra_status.size() >= 2:
					(a as Player).try_apply_status(extra_status[0], int(extra_status[1]))
	queue_redraw()


func _draw() -> void:
	var fade: float = clampf((duration - _time) / 0.5, 0.0, 1.0) * clampf(_time / 0.3, 0.0, 1.0)
	var pts: PackedVector2Array = []
	for i: int in 24:
		var a: float = TAU * i / 24.0
		pts.append(Vector2(cos(a) * radius, sin(a) * radius * 0.45))
	draw_colored_polygon(pts, Color(color, 0.28 * fade))
	pts.append(pts[0])
	draw_polyline(pts, Color(color, 0.6 * fade), 1.0)
