extends Node
## 6직업 스킬 30개 점검. 직업마다 앞에 허수아비 3마리를 세우고 스킬을 하나씩 써서 효과가 났는지 본다.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/skill_check.tscn
## 통과 조건: 모든 스킬이 피해·상태이상·버프·회복·반격 중 기대한 효과를 냄.

const CLASSES: Array[String] = ["fighter", "paladin", "elf", "dwarf", "mage", "thief"]
const SLOTS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]
const WAIT_FRAMES: int = 150
const DUMMY_HP: int = 1000000

var _stage: FloorStage
var _dummies: Array[Monster] = []
var _queue: Array = []          # [파티원, 칸]
var _current: Array = []
var _frames: int = 0
var _before: Dictionary = {}
var _results: Array[String] = []
var _fails: int = 0


func _ready() -> void:
	# 스킬 4(25레벨, B 등급부터)까지 다 쓰도록 이 테스트에서만 파티를 25레벨 B 등급으로 (메모리에서만 바꿈)
	var party_cfg: Dictionary = DataDB.get_tuning()["party"]
	party_cfg["fallback_level"] = 25
	party_cfg["fallback_grade"] = "B"
	var scene: PackedScene = load("res://scenes/stages/floor.tscn")
	_stage = scene.instantiate() as FloorStage
	_stage.auto_waves = false
	_stage.roster_override = CLASSES.duplicate()
	# -- --advance=A 또는 B: 직업마다 그 갈래로 전직해서 상위 스킬·필살기 점검 (전직기획 v1)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--advance="):
			party_cfg["fallback_level"] = 25   # 전직 패시브는 기본 패시브(15)가 열려야
			party_cfg["fallback_grade"] = "S"
			for row: Dictionary in DataDB.get_table("class_advance"):
				if row["branch"] == arg.trim_prefix("--advance="):
					_stage.advance_override[row["class"]] = row["id"]
	add_child(_stage)
	for p: Player in _stage.party:
		p.controls_enabled = false
		for slot: String in SLOTS:
			_queue.append([p, slot])
	for i: int in 3:
		var m: Monster = _stage.spawn_monster_at(Vector2(-500, 300), DUMMY_HP)
		m.ai_enabled = false
		_dummies.append(m)


func _physics_process(_delta: float) -> void:
	if _current.is_empty():
		if _queue.is_empty():
			_finish()
			return
		_current = _queue.pop_front()
		_prepare(_current[0], _current[1])
		_frames = 0
		return
	_frames += 1
	for m: Monster in _dummies:   # 짧은 상태이상(기절 1.5초)도 놓치지 않게 기다리는 동안 본 것을 모음
		for s: String in m.status.list():
			_before["seen"][s] = true
	if _frames == 2:
		var p: Player = _current[0]
		if not p.try_skill(_current[1]):
			_record(false, "시전 실패")
			_current = []
	elif _frames == 20 and Skills.cfg((_current[0] as Player).skills[_current[1]]["id"]).get("kind", "") == "counter":
		_counter_probe()
	elif _frames == 22 and _shot_dir() != "":
		var p: Player = _current[0]
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_shot_dir(), p.class_id, _current[1]])
	elif _frames >= WAIT_FRAMES:
		_check()
		_current = []


func _prepare(p: Player, slot: String) -> void:
	# 시전자만 화면 가운데에, 나머지는 멀리 비켜 둠
	for q: Player in _stage.party:
		q.position = Vector2(60, 270 + 15 * q.party_index) if q != p else Vector2(200, 300)
		q.status.clear_all()
		q.buffs.clear()
		q.counter = {}
		q.hp = q.max_hp / 2   # 회복 확인용
	p.set_facing(1)
	p.mp = p.max_mp
	p.ult = 100.0
	for s: String in p.cooldowns:
		p.cooldowns[s] = 0.0
	p._to_idle()
	for i: int in _dummies.size():
		var m: Monster = _dummies[i]
		m.spawn("1", Vector2(230 + i * 34, 300), 1)
		m.max_hp = DUMMY_HP
		m.hp = DUMMY_HP
		m.ai_enabled = false
		m.status.clear_all()
	_before = {"hp": _dummy_hp(), "ally_hp": _ally_hp(), "seen": {}}


## 반격 자세가 열려 있는 동안 앞에서 한 대 맞혀 봄
func _counter_probe() -> void:
	var p: Player = _current[0]
	var attacker: Monster = _dummies[0]
	var hp_before: int = p.hp
	p.receive_hit({"damage": 50, "element": "physical", "from_x": attacker.position.x, "knockback": 0.0,
			"stagger": 20, "attacker": attacker})
	_before["probe_taken"] = hp_before - p.hp


## 화면 캡처 (창 모드에서만): ... res://tests/skill_check.tscn -- --shots=폴더
func _shot_dir() -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			return arg.trim_prefix("--shots=")
	return ""


func _dummy_hp() -> int:
	var s: int = 0
	for m: Monster in _dummies:
		s += m.hp
	return s


func _ally_hp() -> int:
	var s: int = 0
	for q: Player in _stage.party:
		s += q.hp
	return s


func _check() -> void:
	var p: Player = _current[0]
	var slot: String = _current[1]
	var id: String = p.skills[slot]["id"]
	var kind: String = Skills.cfg(id).get("kind", "")
	var dmg: int = _before["hp"] - _dummy_hp()
	var statuses: Array = (_before["seen"] as Dictionary).keys()
	for m: Monster in _dummies:
		for s: String in m.status.list():
			if not statuses.has(s):
				statuses.append(s)
	var ok: bool = false
	var detail: String = ""
	match kind:
		"buff":
			ok = p.has_buff(id)
			detail = "버프 %s" % ("있음" if ok else "없음")
		"heal":
			var healed: int = _ally_hp() - _before["ally_hp"]
			ok = healed > 0
			detail = "회복 %d" % healed
		"counter":
			var countered: int = _before["hp"] - _dummy_hp()
			ok = int(_before.get("probe_taken", -1)) == 0 and countered > 0
			detail = "반격 피해 %d, 받은 피해 %d" % [countered, int(_before.get("probe_taken", -1))]
		_:
			var st: Array = Skills.cfg(id).get("status", [])
			ok = dmg > 0 or (Skills.cfg(id).get("no_damage", false) and not statuses.is_empty())
			if ok and st.size() >= 2 and not statuses.has(st[0]) and not (st[0] == "freeze" and statuses.has("frozen")):
				ok = false
				detail = "상태이상 %s 안 걸림. " % st[0]
			detail += "피해 %d" % dmg
	if not statuses.is_empty():
		detail += ", 상태 %s" % ",".join(statuses)
	_record(ok, "%s/%s %s: %s" % [p.class_id, slot, id, detail])


func _record(ok: bool, text: String) -> void:
	if not ok:
		_fails += 1
		if not _current.is_empty() and not text.contains("/"):
			text = "%s/%s: %s" % [(_current[0] as Player).class_id, _current[1], text]
	_results.append("%s %s" % ["OK  " if ok else "FAIL", text])


func _finish() -> void:
	for line: String in _results:
		print("[SkillCheck] " + line)
	print("[SkillCheck] 결과: %d개 중 %d개 실패" % [_results.size(), _fails])
	Engine.time_scale = 1.0
	get_tree().quit(0 if _fails == 0 else 1)
