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
##   -- --detail : 판마다 [Detail] 줄 (2026-12-01 밸런스 세부 점검) — 남은 HP·포션·처치 수, 로비 정리(합성 횟수·등급 상승·금화 사용·
##                 상점·경험치팩), 명단의 무기·방어구 등급+강화
##   -- --demo_strip : 체험판처럼 (Demo.forced + 내보내기와 같은 규칙으로 11층 이후 데이터를 뺌, DemoStrip). --to=10과 같이
##   -- --start_advance=A|B|전직 id : 체험판처럼 시작 직업 캐릭터가 그 갈래로 전직한 채 시작 (2026-12-10, --demo_strip과 같이)
##   -- --tune=키.키=값 : tuning 값 하나를 이번 실행에서만 바꿈 (여러 번 가능, tests/tune_arg.gd)
##   -- --save_tag=a : 저장 폴더를 user://test_saves_a/로 (같은 난이도를 동시에 여러 판 돌릴 때)
##   -- --advance=rand|A|B|off : 명단 캐릭터가 S등급이 되고 금화가 있으면 전직 (전직기획 v1). 기본 rand = 직업마다 무작위 갈래
##   -- --items=off|use : 소모품 (2026-12-08). off(기본)는 줍기만 하고 안 씀(밸런스 측정 기준 그대로). use는 사람처럼 씀:
##                 명단 무기를 강화석으로 강화(+3부터 하락 방지 부적, +5부터 축복), 망치·두루마리·결정, 층마다 사냥 아이템 3개,
##                 금화가 넉넉하면 상점 강화석. 끝에 '[Campaign] 아이템:' 줄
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
var _detail: bool = false
var _save_dir: String = "user://test_saves/"
var _kills: int = 0
var _pot_start: int = 0
var _stat: Dictionary = {}     # 이번 로비 정리에서 한 일 (--detail)
var _advance: String = "rand"  # 전직 갈래 고르기 (rand·A·B·off)
var _start_advance: String = ""   # 체험판 전직 시작 갈래
var _advanced: Array[String] = []   # 전직한 기록 "층:전직 id"
var _items: String = "off"     # 소모품 쓰기 (off·use)
var _claw_stat: Dictionary = {}   # 인형뽑기 {pull, slip, 종류별 개수}
var _item_stat: Dictionary = {}   # 아이템 기록: 드롭 수, 강화 결과, 쓴 수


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
		elif arg == "--detail":
			_detail = true
		elif arg.begins_with("--tune="):
			TuneArg.apply(arg.trim_prefix("--tune="))   # 측정용 (tests/tune_arg.gd)
		elif arg.begins_with("--advance="):
			_advance = arg.trim_prefix("--advance=")
		elif arg.begins_with("--items="):
			_items = arg.trim_prefix("--items=")
		elif arg.begins_with("--save_tag="):
			_save_dir = "user://test_saves_%s/" % arg.trim_prefix("--save_tag=")
		elif arg.begins_with("--claw_error="):
			DataDB.get_tuning()["claw"]["auto_error"] = float(arg.trim_prefix("--claw_error="))
		elif arg.begins_with("--start_advance="):
			_start_advance = arg.trim_prefix("--start_advance=")
		elif arg == "--demo_strip":
			Demo.forced = true
			DataDB.get_tuning()["floors"]["max_floor"] = DemoStrip.demo_max_floor(DataDB.get_tuning())
			print("[Campaign] 체험판 데이터로: %d개 뺌" % DemoStrip.apply_to_db(DataDB))
	if _farm > 0:
		_retry = 99   # 반복으로 성장하며 다시 도전 (판 수 상한으로 멈춤)
	SaveManager.use_dir(_save_dir)
	SaveManager.delete_slot(_difficulty)
	if _start_advance in ["A", "B"]:
		_start_advance = String(DataDB.get_advances_for_class(_class)[0 if _start_advance == "A" else 1]["id"])
	GameState.new_profile(_difficulty as GameState.Difficulty, _class, _start_advance)
	CardRewards.open_starter_pack()   # 실제 게임은 튜토리얼 영상 뒤 첫 로비에서 엶
	GameState.run ={"speed": 1.0, "auto": false, "repeat": 1, "repeat_left": 1, "results": []}
	_start_floor()


func _start_floor() -> void:
	if _stage != null:
		_item_stat["found"] = int(_item_stat.get("found", 0)) + _stage.item_drops.size()
		_stage.queue_free()
		_stage = null
	Engine.time_scale = 1.0
	_time = 0.0
	_waiting = ""
	var f: int = _floor - 1 if _farm_left > 0 else _floor
	GameState.current_floor = f
	if _items == "use":
		_ready_hunt_items(f)
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = f
	add_child(_stage)
	_kills = 0
	_pot_start = _stage.potions_left
	for m: Node in _stage._monster_pool._free:
		(m as Monster).died.connect(func(_a: BeltActor) -> void: _kills += 1)


func _physics_process(_delta: float) -> void:
	if _stage == null or _stage.leader == null:
		return
	_stage.lead_favored()   # 사람처럼 스테이지에 유리한 직업으로 바꿔 조작 (Tab, 2026-12-06)
	_time += 1.0 / 60.0
	match _stage.phase:
		FloorStage.Phase.CLEAR:
			_release()
			if _waiting == "" and _stage.rewards_done:
				_waiting = "menu"
				_play_claw()
			elif _waiting == "" and _stage._card_screen._root.visible:
				# 보상 전 선택지 (33층 분기·23층 용병): 첫 번째를 고름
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
	var hp: float = 0.0
	var hp_max: float = 0.0
	for m: Player in _stage.party:
		hp += maxf(0.0, float(m.hp))
		hp_max += float(m.max_hp)
	var fight: String = "hp=%.0f pot=%d kills=%d" % [100.0 * hp / maxf(hp_max, 1.0),
			_pot_start - _stage.potions_left, _kills]
	var gold_before: int = int(p["gold"])
	_stat = {"fc": 0, "fi": 0, "uc": 0, "ui": 0, "spent": 0, "shop": 0, "pack": 0}
	_manage()
	if _detail:
		var gear: Array[String] = []
		for uid: Variant in p["roster"]:
			var c: Dictionary = Collection.char_by_uid(int(uid))
			var g: Array[String] = []
			for it: Dictionary in p["items"]:
				if int(it.get("owner", 0)) == int(uid):
					g.append("%s%s+%d" % [String(it["kind"]).left(4), it["grade"], int(it["enh"])])
			gear.append("%s:%s" % [c["id"], "/".join(g)])
		print("[Detail] f=%d ok=%d t=%.1f %s | fuseC=%d upC=%d fuseI=%d upI=%d shop=%d pack=%d gold=%d->%d | %s" % [
			_stage.floor_num, 1 if ok else 0, _time, fight, _stat["fc"], _stat["uc"], _stat["fi"], _stat["ui"],
			_stat["shop"], _stat["pack"], gold_before, int(p["gold"]), " ".join(gear)])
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
	_do_advance()   # 사람처럼 전직을 상점·합성·강화보다 먼저
	var adv_saving: bool = _advance_waiting()   # 조건은 됐는데 금화만 모자라면 전직 금화를 모음 (상점·합성 안 함)
	if not adv_saving:
		_shop()
	var saving: bool = _buy_guarantee() or adv_saving
	_set_roster()
	_equip_best()
	for i: int in (0 if saving else 3):   # 합성으로 등급이 오르면 명단·장비가 바뀌니 몇 번 되풀이 (보장 캐릭터를 사려고 모으는 중이면 안 함)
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
			_stat["pack"] = int(_stat.get("pack", 0)) + 1
		while int(p["packs"].get("equip_" + size, 0)) > 0:
			var it: Dictionary = _lowest_equipped()
			if it.is_empty() or Fusion.use_pack(it, false, "equip_" + size) < 0:
				break
			_stat["pack"] = int(_stat.get("pack", 0)) + 1
	if _items == "use":
		_use_items(saving)
	_tidy_bag()


## 소모품 쓰기 (--items=use): 상점 강화석 → 명단 무기 강화 → 장인의 망치 → 성장의 두루마리 → 합성 결정
func _use_items(saving: bool) -> void:
	var p: Dictionary = GameState.profile
	if not saving and Shop.is_open() and int(p["gold"]) > 4000:
		var st: Array = Consumables.stock()
		for i: int in st.size():
			while String(st[i]["id"]) == Consumables.STONE and int(st[i]["left"]) > 0 and int(p["gold"]) > 4000:
				if Consumables.buy(i) != "":
					break
				_item_stat["buy"] = int(_item_stat.get("buy", 0)) + 1
	var weapons: Array = []
	for uid: Variant in p["roster"]:
		var w: Dictionary = Collection.equipped(int(uid), "weapon")
		if not w.is_empty():
			weapons.append(w)
	for w: Dictionary in weapons:
		var guard: int = 0
		while guard < 40:
			guard += 1
			var enh: int = int(w["enh"])
			var blessed: bool = enh >= 5 and Consumables.count(Consumables.BLESSED) > 0
			var protect: bool = enh >= 3 and Consumables.count(Consumables.PROTECT) > 0
			var r: Dictionary = Consumables.try_enhance(w, blessed, protect)
			if not bool(r["ok"]):
				break
			_item_stat["enh_" + String(r["result"])] = int(_item_stat.get("enh_" + String(r["result"]), 0)) + 1
	while Consumables.count(Consumables.HAMMER) > 0:
		var best: Dictionary = {}
		for w: Dictionary in weapons + [_lowest_equipped()]:
			if not w.is_empty() and int(w["enh"]) < Grades.enhance_cap(w["grade"]) and (best.is_empty() or Grades.rank(w) > Grades.rank(best)):
				best = w
		if best.is_empty() or Consumables.use_hammer(best) != "":
			break
		_item_stat["hammer"] = int(_item_stat.get("hammer", 0)) + 1
	while Consumables.count(Consumables.EXP_SCROLL) > 0 and not p["roster"].is_empty():
		var low: Dictionary = {}
		for uid: Variant in p["roster"]:
			var c: Dictionary = Collection.char_by_uid(int(uid))
			if int(c["level"]) < Grades.level_cap(c["grade"]) and (low.is_empty() or int(c["level"]) < int(low["level"])):
				low = c
		if low.is_empty() or Consumables.use_exp_scroll(low) != "":
			break
		_item_stat["scroll"] = int(_item_stat.get("scroll", 0)) + 1
	while Consumables.count(Consumables.FUSION_CRYSTAL) > 0 and not p["roster"].is_empty():
		var top: Dictionary = {}
		for uid: Variant in p["roster"]:
			var c: Dictionary = Collection.char_by_uid(int(uid))
			if Fusion.cap_reason(c) == "" and (top.is_empty() or float(c["fusion"]) > float(top["fusion"])):
				top = c
		if top.is_empty():
			break
		var r: Dictionary = Consumables.use_fusion_crystal(top)
		if String(r["reason"]) != "":
			break
		_item_stat["crystal"] = int(_item_stat.get("crystal", 0)) + 1
		if bool(r["grade_up"]):
			_item_stat["crystal_up"] = int(_item_stat.get("crystal_up", 0)) + 1


## 층에 들어가기 전 사냥 아이템 (--items=use): 처음 깨는 층이면 싸움에 좋은 것, 반복이면 금화·경험치·드롭
func _ready_hunt_items(f: int) -> void:
	var order: Array = ["phoenix_feather", "rage_potion", "iron_potion", "treasure_map", "lucky_clover", "gold_charm", "wisdom_charm"]
	if GameState.is_cleared(f):
		order = ["gold_charm", "wisdom_charm", "lucky_clover", "treasure_map", "rage_potion", "iron_potion", "phoenix_feather"]
	for id: String in order:
		if Consumables.pending_buffs().size() >= int(Consumables.rule("hunt_per_floor", 3)):
			break
		if Consumables.activate(id) == "":
			_item_stat["use_" + id] = int(_item_stat.get("use_" + id, 0)) + 1


## 전직: 명단에서 조건(난이도별 등급·레벨)이 된 기본 직업 캐릭터를 금화가 되는 만큼 (합성·보장 캐릭터 금화 모으기보다 먼저)
func _do_advance() -> void:
	if _advance == "off":
		return
	for uid: Variant in GameState.profile["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		var rows: Array[Dictionary] = Advance.branches(c)
		if rows.is_empty() or Advance.is_advanced(c):
			continue
		var pick: Dictionary = rows[randi() % rows.size()] if _advance == "rand" else rows[0 if _advance == "A" else 1]
		if Advance.advance(c, String(pick["id"])) == "":
			_advanced.append("%d층:%s" % [_floor, pick["id"]])
			print("[Campaign] 전직: %s → %s (다음 %d층 전, 남은 금화 %d)" % [c["id"], pick["id"], _floor, int(GameState.profile["gold"])])


## 등급·레벨 조건은 됐고 금화만 모자란 캐릭터가 명단에 있는지
func _advance_waiting() -> bool:
	if _advance == "off":
		return false
	for uid: Variant in GameState.profile["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		var rows: Array[Dictionary] = Advance.branches(c)
		if not rows.is_empty() and Advance.can_advance(c, String(rows[0]["id"])) == "ADVANCE_NO_GOLD":
			return true
	return false


## 상점 등급 조건 보장 (2026-12-01): 다음 드래곤 조건을 못 채웠고, 사면 채워지는 캐릭터가 진열돼 있으면 삼.
## 금화가 모자라면 true (모으는 중 → 합성에 금화를 안 씀). 사람도 로비 상점에서 그 칸을 보고 모으는 것과 같게
func _buy_guarantee() -> bool:
	if not Shop.is_open():
		return false
	var nd: int = Shop.next_dragon_floor()
	var owned: Array = Shop._owned_members()
	if DifficultyRules.check(nd, owned)["all_ok"]:
		return false
	var st: Array = Shop.stock()
	for i: int in st.size():
		var s: Dictionary = st[i]
		if s.get("sold", false) or String(s.get("type", "")) != "character" or Collection.is_sub(String(s["id"])):
			continue
		var more: Array = owned.duplicate()
		more.append({"class": Collection.class_of(String(s["id"])), "grade": s["grade"], "sub": false})
		if not DifficultyRules.check(nd, more)["all_ok"]:
			continue
		if int(GameState.profile["gold"]) < int(s["price"]):
			return true
		if Shop.buy(i) == "":
			_stat["shop"] = int(_stat.get("shop", 0)) + 1
			print("[Campaign] 상점(조건 보장): %s %s (금화 %d)" % [s["id"], s["grade"], int(s["price"])])
		return false
	return false


## 다음 드래곤 층(이 섹터 끝)의 도전 조건 칸 [{classes, grade, count}]
func _req_slots() -> Array:
	return Recommend.req_slots(_floor)


## 도전 조건에 이름이 나온 직업들
func _needed_classes() -> Array:
	var out: Array = []
	for s: Dictionary in _req_slots():
		for c: String in s["classes"]:
			if not out.has(c):
				out.append(c)
	return out


## 명단·장비는 로비 '추천 명단' 버튼과 같은 규칙 (scripts/meta/recommend.gd)
func _set_roster() -> void:
	GameState.profile["roster"] = Recommend.roster(_floor)


func _equip_best() -> void:
	Recommend.equip_best()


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
		var res: Dictionary = Fusion.apply(best_t, best_m, is_char)
		if not res["ok"]:
			break
		did = true
		var k: String = "c" if is_char else "i"
		_stat["f" + k] = int(_stat.get("f" + k, 0)) + 1
		if res.get("grade_up", false):
			_stat["u" + k] = int(_stat.get("u" + k, 0)) + 1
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
				_stat["shop"] = int(_stat.get("shop", 0)) + 1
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


## 인형뽑기: 가진 코인을 다 씀. 겨누는 캡슐 = 가장 쓸모 있는 것, 손 떨림은 자동 뽑기와 같게 (--claw_error=로 바꿈)
func _play_claw() -> void:
	for kind: String in [Claw.STAR, Claw.NORMAL]:
		while Claw.reason(kind) == "":
			var caps: Array = Claw.capsules(kind)
			var best: Dictionary = {}
			var best_v: float = -1.0
			for i: int in caps.size():   # 깔린 것은 걷어낼 개수만큼 덜 끌림
				var over: Array = Claw.covers(caps, i)
				var v: float = _capsule_value(caps[i]["card"]) / float(1 + over.size())
				if v > best_v:
					best_v = v
					best = caps[i] if over.is_empty() else caps[over[0]]
			var helpers: Array = []
			if _items == "use":
				for h: String in [Claw.STARDUST, Claw.TWIN, Claw.GRIP]:
					if Consumables.count(h) > 0:
						helpers.append(h)
			var r: Dictionary = Claw.pull(kind, Claw.blur(Vector2(float(best["x"]), float(best["y"]))), helpers)
			_claw_stat["pull"] = int(_claw_stat.get("pull", 0)) + 1
			if bool(r["slipped"]):
				_claw_stat["slip"] = int(_claw_stat.get("slip", 0)) + 1
			for cap: Dictionary in r["got"]:
				var t: String = String(cap["card"]["type"])
				_claw_stat[t] = int(_claw_stat.get(t, 0)) + 1


## 캡슐 겉만 보고 매기는 쓸모 (등급은 안 보임): 도전 조건 직업 > 빈 명단 > 금화가 모자라면 금화 > 합성 재료 > 장비 > 나머지
func _capsule_value(card: Dictionary) -> float:
	var p: Dictionary = GameState.profile
	match String(card["type"]):
		"character":
			var id: String = String(card["id"])
			if _needed_classes().has(Collection.class_of(id)) and not Collection.is_sub(id):
				return 100.0
			if p["chars"].size() < int(DataDB.get_tuning()["party"].get("max_members", 5)):
				return 80.0
			for uid: Variant in p["roster"]:
				if String(Collection.char_by_uid(int(uid)).get("id", "")) == id:
					return 50.0
			return 30.0
		"equip":
			return 40.0
		"gold":
			return 70.0 if int(p["gold"]) < 300 + 100 * _floor else 15.0
	return 25.0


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
	print("[Campaign] 인형뽑기: %s" % str(_claw_stat))
	if _farm > 0:
		var parts: Array[String] = []
		for sec: Variant in _repeats:
			parts.append("섹터 %d: %d판" % [int(sec), int(_repeats[sec])])
		print("[Campaign] 난이도 %d, 전체 %d판, 반복(진 판 포함) %s" % [_difficulty, _runs, ", ".join(parts) if not parts.is_empty() else "없음"])
		print("[Campaign] 전직 %d명: %s" % [_advanced.size(), ", ".join(_advanced)])
	if _stage != null:
		_item_stat["found"] = int(_item_stat.get("found", 0)) + _stage.item_drops.size()
	var weapons: Array[String] = []
	for uid: Variant in GameState.profile.get("roster", []):
		var w: Dictionary = Collection.equipped(int(uid), "weapon")
		if not w.is_empty():
			weapons.append("%s+%d" % [w["grade"], int(w["enh"])])
	print("[Campaign] 아이템 (%s): %s | 남은 %s | 명단 무기 %s" % [_items, str(_item_stat), str(Consumables.owned()), ", ".join(weapons)])
	print("[Campaign] 결과: %s (%s)" % ["통과" if _fails == 0 else "실패", why])
	_release()
	Engine.time_scale = 1.0
	SaveManager.use_dir(SaveManager.SAVE_DIR)
	get_tree().quit(0 if _fails == 0 else 1)
