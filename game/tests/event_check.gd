extends Node
## 이벤트 층 점검 (기획서 5-2·5-3): 3층 대장장이 구출(무기 덤 + 로비 합성 안내), 13층 성배 단서(금화),
## 34층 포로 해방(감옥 우리를 부수면 회복, 처음 클리어 때 1명당 사례금),
## 7-20 AI 동료가 적이 없을 때 우리를 부수고(근접·원거리), 빙결이 쌓이면 모닥불로 가서 녹임.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/event_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0
var _steps: Array[Callable] = []
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[EventCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_steps = [_rescue_check, _lobby_tutorial, _clue_check, _cage_check, _ai_cage_check, _ai_campfire_check]
	_next()


func _next() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	if _steps.is_empty():
		GameState.profile = {}
		print("[EventCheck] 결과: 실패 %d개" % _fails)
		get_tree().quit(0 if _fails == 0 else 1)
		return
	(_steps.pop_front() as Callable).call_deferred()


func _make_stage(floor_num: int) -> FloorStage:
	GameState.current_floor = floor_num
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = floor_num
	st.auto_waves = false
	add_child(st)
	return st


func _rescue_check() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var items_before: int = GameState.profile["items"].size()
	_stage = _make_stage(3)
	_stage._show_rewards()
	var cs: CardScreen = _stage._card_screen
	var gift: Dictionary = _stage._event_gift
	var cls: String = _stage.leader.class_id
	_ok(cs._root.visible and not _stage.rewards_done and gift.get("kind", "") == DataDB.get_tuning()["class_weapon"][cls],
			"3층 클리어 → 보상 전에 대장장이 선물 (리더 %s 무기 %s %s)" % [cls, gift.get("kind", "?"), gift.get("grade", "?")])
	_ok(String(gift["grade"]) == CardRewards.sector_grade(3), "선물 등급 = 섹터 카드 등급 %s" % gift["grade"])
	_stage._on_menu_chosen("event_ok")
	var got: Dictionary = GameState.profile["items"][-1]
	_ok(GameState.profile["items"].size() == items_before + 1 and got["kind"] == gift["kind"], "선물 무기가 보유 장비에 들어옴")
	_ok(_stage.rewards_done and GameState.get_flag("rescue_f3") == "done", "그다음 뽑기코인 보상 (플래그 저장)")
	_ok(GameState.get_flag("tutorial_fusion") == "pending", "로비 합성 안내 예약")
	var again: FloorStage = _stage
	_stage = null
	again.queue_free()
	_stage = _make_stage(3)
	_stage._show_rewards()
	_ok(_stage.rewards_done, "두 번째 클리어는 바로 코인 보상")
	_next()


func _lobby_tutorial() -> void:
	# 앞 단계의 프로필 그대로 (tutorial_fusion = pending)
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	var target: Dictionary = Collection.char_by_uid(int(lobby.get("_fusion_target")))
	_ok(String(lobby.get("_tab")) == "fusion" and not target.is_empty() and not Collection.is_sub(target["id"]),
			"로비에 돌아오면 합성 탭 + 직업 캐릭터가 대상으로 골라져 있음")
	var subs: int = 0
	for c: Dictionary in GameState.profile["chars"]:
		if Collection.is_sub(c["id"]) and Fusion.preview(target, c, true)["ok"]:
			subs += 1
	_ok(subs > 0, "시작 때 받은 하위 캐릭터를 재료로 쓸 수 있음 (%d명)" % subs)
	_ok(GameState.get_flag("tutorial_fusion") == "done", "안내는 한 번만")
	await get_tree().process_frame
	lobby.free()
	var lobby2: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby2)
	await get_tree().process_frame
	_ok(String(lobby2.get("_tab")) == "sortie", "다음에는 평소처럼 출진 탭")
	await get_tree().process_frame
	lobby2.free()
	_next()


func _clue_check() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var gold: int = int(GameState.profile["gold"])
	_stage = _make_stage(13)
	_stage._show_rewards()
	_ok(not _stage.rewards_done, "13층 클리어 → 보상 전에 성배 단서")
	_stage._on_menu_chosen("event_ok")
	var want: int = int(DataDB.get_tuning()["floors"]["events"]["13"]["gold"])
	_ok(int(GameState.profile["gold"]) == gold + want and GameState.get_flag("clue_f13") == "done", "단서 + 금화 %d" % want)
	_ok(_stage.rewards_done, "그다음 뽑기코인 보상")
	_next()


func _cage_check() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	_stage = _make_stage(34)
	var ev: Dictionary = DataDB.get_tuning()["floors"]["events"]["34"]
	var cages: Array[Breakable] = []
	for b: Breakable in _stage.breakables:
		if b.kind == "cage":
			cages.append(b)
	var fight_zones: int = 0
	for z: Dictionary in _stage._zones:
		if not z["boss"]:
			fight_zones += 1
	_ok(cages.size() == fight_zones * int(ev["per_zone"]) and cages.size() > 0, "34층 전투 구역마다 감옥 우리 (%d개)" % cages.size())
	var p: Player = _stage.leader
	p.hp = p.max_hp / 2
	var hp0: int = p.hp
	for i: int in int(cages[0].cfg["hits"]):
		_stage.deal_hit(p, cages[0], {"coef": 1.0})
	_ok(cages[0].is_dead and _stage.cages_freed == 1, "우리를 %d번 쳐서 부숨 → 포로 1명 해방" % int(cages[0].cfg["hits"]))
	_ok(p.hp > hp0, "포로를 풀면 파티 회복 (HP %d → %d)" % [hp0, p.hp])
	var gold: int = int(GameState.profile["gold"])
	_stage._show_rewards()
	_ok(int(GameState.profile["gold"]) == gold + int(ev["gold_per"]) and GameState.get_flag("prisoners_f34") == "1",
			"처음 클리어: 푼 포로 1명 × 금화 %d" % int(ev["gold_per"]))
	_ok(_stage.rewards_done, "사례금 뒤 바로 뽑기코인 보상")
	var again: FloorStage = _stage
	_stage = null
	again.queue_free()
	_stage = _make_stage(34)
	gold = int(GameState.profile["gold"])
	_stage._show_rewards()
	_ok(int(GameState.profile["gold"]) == gold, "두 번째 클리어는 사례금 없음")
	# 다른 층에는 우리가 없음
	var again2: FloorStage = _stage
	_stage = null
	again2.queue_free()
	_stage = _make_stage(36)
	var none: bool = true
	for b: Breakable in _stage.breakables:
		if b.kind == "cage":
			none = false
	_ok(none, "다른 층에는 감옥 우리 없음")
	_next()


## 동료 한 명만 움직이게 하고 나머지는 멈춤 (게임을 실제로 몇 초 돌려 봄)
func _solo(st: FloorStage, who: Player) -> void:
	for p: Player in st.party:
		p.controls_enabled = p == who


func _ai_cage_check() -> void:
	GameState.profile = {}   # 저장 없이: 기본 명단 5명
	for cls: String in ["paladin", "mage"]:
		_stage = _make_stage(34)
		await get_tree().physics_frame
		var cage: Breakable = null
		for b: Breakable in _stage.breakables:
			if b.kind == "cage" and (cage == null or b.position.x < cage.position.x):
				cage = b
		var who: Player = null
		for p: Player in _stage.party:
			if p.class_id == cls and p != _stage.leader:
				who = p
		if who == null:
			_ok(false, "%s 동료가 없음" % cls)
			continue
		_solo(_stage, who)
		who.position = cage.position + Vector2(-150, 20)
		for p: Player in _stage.party:   # 12-30: 원거리는 근접 앞줄보다 뒤의 우리만 부숨 → 멈춘 근접 동료를 우리 앞쪽에 세움
			if p != who and p.band() == "melee":
				p.position = cage.position + Vector2(60, 0)
		var t: int = 0
		while not cage.is_dead and t < 600:
			await get_tree().physics_frame
			t += 1
		_ok(cage.is_dead and _stage.cages_freed == 1, "%s 동료가 적이 없을 때 감옥 우리를 부숨 (%.1f초)" % [cls, t / 60.0])
		var st: FloorStage = _stage
		_stage = null
		st.queue_free()
		await get_tree().process_frame
	# 적이 가까이 있으면 우리보다 적이 먼저
	_stage = _make_stage(34)
	await get_tree().physics_frame
	var who2: Player = _stage.party[1]
	var cage2: Breakable = null
	for b: Breakable in _stage.breakables:
		if b.kind == "cage" and (cage2 == null or b.position.x < cage2.position.x):
			cage2 = b
	who2.position = cage2.position + Vector2(-80, 0)
	var m: Monster = _stage.spawn_monster_at(who2.position + Vector2(-60, 0), 100000)
	var intent: Dictionary = who2.brain.think(0.016)
	_ok(m != null and signf(intent["move"].x) <= 0.0, "적이 가까이 있으면 우리보다 적을 먼저 (적 쪽으로 감)")
	_next()


func _ai_campfire_check() -> void:
	GameState.profile = {}
	_stage = _make_stage(27)
	await get_tree().physics_frame
	var fire: Campfire = _stage._campfires[0]
	var who: Player = _stage.party[1]
	_solo(_stage, who)
	for b: Breakable in _stage.breakables:   # 이 점검은 모닥불만 봄 — 근처 상자를 부수러 가며 불을 지나가지 않게 치움
		b.is_dead = true
		b.visible = false
	who.position = fire.position + Vector2(160, 10)
	who.status.apply("freeze", 5)
	var t: int = 0
	while who.status.has("freeze") and t < 300:
		await get_tree().physics_frame
		t += 1
	_ok(not who.status.has("freeze") and _stage.in_ellipse(who.position, fire.position, fire.radius),
			"빙결 5스택 동료가 모닥불로 가서 녹임 (%.1f초)" % (t / 60.0))
	# 빙결이 적으면 모닥불로 안 감 (리더를 따라가다 불을 지나가지 않게 리더도 옆에 세움)
	who.position = fire.position + Vector2(160, 10)
	_stage.leader.position = who.position + Vector2(30, 0)
	who.status.apply("freeze", 2)
	var went: bool = false
	for i: int in 60:
		await get_tree().physics_frame
		went = went or _stage.in_ellipse(who.position, fire.position, fire.radius)
	_ok(not went and who.status.stacks("freeze") == 2, "빙결 2스택이면 모닥불로 안 감")
	_next()
