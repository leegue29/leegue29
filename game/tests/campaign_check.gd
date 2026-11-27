extends Node
## 새로 시작해서 실제처럼 성장하며 층을 올라가는 테스트 (6단계).
## 봇이 리더를 조작하고, 층을 깨면 카드를 고르고(도전 조건 직업·금화·합성 재료 순, _pick_card), 로비 정리는 _manage
## (상점·합성·도전 조건에 맞춘 명단·장비·경험치팩·가방 정리). 지면 그 층을 다시 (최대 retry번).
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/campaign_check.tscn -- --class=fighter --to=10
##   -- --difficulty=0|1|2 : 난이도 (기본 보통)
##   -- --farm=3 : (7단계 마무리) 같은 층에서 두 번 지면 직전 층을 farm번 반복(카드·경험치로 성장)한 뒤 다시 도전.
##                 기획서 8-3처럼 드래곤 층은 반복이 필요해서. 섹터별 반복 횟수를 끝에 출력 (기획서 8-3 평균 반복과 비교)
##   -- --max_runs=120 : 전체 판 수 상한 (40층까지면 400 정도)
##   -- --demo_strip : 체험판처럼 (Demo.forced + 내보내기와 같은 규칙으로 11층 이후 데이터를 뺌, DemoStrip). --to=10과 같이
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
var _difficulty: int = 1
var _farm: int = 3             # 두 번 지면 직전 층을 몇 번 반복할지 (0 = 반복 안 하고 재도전만). 9층 정예 전초처럼 반복 전제인 층이 있어 기본 3
var _max_runs: int = 120
var _runs: int = 0
var _farm_left: int = 0        # 남은 반복 판 수 (반복 중이면 _floor - 1을 돎)
var _repeats: Dictionary = {}  # 섹터 → 반복 판 수


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--class="):
			_class = arg.trim_prefix("--class=")
		elif arg.begins_with("--to="):
			_to = int(arg.trim_prefix("--to="))
		elif arg.begins_with("--difficulty="):
			_difficulty = int(arg.trim_prefix("--difficulty="))
		elif arg.begins_with("--farm="):
			_farm = int(arg.trim_prefix("--farm="))
		elif arg.begins_with("--max_runs="):
			_max_runs = int(arg.trim_prefix("--max_runs="))
		elif arg == "--demo_strip":
			Demo.forced = true
			DataDB.get_tuning()["floors"]["max_floor"] = DemoStrip.demo_max_floor(DataDB.get_tuning())
			print("[Campaign] 체험판 데이터로: %d개 뺌" % DemoStrip.apply_to_db(DataDB))
	if _farm > 0:
		_retry = 99   # 반복으로 성장하며 다시 도전 (판 수 상한으로 멈춤)
	SaveManager.use_dir("user://test_saves/")
	SaveManager.delete_slot(_difficulty)
	GameState.new_profile(_difficulty as GameState.Difficulty, _class)
	GameState.run = {"speed": 1.0, "auto": false, "repeat": 1, "repeat_left": 1, "pick": "character", "results": []}
	_start_floor()


func _start_floor() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	Engine.time_scale = 1.0
	_time = 0.0
	_waiting = ""
	var f: int = _floor - 1 if _farm_left > 0 else _floor
	GameState.current_floor = f
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = f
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
					_stage._card_screen._on_card(_pick_card(cards, _stage._card_screen._buttons))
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
	var farming: bool = _farm_left > 0
	var line: String = "%s %2d층 %-13s %5.1fs %s 생존 %d/%d | 금화 %d 보유 %d | %s" % [
		"OK  " if ok else "FAIL", _stage.floor_num, _stage.plan["type"], _time,
		("반복(%d층 위해)" % _floor) if farming else "시도%d" % (_tries + 1), _stage.allies().size(), _stage.party.size(),
		int(p["gold"]), p["chars"].size() + p["items"].size(), ", ".join(members)]
	print("[Campaign] " + line)
	_log.append(line)
	_manage()
	_runs += 1
	if _runs >= _max_runs:
		_fails += 1
		_finish("판 수 상한 %d에 닿음 (%d층)" % [_max_runs, _floor])
		return
	if farming:
		_farm_left -= 1
		var sec: int = (_floor - 1) / 20 + 1
		_repeats[sec] = int(_repeats.get(sec, 0)) + 1
		_start_floor()
		return
	if ok:
		_floor += 1
		_tries = 0
	else:
		_tries += 1
		var sec2: int = (_floor - 1) / 20 + 1
		_repeats[sec2] = int(_repeats.get(sec2, 0)) + 1   # 진 판도 반복으로 셈 (다시 하는 판이라서)
		if _farm > 0 and _tries % 2 == 0 and _floor > 1:
			_farm_left = _farm   # 두 번 지면 직전 층을 반복해 성장
		if _tries >= _retry:
			_fails += 1
			_finish("%d층에서 %d번 실패" % [_floor, _retry])
			return
	if _floor > _to:
		_finish("목표 %d층까지 클리어" % _to)
		return
	_start_floor()


## 사람이 로비에서 할 만한 정리 (7단계 마무리 점검에서 '보통 플레이어'처럼 고침):
## 상점 → 합성(명단 캐릭터·장착 장비를 대상으로, 남는 것을 재료로) → 명단(다음 드래곤 도전 조건 칸부터) → 장비 → 경험치팩 → 가방 정리
func _manage() -> void:
	var p: Dictionary = GameState.profile
	_shop()
	_set_roster()
	_equip_best()
	for i: int in 3:   # 합성으로 등급이 오르면 명단·장비가 바뀌니 몇 번 되풀이
		var did_c: bool = _fuse_all(true)
		var did: bool = _fuse_all(false) or did_c
		_set_roster()
		_equip_best()
		if not did:
			break
	# 경험치팩: 명단에서 레벨이 가장 낮은 캐릭터부터
	for size: String in ["S", "M", "L"]:
		var guard: int = 0
		while int(p["packs"].get("char_" + size, 0)) > 0 and not p["roster"].is_empty() and guard < 50:
			guard += 1
			var low: Dictionary = {}
			for uid: Variant in p["roster"]:
				var c: Dictionary = Collection.char_by_uid(int(uid))
				if low.is_empty() or int(c["level"]) < int(low["level"]):
					low = c
			if Fusion.use_pack(low, true, "char_" + size) < 0:
				break
		while int(p["packs"].get("equip_" + size, 0)) > 0:
			var it: Dictionary = _lowest_equipped()
			if it.is_empty() or Fusion.use_pack(it, false, "equip_" + size) < 0:
				break
	_tidy_bag()


## 다음 드래곤 층(이 섹터 끝)의 도전 조건 칸 [{classes, grade, count}]
func _req_slots() -> Array:
	var dragon_floor: int = int(ceil(float(_floor) / 20.0)) * 20
	return DifficultyRules.parse_requirement(DifficultyRules.requirement_text(dragon_floor))


## 도전 조건에 이름이 나온 직업들
func _needed_classes() -> Array:
	var out: Array = []
	for s: Dictionary in _req_slots():
		for c: String in s["classes"]:
			if not out.has(c):
				out.append(c)
	return out


func _char_score(c: Dictionary) -> int:
	return Grades.rank(c) * 100 + int(c["level"]) + (0 if Collection.is_sub(c["id"]) else 1000)


## 명단: 도전 조건의 직업 칸을 그 직업에서 가장 강한 캐릭터로 먼저 채우고, 나머지는 강한 순 (최대 5명)
func _set_roster() -> void:
	var p: Dictionary = GameState.profile
	var chars: Array = p["chars"].duplicate()
	chars.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _char_score(a) > _char_score(b))
	var roster: Array = []
	for s: Dictionary in _req_slots():
		if s["classes"].is_empty():
			continue
		var need: int = int(s["count"])
		for c: Dictionary in chars:
			if need <= 0 or roster.size() >= 5:
				break
			if not roster.has(int(c["uid"])) and not Collection.is_sub(c["id"]) and s["classes"].has(Collection.class_of(c["id"])):
				roster.append(int(c["uid"]))
				need -= 1
	var ids: Dictionary = {}
	for uid: Variant in roster:
		ids[Collection.char_by_uid(int(uid))["id"]] = true
	for c: Dictionary in chars:   # 서로 다른 캐릭터로 먼저 채움
		if roster.size() >= 5:
			break
		if not roster.has(int(c["uid"])) and not ids.has(c["id"]):
			roster.append(int(c["uid"]))
			ids[c["id"]] = true
	for c: Dictionary in chars:   # 빈칸이 남으면 같은 캐릭터라도 (5명 출진이 합성보다 강함). 5명 밖에 남는 것만 합성 재료
		if roster.size() >= 5:
			break
		if not roster.has(int(c["uid"])):
			roster.append(int(c["uid"]))
	p["roster"] = roster


## 장비: 명단 캐릭터마다 칸별로 가장 좋은 것 (등급·별·강화)
func _equip_best() -> void:
	var p: Dictionary = GameState.profile
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		for slot: String in Collection.SLOTS:
			var cur: Dictionary = Collection.equipped(int(uid), slot)
			var best: Dictionary = cur
			for it: Dictionary in p["items"]:
				if Collection.item_slot(it["kind"]) != slot or not Collection.can_equip(c, it):
					continue
				var owner: int = int(it.get("owner", 0))
				if owner != 0 and owner != int(uid) and p["roster"].has(owner):
					continue   # 다른 명단 캐릭터가 쓰는 것
				if best.is_empty() or _item_score(it) > _item_score(best):
					best = it
			if not best.is_empty() and best != cur:
				Collection.equip(int(uid), int(best["uid"]))


func _item_score(it: Dictionary) -> int:
	return Grades.rank(it) * 100 + int(it["enh"])


func _lowest_equipped() -> Dictionary:
	var low: Dictionary = {}
	for it: Dictionary in GameState.profile["items"]:
		if int(it.get("owner", 0)) != 0 and GameState.profile["roster"].has(int(it["owner"])):
			if int(it["enh"]) < Grades.enhance_cap(it["grade"]) and (low.is_empty() or int(it["enh"]) < int(low["enh"])):
				low = it
	return low


## 합성: 대상 = 명단 캐릭터(또는 명단이 장착한 장비), 재료 = 명단·장착이 아닌 것. 합성치가 가장 많이 오르는 짝부터.
## 도전 조건 직업은 먼저 올림. 금화가 모자라면 멈춤. 돌려줌: 한 번이라도 합성했는지
func _fuse_all(is_char: bool) -> bool:
	var p: Dictionary = GameState.profile
	var did: bool = false
	var guard: int = 0
	var need: Array = _needed_classes()
	while guard < 60:
		guard += 1
		var targets: Array = []
		var mats: Array = []
		if is_char:
			for c: Dictionary in p["chars"]:
				(targets if p["roster"].has(int(c["uid"])) else mats).append(c)
		else:
			for it: Dictionary in p["items"]:
				var worn: bool = int(it.get("owner", 0)) != 0 and p["roster"].has(int(it["owner"]))
				(targets if worn else mats).append(it)
		var best_t: Dictionary = {}
		var best_m: Dictionary = {}
		var best_v: float = 0.0
		for t: Dictionary in targets:
			var bonus: float = 1.5 if is_char and need.has(Collection.class_of(t["id"])) else 1.0
			for m: Dictionary in mats:
				var pv: Dictionary = Fusion.preview(t, m, is_char)
				if not pv["ok"] or int(pv["cost"]) > int(p["gold"]):
					continue
				# 재료 효율 = 채우는 양 ÷ 대상 등급 비율 (1 = 같은 등급·같은 캐릭터). 같으면 낮은 등급 재료부터
				var v: float = float(pv["gain"]) / Fusion.grade_rate(t) * bonus - float(Grades.rank(m)) * 0.01
				if v > best_v:
					best_v = v
					best_t = t
					best_m = m
		if best_t.is_empty() or best_v < 0.24:
			break
		if not Fusion.apply(best_t, best_m, is_char)["ok"]:
			break
		did = true
	return did


## 상점: 도전 조건 직업이거나 명단 캐릭터와 같은 캐릭터(합성 재료)면 삼 (금화를 조금 남김)
func _shop() -> void:
	if not Shop.is_open():
		return
	var p: Dictionary = GameState.profile
	var need: Array = _needed_classes()
	var have: Dictionary = {}
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		if not c.is_empty():
			have[c["id"]] = true
	var st: Array = Shop.stock()
	for i: int in st.size():
		var s: Dictionary = st[i]
		if s.get("sold", false) or String(s.get("type", "")) != "character":
			continue
		var id: String = String(s.get("id", ""))
		if (need.has(Collection.class_of(id)) or have.has(id)) and int(p["gold"]) - int(s["price"]) >= 300:
			if Shop.buy(i) == "":
				print("[Campaign] 상점: %s %s (금화 %d)" % [id, s["grade"], int(s["price"])])


## 가방이 80% 넘게 차면 명단·장착이 아닌 것 중 낮은 등급부터 분해
func _tidy_bag() -> void:
	var p: Dictionary = GameState.profile
	var cap: int = int(DataDB.get_tuning()["progression"]["inventory_cap"])
	if Collection.inventory_count() < int(cap * 0.8):
		return
	var spare: Array = []
	for c: Dictionary in p["chars"]:
		if not p["roster"].has(int(c["uid"])):
			spare.append({"e": c, "char": true})
	for it: Dictionary in p["items"]:
		if int(it.get("owner", 0)) == 0 or not p["roster"].has(int(it["owner"])):
			spare.append({"e": it, "char": false})
	spare.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Grades.rank(a["e"]) < Grades.rank(b["e"]))
	for s: Dictionary in spare.slice(0, spare.size() / 2):
		Fusion.dismantle(s["e"], bool(s["char"]))


## 카드 고르기: 도전 조건 직업 > 금화가 모자라면 금화 > 명단 캐릭터와 같은 캐릭터(합성 재료) > 지금보다 좋은 장비 > 나머지
func _pick_card(cards: Array, buttons: Array) -> int:
	var p: Dictionary = GameState.profile
	var need: Array = _needed_classes()
	var roster_ids: Dictionary = {}
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		if not c.is_empty():
			roster_ids[c["id"]] = true
	var low_gold: bool = int(p["gold"]) < 300 + 100 * _floor
	var best: int = -1
	var best_v: float = -1.0
	for i: int in cards.size():
		if (buttons[i] as Button).disabled:
			continue
		var c: Dictionary = cards[i]
		var g: float = float(Grades.step(String(c.get("grade", "C"))))
		var v: float = 10.0 + g
		match String(c["type"]):
			"character":
				var cls: String = Collection.class_of(String(c["id"]))
				if need.has(cls) and not Collection.is_sub(String(c["id"])):
					v = 100.0 + g
				elif roster_ids.has(String(c["id"])):
					v = 50.0 + g
				else:
					v = 30.0 + g
			"equip":
				v = 40.0 + g
			"gold":
				v = 70.0 if low_gold else 15.0
			"char_pack", "equip_pack":
				v = 25.0
		if v > best_v:
			best_v = v
			best = i
	return maxi(best, 0)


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
	if _farm > 0:
		var parts: Array[String] = []
		for sec: Variant in _repeats:
			parts.append("섹터 %d: %d판" % [int(sec), int(_repeats[sec])])
		print("[Campaign] 난이도 %d, 전체 %d판, 반복(진 판 포함) %s" % [_difficulty, _runs, ", ".join(parts) if not parts.is_empty() else "없음"])
	print("[Campaign] 결과: %s (%s)" % ["통과" if _fails == 0 else "실패", why])
	_release()
	Engine.time_scale = 1.0
	SaveManager.use_dir(SaveManager.SAVE_DIR)
	get_tree().quit(0 if _fails == 0 else 1)
