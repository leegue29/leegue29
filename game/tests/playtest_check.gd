extends "res://tests/campaign_check.gd"
## 게스트 플레이어 테스트: 실력이 다른 두 사람(기본·잘함)이 새 게임으로 1~40층을 올라가며
## 사냥·레벨업·육성·장비·합성·신화 세트를 실제처럼 써 봄. campaign_check를 이어받아 조작·로비 정리만 바꿈.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/playtest_check.tscn -- --skill=basic --difficulty=1 --to=40
##   -- --skill=basic : 반응이 느림 (회피 가끔, 스킬 아무거나 가끔, 포션 거의 안 씀, 합성은 같은 캐릭터만, 상점·신화 안 씀)
##   -- --tune=키.키=값 : tuning 값 하나를 이번 실행에서만 바꿈 (여러 번 가능, tests/tune_arg.gd)
##   -- --take_packs : 경험치팩 카드를 고름 (도전 조건 직업 카드·금화가 급할 때 말고는, 강화 밸런스 측정용)
##   -- --skill=good  : 보스 예고 피함, 스킬 쿨마다, 포션 HP 40%, 합성·상점·신화 세트 다 씀, 드래곤 층 반복으로 조각 모음
## 끝에 '[Playtest] 요약' 줄들을 출력 (섹터별 판 수·클리어 시간·사냥 수·레벨·등급·합성·신화).

var _skill: String = "basic"
var _farm_target: int = 0          # 반복할 층 (0 = 직전 층)
var _seen_dead: Dictionary = {}    # 이번 판에 쓰러진 몬스터 (instance id)
var _stats: Dictionary = {"kills": 0, "potions": 0, "fusions": 0, "fusion_fail": 0, "mythic": [], "shards_got": 0,
		"packs_used": 0, "dismantled": 0, "shop_buys": 0, "game_time": 0.0, "deaths": 0}
var _sector_time: Dictionary = {}  # 섹터 → 게임 시간 합
var _sector_runs: Dictionary = {}  # 섹터 → 판 수 (진 판·반복 포함)
var _floor_first_try: Dictionary = {}  # 층 → 처음 깬 시도 번호
var _potions_at_start: int = 0
var _start_ms: int = 0
var _mfarm: int = 0                # -- --mythic_farm=N : 목표 층을 깬 뒤 드래곤 층 반복 판 수
var _mfarm_on: bool = false
var _take_packs: bool = false     # -- --take_packs
var _tag: String = ""   # --tune 이 있으면 저장 폴더 이름에 붙임
var _packs_taken: Dictionary = {"char_pack": 0, "equip_pack": 0}
var _stuck_at: Array[int] = []     # 기본 실력이 막혀서 합성을 배우게 된 층


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--skill="):
			_skill = arg.trim_prefix("--skill=")
		elif arg.begins_with("--tune="):
			TuneArg.apply(arg.trim_prefix("--tune="))   # 측정용 (tests/tune_arg.gd)
			_tag += "_t%d" % (hash(arg) % 10000)   # 같이 돌려도 저장 폴더가 겹치지 않게
		elif arg == "--take_packs":
			_take_packs = true
		elif arg.begins_with("--mythic_farm="):
			_mfarm = int(arg.trim_prefix("--mythic_farm="))
	_start_ms = Time.get_ticks_msec()
	super._ready()
	# 여러 개를 동시에 돌려도 저장 파일이 겹치지 않게 실력·난이도·직업별 폴더
	SaveManager.use_dir("user://test_saves/playtest_%s_%d_%s%s%s/" % [_skill, _difficulty, _class, "_packs" if _take_packs else "", _tag])


## --take_packs: 기본 고르기가 도전 조건 직업 캐릭터나 (급한) 금화가 아니면 쓸모 있는 경험치팩 (장비 팩 먼저)
func _pick_card(cards: Array, buttons: Array) -> int:
	var best: int = super._pick_card(cards, buttons)
	if not _take_packs:
		return best
	var bc: Dictionary = cards[best]
	if String(bc["type"]) == "gold" and int(GameState.profile["gold"]) < 300 + 100 * _floor:
		return best
	if String(bc["type"]) == "character" and _needed_classes().has(Collection.class_of(String(bc["id"]))) and not Collection.is_sub(String(bc["id"])):
		return best
	for want: String in ["equip_pack", "char_pack"]:
		if want == "equip_pack" and _lowest_equipped().is_empty():
			continue
		for i: int in cards.size():
			if String(cards[i]["type"]) == want and not (buttons[i] as Button).disabled:
				_packs_taken[want] = int(_packs_taken[want]) + 1
				return i
	return best


func _start_floor() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	Engine.time_scale = 1.0
	_time = 0.0
	_waiting = ""
	_seen_dead.clear()
	var f: int = _floor
	if _farm_left > 0:
		f = _farm_target if _farm_target > 0 else _floor - 1
	GameState.current_floor = f
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = f
	add_child(_stage)
	_stage._card_screen.finished.connect(func(_p: Array) -> void: _waiting = "" if _stage._card_screen.drawing else "menu")   # 뽑기 화면이 이어지면 다시 고르기
	_potions_at_start = _stage.potions_left


func _physics_process(delta: float) -> void:
	if _stage != null and _stage.leader != null and _stage.phase != FloorStage.Phase.CLEAR:
		for n: Node in _stage._monster_pool.active_nodes():
			var m: Monster = n as Monster
			if m != null and m.is_dead and not _seen_dead.has(m.get_instance_id()):
				_seen_dead[m.get_instance_id()] = true
	super._physics_process(delta)


func _after_clear(ok: bool) -> void:
	var sec: int = (_stage.floor_num - 1) / 20 + 1
	_stats["kills"] = int(_stats["kills"]) + _seen_dead.size()
	_stats["potions"] = int(_stats["potions"]) + (_potions_at_start - _stage.potions_left)
	_stats["deaths"] = int(_stats["deaths"]) + (_stage.party.size() - _stage.allies().size())
	_stats["game_time"] = float(_stats["game_time"]) + _time
	_sector_time[sec] = float(_sector_time.get(sec, 0.0)) + _time
	_sector_runs[sec] = int(_sector_runs.get(sec, 0)) + 1
	if ok and _farm_left == 0 and not _floor_first_try.has(_floor):
		_floor_first_try[_floor] = _tries + 1
	if _stage._clear_info.has("shards"):
		_stats["shards_got"] = int(_stats["shards_got"]) + int(_stage._clear_info["shards"]["amount"])
	if _mfarm_on:
		print("[Campaign] %s %2d층 신화 조각 반복 %5.1fs 생존 %d/%d | 조각 %s" % ["OK  " if ok else "FAIL", _stage.floor_num, _time,
			_stage.allies().size(), _stage.party.size(), str(GameState.profile.get("shards", {}))])
		_manage()
		_runs += 1
		_next_mythic_farm()
		return
	# 잘하는 사람: 섹터 2부터 두 번 지면 직전 층 대신 지난 드래곤 층을 반복 (경험치 + 신화 조각)
	_farm_target = 0
	if _skill == "good" and not ok and _farm_left == 0 and _floor > 20 and (_tries + 1) % 2 == 0:
		_farm_target = (_floor - 1) / 20 * 20
	super._after_clear(ok)


# ---------------------------------------------------------------- 로비 정리

func _manage() -> void:
	# 기본 실력도 같은 층에서 4번 넘게 지면 도움말을 보고 합성·상점을 쓰기 시작함 (막힌 층 기록은 _stuck_at)
	if _skill != "good" and _tries >= 4 and not _stuck_at.has(_floor):
		_stuck_at.append(_floor)
		print("[Playtest] 기본 실력이 %d층에서 막혀 합성·상점을 쓰기 시작함" % _floor)
	if _skill == "good" or not _stuck_at.is_empty():
		super._manage()
		_craft_mythic()
		_set_roster()
		_equip_best()
		return
	# 기본 실력: 명단은 강한 순, 장비 끼기, 같은 캐릭터끼리만 합성 (한 번), 경험치팩 아무에게나, 가방 정리 가끔
	var p: Dictionary = GameState.profile
	_set_roster()
	_equip_best()
	_fuse_same_only()
	for size: String in ["S", "M", "L"]:
		var guard: int = 0
		while int(p["packs"].get("char_" + size, 0)) > 0 and not p["roster"].is_empty() and guard < 50:
			guard += 1
			var c: Dictionary = Collection.char_by_uid(int(p["roster"][0]))
			if Fusion.use_pack(c, true, "char_" + size) < 0:
				break
			_stats["packs_used"] = int(_stats["packs_used"]) + 1
	_tidy_bag()


## 합성 횟수 = 재료로 없어진 개수
func _fuse_all(is_char: bool) -> bool:
	var p: Dictionary = GameState.profile
	var before: int = p["chars"].size() + p["items"].size()
	var did: bool = super._fuse_all(is_char)
	_stats["fusions"] = int(_stats["fusions"]) + maxi(0, before - p["chars"].size() - p["items"].size())
	return did


func _fuse_same_only() -> void:
	var p: Dictionary = GameState.profile
	var guard: int = 0
	while guard < 20:
		guard += 1
		var done: bool = false
		for uid: Variant in p["roster"]:
			var t: Dictionary = Collection.char_by_uid(int(uid))
			for m: Dictionary in p["chars"]:
				if p["roster"].has(int(m["uid"])) or m["id"] != t["id"]:
					continue
				var pv: Dictionary = Fusion.preview(t, m, true)
				if pv["ok"] and int(pv["cost"]) <= int(p["gold"]):
					if Fusion.apply(t, m, true)["ok"]:
						_stats["fusions"] = int(_stats["fusions"]) + 1
						done = true
						break
					_stats["fusion_fail"] = int(_stats["fusion_fail"]) + 1
			if done:
				break
		if not done:
			break


## 신화 세트: 조각이 되면 리더부터 명단 캐릭터의 무기 → 방어구 → 반지 순으로 만듦
func _craft_mythic() -> void:
	var p: Dictionary = GameState.profile
	for set_id: String in Mythic.available_sets():
		var guard: int = 0
		while Mythic.craft_block(set_id) == "" and guard < 10:
			guard += 1
			var made: bool = false
			for uid: Variant in p["roster"]:
				var c: Dictionary = Collection.char_by_uid(int(uid))
				if Collection.is_sub(c["id"]):
					continue
				for slot: String in Mythic.SLOTS:
					var cur: Dictionary = Collection.equipped(int(uid), slot)
					if String(cur.get("set", "")) != "":
						continue
					var it: Dictionary = Mythic.craft(set_id, Collection.class_of(c["id"]), slot)
					if it.is_empty():
						print("[Playtest] 신화 만들기 실패: %s %s %s" % [set_id, c["id"], slot])
						return
					Collection.equip(int(uid), int(it["uid"]))
					(_stats["mythic"] as Array).append("%s:%s:%s@%d층" % [set_id, c["id"], slot, _floor])
					print("[Playtest] 신화 만듦: %s %s %s (남은 조각 %d)" % [set_id, c["id"], slot, Mythic.shards(set_id)])
					made = true
					break
				if made:
					break
			if not made:
				break


# ---------------------------------------------------------------- 조작

func _drive(p: Player) -> void:
	if _skill == "good":
		_drive_good(p)
	else:
		_drive_basic(p)


## 기본 실력: campaign 봇보다 느림 (회피 15%, 스킬 2초마다 아무거나, 궁극기는 가끔)
func _drive_basic(p: Player) -> void:
	_release()
	var target: Monster = _stage.nearest_enemy(p.position, 9999.0) as Monster
	if target == null:
		if _stage.phase == FloorStage.Phase.GO:
			Input.action_press("move_right")
		return
	_tick += 1
	var reach: float = 60.0 if target.is_boss else 28.0
	var side: float = -1.0 if target.position.x > p.position.x else 1.0
	var diff: Vector2 = target.position + Vector2(reach * side, 0) - p.position
	if absf(target.position.x - p.position.x) < reach + 14.0 and absf(target.position.y - p.position.y) < 8.0:
		if (p.facing > 0) != (target.position.x > p.position.x):
			Input.action_press("move_right" if target.position.x > p.position.x else "move_left")
		elif _tick % 240 == 0 and p.can_use_skill("ultimate"):
			Input.action_press("ultimate")
		elif _tick % 120 == 0:
			var slot: String = ["skill_1", "skill_2", "skill_3", "skill_4"].pick_random()
			if p.can_use_skill(slot):
				Input.action_press(slot)
		elif target.state == Monster.State.WINDUP and p.state in [Player.State.IDLE, Player.State.MOVE] and randf() < 0.15:
			Input.action_press("dodge")
		elif _tick % 8 == 0:
			Input.action_press("attack_light")
	else:
		if absf(diff.x) > 6.0:
			Input.action_press("move_left" if diff.x < 0 else "move_right")
		if absf(diff.y) > 4.0:
			Input.action_press("move_up" if diff.y < 0 else "move_down")
	if float(p.hp) / float(p.max_hp) < 0.15 and _tick % 60 == 0:
		_stage.use_potion(p)


## 잘하는 실력: 보스·몬스터 예고를 피하고, 쓸 수 있는 스킬은 바로, 궁극기는 보스나 무리에, 포션 HP 40%
func _drive_good(p: Player) -> void:
	_release()
	var target: Monster = _stage.nearest_enemy(p.position, 9999.0) as Monster
	if target == null:
		if _stage.phase == FloorStage.Phase.GO:
			Input.action_press("move_right")
		return
	_tick += 1
	if float(p.hp) / float(p.max_hp) < 0.4:
		_stage.use_potion(p)
	if target.state == Monster.State.WINDUP and absf(target.position.x - p.position.x) < (260.0 if target.is_boss else 60.0):
		if target.is_boss:
			Input.action_press("move_up" if p.position.y > (_stage.band.x + _stage.band.y) / 2.0 else "move_down")
			if p.state in [Player.State.IDLE, Player.State.MOVE] and randf() < 0.3:
				Input.action_press("dodge")
			return
		if p.state in [Player.State.IDLE, Player.State.MOVE] and randf() < 0.7:
			Input.action_press("dodge")
			return
	var reach: float = 60.0 if target.is_boss else 28.0
	var side: float = -1.0 if target.position.x > p.position.x else 1.0
	var diff: Vector2 = target.position + Vector2(reach * side, 0) - p.position
	if absf(target.position.x - p.position.x) < reach + 14.0 and absf(target.position.y - p.position.y) < 6.0:
		if (p.facing > 0) != (target.position.x > p.position.x):
			Input.action_press("move_right" if target.position.x > p.position.x else "move_left")
		elif p.can_use_skill("ultimate") and (target.is_boss or _stage.enemies_on_screen().size() >= 3):
			Input.action_press("ultimate")
		elif _tick % 10 == 0 and _use_any_skill(p):
			pass
		elif _tick % 5 == 0:
			Input.action_press("attack_heavy" if _tick % 60 == 0 else "attack_light")
	else:
		if absf(diff.x) > 4.0:
			Input.action_press("move_left" if diff.x < 0 else "move_right")
		if absf(diff.y) > 3.0:
			Input.action_press("move_up" if diff.y < 0 else "move_down")


func _use_any_skill(p: Player) -> bool:
	for slot: String in ["skill_4", "skill_3", "skill_2", "skill_1"]:
		if p.can_use_skill(slot):
			Input.action_press(slot)
			return true
	return false


# ---------------------------------------------------------------- 끝

## 목표 층까지 깬 뒤 드래곤 층(20·40)을 번갈아 _mfarm번 다시 깨서 신화 조각을 모으고 만들어 봄
func _next_mythic_farm() -> void:
	if _mfarm <= 0:
		_mfarm_on = false
		_finish_real("목표 %d층까지 클리어 + 신화 반복" % _to)
		return
	_mfarm -= 1
	_mfarm_on = true
	var dragons: Array[int] = []
	for set_id: String in Mythic.available_sets():
		dragons.append(Mythic.set_floor(set_id))
	_farm_target = dragons[_mfarm % dragons.size()]
	_farm_left = 1
	_start_floor()
	_farm_left = 0   # _start_floor만 반복 층을 쓰게 (campaign의 반복 처리는 안 탐)


func _finish(why: String) -> void:
	if _mfarm > 0 and why.begins_with("목표"):
		_next_mythic_farm()
		return
	_finish_real(why)


func _finish_real(why: String) -> void:
	var p: Dictionary = GameState.profile
	print("[Playtest] 요약 실력=%s 난이도=%d 최고층=%d 판수=%d 실제시간=%.0f분 게임시간=%.0f분" % [
		_skill, _difficulty, int(p.get("highest", 0)), _runs, (Time.get_ticks_msec() - _start_ms) / 60000.0,
		float(_stats["game_time"]) / 60.0])
	var secs: Array[String] = []
	for sec: Variant in _sector_time:
		secs.append("섹터%d %.0f분" % [int(sec), float(_sector_time[sec]) / 60.0])
	print("[Playtest] 요약 섹터시간: %s" % ", ".join(secs))
	# 반복 = 그 섹터에서 돈 판 수 - 처음 깬 층 수 (기획서 8-3 '평균 반복'과 같은 뜻)
	var reps: Array[String] = []
	for sec: Variant in _sector_runs:
		var firsts: int = 0
		for f: Variant in _floor_first_try:
			if (int(f) - 1) / 20 + 1 == int(sec):
				firsts += 1
		reps.append("섹터%d %d" % [int(sec), int(_sector_runs[sec]) - firsts])
	print("[Playtest] 요약 섹터 반복: %s" % ", ".join(reps))
	var hard: Array[String] = []
	for f: Variant in _floor_first_try:
		if int(_floor_first_try[f]) > 1:
			hard.append("%d층 %d번째" % [int(f), int(_floor_first_try[f])])
	print("[Playtest] 요약 다시 한 층: %s" % (", ".join(hard) if not hard.is_empty() else "없음"))
	print("[Playtest] 요약 기본 실력이 막혀 합성을 배운 층: %s" % str(_stuck_at))
	print("[Playtest] 요약 사냥 %d마리, 쓰러진 동료 %d명, 합성 %d번(실패 %d), 경험치팩 %d, 조각 %d개 얻음" % [
		int(_stats["kills"]), int(_stats["deaths"]), int(_stats["fusions"]), int(_stats["fusion_fail"]),
		int(_stats["packs_used"]), int(_stats["shards_got"])])
	print("[Playtest] 요약 신화: %s | 남은 조각 %s" % [", ".join(_stats["mythic"]) if not (_stats["mythic"] as Array).is_empty() else "없음",
		str(p.get("shards", {}))])
	var members: Array[String] = []
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		var gear: Array[String] = []
		for slot: String in Collection.SLOTS:
			var it: Dictionary = Collection.equipped(int(uid), slot)
			if not it.is_empty():
				gear.append("%s%s+%d%s" % [slot.left(1), it["grade"], int(it["enh"]), ("[" + String(it["set"]) + "]") if String(it.get("set", "")) != "" else ""])
		members.append("%s%s Lv%d(%s)" % [c["id"], c["grade"], int(c["level"]), " ".join(gear)])
	print("[Playtest] 요약 명단: %s" % ", ".join(members))
	print("[Playtest] 요약 고른 경험치팩: 캐릭터 %d · 장비 %d" % [int(_packs_taken["char_pack"]), int(_packs_taken["equip_pack"])])
	print("[Playtest] 요약 금화 %d, 캐릭터 %d, 장비 %d, 업적 %d" % [int(p["gold"]), p["chars"].size(), p["items"].size(),
		p.get("achievements", {}).size()])
	super._finish(why)
