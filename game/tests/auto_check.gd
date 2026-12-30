extends Node
## 자동 전투 + 반복 + 빠름 점검 (기획서 3-5). 실제 게임처럼 층 씬을 현재 씬으로 바꿔서 돌림.
## 이 노드는 씬이 바뀌어도 남도록 루트에 붙어서 지켜봄.
## 실행: godot --headless --path . --fixed-fps 60 res://tests/auto_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves_auto/).

const REPEAT: int = 3
const TIME_LIMIT: float = 600.0

var _floors_seen: int = 0
var _last_stage: Node = null
var _fast_seen: bool = false
var _auto_leader_seen: bool = false
var _time: float = 0.0
var _fails: int = 0


func _ready() -> void:
	SaveManager.use_dir("user://test_saves_auto/")
	SaveManager.delete_slot(1)
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	p["roster"] = []
	for id: String in ["fighter", "mage", "dwarf", "paladin", "elf"]:
		var c: Dictionary = Collection.add_char(id, "B")
		Collection.add_char_exp(c, 20000)
		var cls: String = Collection.class_of(id)
		Collection.equip(int(c["uid"]), int(Collection.add_item(DataDB.get_tuning()["class_weapon"][cls], "B")["uid"]))
		p["roster"].append(c["uid"])
	p["cleared"]["2"] = true
	p["highest"] = 2
	GameState.run = {"speed": 2.0, "auto": true, "repeat": REPEAT, "repeat_left": REPEAT, "results": []}
	GameState.current_floor = 2
	_reparent_and_go.call_deferred()


func _reparent_and_go() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	get_tree().change_scene_to_file("res://scenes/stages/floor.tscn")


func _ok(cond: bool, text: String) -> void:
	print("[AutoCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _process(delta: float) -> void:
	_time += delta
	var scene: Node = get_tree().current_scene
	if scene is FloorStage:
		if scene != _last_stage:
			_last_stage = scene
			_floors_seen += 1
			print("[AutoCheck] 층 시작 %d번째 (repeat_left %d)" % [_floors_seen, int(GameState.run.get("repeat_left", 0))])
		var st: FloorStage = scene as FloorStage
		if Engine.physics_ticks_per_second == 120 and st._base_time_scale >= 2.0:
			_fast_seen = true
		if st.auto_battle and st.leader != null and st.leader.controlled:
			_auto_leader_seen = true
	elif scene != null and scene.name == "Lobby":
		_ok(_floors_seen == REPEAT, "자동 반복 %d번 (기대 %d)" % [_floors_seen, REPEAT])
		_ok(_fast_seen, "빠름: 시간 2배 + 물리 120틱")
		_ok(_auto_leader_seen, "자동 전투: 리더도 AI가 조작")
		_ok(Engine.physics_ticks_per_second == 60 and is_equal_approx(Engine.time_scale, 1.0), "로비로 오면 속도 원래대로")
		var coins: int = Claw.coins(Claw.NORMAL)
		_ok(coins == int(Claw.cfg()["start_coins"]) + REPEAT * int(Claw.cfg()["coins_repeat"]), "반복 중 뽑기코인이 쌓임 (%d개)" % coins)
		_ok(int(SaveManager.load_slot(1).get("materials", {}).get(Claw.COINS[Claw.NORMAL], 0)) == coins, "반복 중 자동 저장됨")
		_finish()
	if _time > TIME_LIMIT:
		_ok(false, "시간 초과 (층 %d번)" % _floors_seen)
		_finish()


func _finish() -> void:
	print("[AutoCheck] 결과: 실패 %d개" % _fails)
	SaveManager.use_dir(SaveManager.SAVE_DIR)
	set_process(false)
	get_tree().quit(0 if _fails == 0 else 1)
