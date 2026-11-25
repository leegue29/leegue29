extends Node
## 새로 시작해서 실제처럼 성장하며 층을 올라가는 테스트 (6단계).
## 봇이 리더를 조작하고, 층을 깨면 카드를 고르고(캐릭터 우선), 새 캐릭터는 명단 빈칸에, 좋은 장비는 바로 장착,
## 같은 캐릭터가 2장이면 합성, 경험치팩은 바로 씀. 지면 그 층을 다시 (최대 retry번).
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/campaign_check.tscn -- --class=fighter --to=10
## 실제 저장은 건드리지 않음 (user://test_saves/).

const TIME_LIMIT: float = 300.0

var _class: String = "fighter"
var _to: int = 10
var _retry: int = 5   # 한 층을 몇 번까지 다시 할지 (7-9 이후 9·10층에서 1~2번 다시 하는 일이 있어 5번)
var _floor: int = 1
var _tries: int = 0
var _stage: FloorStage
var _time: float = 0.0
var _tick: int = 0
var _log: Array[String] = []
var _fails: int = 0
var _waiting: String = ""


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--class="):
			_class = arg.trim_prefix("--class=")
		elif arg.begins_with("--to="):
			_to = int(arg.trim_prefix("--to="))
	SaveManager.use_dir("user://test_saves/")
	SaveManager.delete_slot(1)
	GameState.new_profile(GameState.Difficulty.NORMAL, _class)
	GameState.run = {"speed": 1.0, "auto": false, "repeat": 1, "repeat_left": 1, "pick": "character", "results": []}
	_start_floor()


func _start_floor() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	Engine.time_scale = 1.0
	_time = 0.0
	_waiting = ""
	GameState.current_floor = _floor
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = _floor
	add_child(_stage)
	_stage._card_screen.finished.connect(func(_p: Array) -> void: _waiting = "menu")


func _physics_process(_delta: float) -> void:
	if _stage == null or _stage.leader == null:
		return
	_time += 1.0 / 60.0
	match _stage.phase:
		FloorStage.Phase.CLEAR:
			_release()
			if _waiting == "" and _stage._card_screen._root.visible and not _stage._card_screen._buttons.is_empty():
				_waiting = "picking"
				var cards: Array = _stage._card_screen._cards
				for k: int in _stage._card_screen._picks:
					var best: int = CardRewards.auto_pick(cards, "character")
					_stage._card_screen._on_card(best)
					cards = cards.duplicate()
			elif _waiting == "" and _stage._card_screen._root.visible and _stage._card_screen._buttons.is_empty():
				# 카드 전 선택지 (33층 분기·23층 용병): 첫 번째를 고름
				var b: Button = _first_button(_stage._card_screen._root)
				if b != null:
					print("[Campaign] %d층 선택지: %s" % [_floor, b.text])
					b.pressed.emit()
			elif _waiting == "menu":
				_after_clear(true)
			return
		FloorStage.Phase.OVER:
			_release()
			_after_clear(false)
			return
	if _time > TIME_LIMIT:
		_after_clear(false)
		return
	_drive(_stage.leader)


func _first_button(n: Node) -> Button:
	for c: Node in n.get_children():
		if c is Button:
			return c
		var b: Button = _first_button(c)
		if b != null:
			return b
	return null


func _after_clear(ok: bool) -> void:
	var p: Dictionary = GameState.profile
	var members: Array[String] = []
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		members.append("%s%s Lv%d" % [c["id"], c["grade"], int(c["level"])])
	var line: String = "%s %2d층 %-13s %5.1fs 시도%d 생존 %d/%d | 금화 %d 보유 %d | %s" % [
		"OK  " if ok else "FAIL", _floor, _stage.plan["type"], _time, _tries + 1, _stage.allies().size(), _stage.party.size(),
		int(p["gold"]), p["chars"].size() + p["items"].size(), ", ".join(members)]
	print("[Campaign] " + line)
	_log.append(line)
	_manage()
	if ok:
		_floor += 1
		_tries = 0
	else:
		_tries += 1
		if _tries >= _retry:
			_fails += 1
			_finish("%d층에서 %d번 실패" % [_floor, _retry])
			return
	if _floor > _to:
		_finish("목표 %d층까지 클리어" % _to)
		return
	_start_floor()


## 사람이 로비에서 할 만한 정리: 명단 채우기, 합성, 경험치팩, 장비 장착
func _manage() -> void:
	var p: Dictionary = GameState.profile
	# 같은 캐릭터 2장 → 합성 (높은 레벨을 대상으로)
	var changed: bool = true
	while changed:
		changed = false
		for a: Dictionary in p["chars"]:
			for b: Dictionary in p["chars"]:
				if a["uid"] != b["uid"] and a["id"] == b["id"] and a["grade"] == b["grade"] and int(a["level"]) >= int(b["level"]):
					if Fusion.apply(a, b, true)["ok"]:
						changed = true
						break
			if changed:
				break
	# 명단: 등급·레벨 높은 순으로 직업 캐릭터 먼저, 최대 5명
	var chars: Array = p["chars"].duplicate()
	chars.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = Grades.step(a["grade"]) * 100 + int(a["level"]) + (0 if Collection.is_sub(a["id"]) else 1000)
		var sb: int = Grades.step(b["grade"]) * 100 + int(b["level"]) + (0 if Collection.is_sub(b["id"]) else 1000)
		return sa > sb)
	p["roster"] = []
	for c: Dictionary in chars.slice(0, 5):
		p["roster"].append(int(c["uid"]))
	# 경험치팩은 리더에게
	for size: String in ["S", "M", "L"]:
		while int(p["packs"].get("char_" + size, 0)) > 0 and not p["roster"].is_empty():
			Fusion.use_pack(Collection.char_by_uid(int(p["roster"][0])), true, "char_" + size)
	# 장비: 칸마다 등급 높은 것 장착
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		for slot: String in Collection.SLOTS:
			var best: Dictionary = {}
			for it: Dictionary in p["items"]:
				if Collection.item_slot(it["kind"]) == slot and Collection.can_equip(c, it) and int(it.get("owner", 0)) == 0:
					if best.is_empty() or Grades.step(it["grade"]) > Grades.step(best["grade"]):
						best = it
			var cur: Dictionary = Collection.equipped(int(uid), slot)
			if not best.is_empty() and (cur.is_empty() or Grades.step(best["grade"]) > Grades.step(cur["grade"])):
				Collection.equip(int(uid), int(best["uid"]))


func _release() -> void:
	for a: String in ["move_left", "move_right", "move_up", "move_down", "attack_light", "attack_heavy", "jump", "dodge",
			"skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]:
		Input.action_release(a)


func _drive(p: Player) -> void:
	_release()
	var target: Monster = _stage.nearest_enemy(p.position, 9999.0) as Monster
	if target == null:
		if _stage.phase == FloorStage.Phase.GO:
			Input.action_press("move_right")
		return
	_tick += 1
	if target.is_boss and target.state == Monster.State.WINDUP and absf(target.position.x - p.position.x) < 260.0:
		Input.action_press("move_up" if p.position.y > (_stage.band.x + _stage.band.y) / 2.0 else "move_down")
		return
	var reach: float = 60.0 if target.is_boss else 28.0
	var side: float = -1.0 if target.position.x > p.position.x else 1.0
	var diff: Vector2 = target.position + Vector2(reach * side, 0) - p.position
	if absf(target.position.x - p.position.x) < reach + 14.0 and absf(target.position.y - p.position.y) < 6.0:
		if (p.facing > 0) != (target.position.x > p.position.x):
			Input.action_press("move_right" if target.position.x > p.position.x else "move_left")
		elif p.can_use_skill("ultimate"):
			Input.action_press("ultimate")
		elif _tick % 45 == 0:
			var slot: String = ["skill_1", "skill_2", "skill_3", "skill_4"].pick_random()
			if p.can_use_skill(slot):
				Input.action_press(slot)
		elif target.state == Monster.State.WINDUP and p.state in [Player.State.IDLE, Player.State.MOVE] and randf() < 0.4:
			Input.action_press("dodge")
		elif _tick % 6 == 0:
			Input.action_press("attack_heavy" if _tick % 90 == 0 else "attack_light")
	else:
		if absf(diff.x) > 4.0:
			Input.action_press("move_left" if diff.x < 0 else "move_right")
		if absf(diff.y) > 3.0:
			Input.action_press("move_up" if diff.y < 0 else "move_down")


func _finish(why: String) -> void:
	print("[Campaign] 결과: %s (%s)" % ["통과" if _fails == 0 else "실패", why])
	_release()
	Engine.time_scale = 1.0
	SaveManager.use_dir(SaveManager.SAVE_DIR)
	get_tree().quit(0 if _fails == 0 else 1)
