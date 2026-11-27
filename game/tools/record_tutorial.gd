extends Node
## 조작 튜토리얼 녹화: config/tutorial_video.json의 ops대로 실제 게임 장면에 키 입력을 흉내 내고, Godot 영상 저장으로 녹화.
## 자막·키 안내는 녹화하지 않음 (재생할 때 지금 언어·키 설정으로 겹쳐 그림).
## 실행 (game 폴더에서, 창 모드):
##   godot --path . --resolution 640x360 --fixed-fps 30 --write-movie assets/video/tutorial.ogv res://tools/record_tutorial.tscn

const CONFIG: String = "res://config/tutorial_video.json"

var _cfg: Dictionary
var _stage: FloorStage
var _ops: Array = []
var _releases: Array = []   # [끝나는 시각, 동작]
var _frame: int = 0


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")   # 진짜 저장에 손대지 않음
	GameState.profile = {}
	_cfg = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	_ops = Array(_cfg["ops"]).duplicate()
	_ops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["at"]) < float(b["at"]))
	GameState.current_floor = int(_cfg["floor"])
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = int(_cfg["floor"])
	_stage.auto_waves = false
	_stage.roster_override = Array(_cfg["roster"])
	_stage.fallback_level_override = int(_cfg["level"])
	add_child(_stage)
	_stage._hints = []   # 게임 안 안내 문구는 끄고 재생 화면 자막으로
	_stage.incoming_damage_mult = float(_cfg["incoming_damage_mult"])


func _process(_delta: float) -> void:
	_frame += 1
	var t: float = float(_frame) / float(_cfg["fps"])
	for r: Array in _releases.duplicate():
		if t >= float(r[0]):
			Input.action_release(String(r[1]))
			_releases.erase(r)
	while not _ops.is_empty() and t >= float(_ops[0]["at"]):
		_run(_ops.pop_front(), t)
	if _frame % 15 == 0 and OS.get_cmdline_user_args().has("--trace"):
		print("t=%.1f leader=%s x=%.0f cam=%.0f enemies=%d" % [t, _stage.leader.class_id, _stage.leader.position.x, _stage._camera.position.x, _stage.enemies().size()])
	if t >= float(_cfg["length"]):
		get_tree().quit()


func _run(op: Dictionary, t: float) -> void:
	var leader: Player = _stage.leader
	match String(op["op"]):
		"hold":
			Input.action_press(String(op["action"]))
			_releases.append([t + float(op["for"]), String(op["action"])])
		"tap":
			Input.action_press(String(op["action"]))
			_releases.append([t + 2.0 / float(_cfg["fps"]), String(op["action"])])
		"spawn":
			var pos: Vector2 = leader.position + Vector2(float(op["dx"]), float(op["dy"]))
			pos.y = clampf(pos.y, _stage.band.x + 4.0, _stage.band.y - 4.0)
			var cam_x: float = _stage._camera.position.x   # 싸움 화면 가운데 (오른쪽 상태 화면 제외). 화면 밖에 나오지 않게
			var half: float = FloorStage.VIEW_W / 2.0 - 40.0
			pos.x = clampf(pos.x, cam_x - half, cam_x + half)
			_stage.spawn_monster_at(pos, int(op["hp"]))
		"ult":
			leader.ult = 100.0
		"hurt":
			leader.hp = int(float(leader.max_hp) * float(op["ratio"]))
		"auto":
			_stage.auto_battle = true
			_stage._hud.set_run_state(false, true)
