extends Node
## 끊김 찾기 (2026-12-06): 자동사냥 장면을 띄우고, 한 프레임이 25ms를 넘으면 그 순간을 출력.
## 셰이더 파이프라인 컴파일 수(캔버스·그리기·특수화)와 새로 불러온 리소스·노드 수 변화도 같이.
## 실행: godot --path . res://tools/hitch_probe.tscn -- --floors=20 --curve   (자동사냥 인수 그대로)

var _last_us: int = 0
var _t0_us: int = 0
var _prev: Dictionary = {}
const MON: Dictionary = {
	"pipe_canvas": Performance.PIPELINE_COMPILATIONS_CANVAS,
	"pipe_draw": Performance.PIPELINE_COMPILATIONS_DRAW,
	"pipe_spec": Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
	"pipe_surface": Performance.PIPELINE_COMPILATIONS_SURFACE,
	"resources": Performance.OBJECT_RESOURCE_COUNT,
	"nodes": Performance.OBJECT_NODE_COUNT,
	"tex_mem_mb": Performance.RENDER_TEXTURE_MEM_USED,
}


var _ap: Node
var _prev_state: String = ""
var _frame_ms: Array = []   # 프레임 안에서 오래 걸린 단계 (아래 _time_* 참고)


func _ready() -> void:
	_ap = (load("res://tests/autoplay.tscn") as PackedScene).instantiate()
	add_child(_ap)
	_t0_us = Time.get_ticks_usec()
	_last_us = _t0_us
	_prev = _snap()


func _snap() -> Dictionary:
	var d: Dictionary = {}
	for k: String in MON:
		d[k] = Performance.get_monitor(MON[k])
	return d


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = (now - _last_us) / 1000.0
	_last_us = now
	var cur: Dictionary = _snap()
	var st: String = _state()
	if ms > 25.0:
		var diff: Array = []
		for k: String in cur:
			var dv: float = float(cur[k]) - float(_prev[k])
			if k == "tex_mem_mb":
				dv /= 1048576.0
			if absf(dv) > 0.0:
				diff.append("%s %+.1f" % [k, dv])
		print("[Hitch] %.2fs 프레임 %.1fms | %s | 전: %s | 지금: %s" % [(now - _t0_us) / 1000000.0, ms, ", ".join(diff), _prev_state, st])
	_prev = cur
	_prev_state = st


## 이 프레임의 상태 요약: 리더, 살아 있는 아군, 보스 HP·패턴, 화면 위 효과 수, 시간 배율(히트스톱)
func _state() -> String:
	var s: Variant = _ap.get("_stage")
	if s == null or not is_instance_valid(s):
		return "-"
	var stage: FloorStage = s
	var lead: String = stage.leader.class_id if stage.leader != null else "-"
	var alive: int = stage.allies().size()
	var b: String = "-"
	for n: Node in stage.get_tree().get_nodes_in_group("boss"):
		b = "hp %d%% %s" % [roundi(100.0 * float(n.get("hp")) / maxf(1.0, float(n.get("max_hp")))), str(n.get("_pattern_kind") if n.get("_pattern_kind") != null else "")]
	return "리더 %s 생존 %d 보스 %s ts %.2f" % [lead, alive, b, Engine.time_scale]
