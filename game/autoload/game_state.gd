extends Node
## 전역 게임 상태 (자동 로드: GameState)
## profile = 지금 저장 슬롯의 데이터 전부 (저장은 SaveManager). 구조는 new_profile() 참고.
## run = 이번 출진 설정 (전투 속도·자동 전투·반복 횟수), 저장하지 않음.

enum Difficulty { EASY, NORMAL, HARD }

## 마지막으로 쓴 입력 기기가 바뀜 (keyboard / xbox / playstation / deck) → 화면의 버튼 이름을 다시 씀
signal input_device_changed(device: String)

const PROFILE_VERSION: int = 2   # 2: 캐릭터 advance(전직)·profile.materials (2026-12-07)

var difficulty: Difficulty = Difficulty.NORMAL
var current_floor: int = 0
var in_battle: bool = false  # 전투 중에는 저장 금지 (기획서 9-6)
var profile: Dictionary = {}
var run: Dictionary = {"speed": 1.0, "auto": false, "repeat": 1, "repeat_left": 0, "results": []}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # 일시정지 중에도 입력 기기를 알아챔
	print("[GameState] 준비됨")


func _input(event: InputEvent) -> void:
	if GameInput.note_event(event):
		input_device_changed.emit(GameInput.device)


func has_profile() -> bool:
	return not profile.is_empty()


## 새로 시작 (기획서 2-5): 고른 직업의 C 직업 캐릭터 1명 + 같은 직업 C 하위 캐릭터 2장(1장 출진)
## start_advance: 체험판에서 고른 전직 갈래 (Demo.picks_advance). 시작 직업 캐릭터가 그 갈래로 전직한 채 시작
func new_profile(diff: Difficulty, start_class: String, start_advance: String = "") -> void:
	difficulty = diff
	var start: Dictionary = DataDB.get_tuning()["start"]
	profile = _blank_profile(int(diff), start_class)
	profile["gold"] = int(start.get("gold", 0))
	# 어려움 시작 보너스 (기획서 8-1): 시작 직업 캐릭터 B, 금화 +5,000
	var main_grade: String = start["grade"]
	if diff == Difficulty.HARD:
		var bonus: Dictionary = DataDB.get_tuning().get("difficulty", {}).get("hard_start", {})
		main_grade = String(bonus.get("grade", main_grade))
		profile["gold"] = int(profile["gold"]) + int(bonus.get("bonus_gold", 0))
		profile["shop"]["tier"] = int(bonus.get("shop_tier", 0))   # 금화를 1~10층에도 쓰게 상점을 처음부터 엶
	if start_advance != "":
		main_grade = Demo.advance_grade()
	var main: Dictionary = Collection.add_char(start_class, main_grade)
	if start_advance != "" and Advance.is_branch_of(main, start_advance):
		main["advance"] = start_advance
		main["level"] = mini(Demo.advance_level(), Grades.level_cap(main_grade))
		profile["start_advance"] = start_advance
	var sub_id: String = Collection.sub_of(start_class)
	var subs: Array = []
	for i: int in int(start["sub_copies"]):
		subs.append(Collection.add_char(sub_id, start["grade"]))
	profile["roster"] = [main["uid"], subs[0]["uid"]]
	if start.get("equipment", false):
		var tuning: Dictionary = DataDB.get_tuning()
		for c: Dictionary in [main, subs[0]]:
			Collection.equip(int(c["uid"]), int(Collection.add_item(tuning["class_weapon"][start_class], start["grade"])["uid"]))
			Collection.equip(int(c["uid"]), int(Collection.add_item(tuning["class_armor"][start_class], start["grade"])["uid"]))
	current_floor = 1
	if Shop.is_open():
		Shop.refresh_stock()
	Claw.add_coins(Claw.NORMAL, int(Claw.cfg()["start_coins"]))   # 첫 전투 전에 인형뽑기를 해 보게
	set_flag("starter_pack", "pending")   # 튜토리얼 영상 뒤 첫 로비에서 초보팩 (CardRewards.open_starter_pack)
	print("[GameState] 새로 시작: %s%s, 난이도 %d" % [start_class, (" → " + start_advance) if start_advance != "" else "", int(diff)])


## 빈 저장 구조 (새로 시작과 불러오기 검사가 같이 씀)
func _blank_profile(diff: int, start_class: String) -> Dictionary:
	return {
		"version": PROFILE_VERSION, "difficulty": diff, "start_class": start_class,
		"gold": 0, "uid_next": 1, "play_time": 0.0,
		"chars": [], "items": [], "roster": [],
		"packs": {"char_S": 0, "char_M": 0, "char_L": 0, "equip_S": 0, "equip_M": 0, "equip_L": 0},
		"cleared": {}, "highest": 0, "shop": {"tier": 0, "stock": []},
		"materials": {Advance.OBLIVION_WATER: 0}, "buffs": [], "claw": {},
		"settings": {"speed": 1.0, "pick": "character"}, "flags": {},
	}


func load_profile(data: Dictionary) -> void:
	var fixes: int = sanitize(data)
	if fixes > 0:
		push_warning("[GameState] 불러온 저장에서 %d곳을 고침" % fixes)
	profile = data
	for it: Variant in profile.get("items", []):   # 추가 옵션이 생기기 전 저장: 모자란 옵션을 채움
		EquipOptions.fill(it as Dictionary)
	difficulty = int(data.get("difficulty", 1)) as Difficulty
	current_floor = mini(int(data.get("highest", 0)) + 1, int(DataDB.get_tuning()["floors"].get("max_floor", 20)))


## 불러온 저장 검사: 빠진 키는 기본값, 숫자는 범위 안으로, 모르는 캐릭터·장비와 없는 uid는 뺌.
## data를 그 자리에서 고치고, 고친 곳 수를 돌려줌 (예전 버전 저장·손으로 고친 파일에서 로비가 멈추지 않게)
func sanitize(data: Dictionary) -> int:
	var fixes: int = 0
	var blank: Dictionary = _blank_profile(clampi(int(data.get("difficulty", 1)), 0, 2), String(data.get("start_class", "fighter")))
	for key: String in blank:
		if not data.has(key) or typeof(data[key]) != typeof(blank[key]) and not (blank[key] is float and data[key] is int):
			data[key] = blank[key]
			fixes += 1
		elif blank[key] is Dictionary:
			for sub: String in blank[key]:
				if not (data[key] as Dictionary).has(sub):
					data[key][sub] = blank[key][sub]
					fixes += 1
	if int(data["difficulty"]) != clampi(int(data["difficulty"]), 0, 2):
		data["difficulty"] = clampi(int(data["difficulty"]), 0, 2)
		fixes += 1
	var max_floor: int = int(DataDB.get_tuning()["floors"].get("max_floor", 20))
	var fixed_num: Callable = func(v: Variant, lo: int, hi: int) -> int: return clampi(int(v), lo, hi)
	for pair: Array in [["gold", 0, 2000000000], ["highest", 0, max_floor]]:
		var v: int = fixed_num.call(data[pair[0]], pair[1], pair[2])
		if v != int(data[pair[0]]):
			data[pair[0]] = v
			fixes += 1
	for k: String in data["packs"]:
		if int(data["packs"][k]) < 0:
			data["packs"][k] = 0
			fixes += 1
	for k: Variant in data["materials"].keys():
		var n: Variant = data["materials"][k]
		if not (n is int or n is float) or int(n) < 0:
			data["materials"][k] = 0   # 재료 개수가 숫자가 아니거나 음수
			fixes += 1
	# 캐릭터
	var char_ids: Array[String] = Collection.class_ids()
	for c: String in Collection.class_ids():
		var sub: String = Collection.sub_of(c)
		if sub != "":
			char_ids.append(sub)
	var seen: Dictionary = {}
	var max_uid: int = 0
	var chars: Array = []
	for e: Variant in data["chars"]:
		if not (e is Dictionary) or not e.has("uid") or not char_ids.has(String(e.get("id", ""))) or seen.has(int(e["uid"])):
			fixes += 1
			continue
		fixes += _fix_entry(e, Grades.level_cap(_fixed_grade(e)))
		fixes += Advance.sanitize_char(e)
		seen[int(e["uid"])] = true
		max_uid = maxi(max_uid, int(e["uid"]))
		chars.append(e)
	data["chars"] = chars
	# 장비
	var kinds: Array[String] = Collection.item_kinds()
	var items: Array = []
	for e: Variant in data["items"]:
		if not (e is Dictionary) or not e.has("uid") or not kinds.has(String(e.get("kind", ""))) or seen.has(int(e["uid"])):
			fixes += 1
			continue
		fixes += _fix_entry(e, 0)
		for key: String in ["element", "set"]:
			if not (e.get(key, "") is String):
				e[key] = ""
				fixes += 1
		var enh: int = clampi(int(e.get("enh", 0)), 0, Grades.enhance_cap(e["grade"]))
		if enh != int(e.get("enh", 0)) or not e.has("enh"):
			e["enh"] = enh
			fixes += 1
		if int(e.get("enh_exp", 0)) < 0 or not e.has("enh_exp") or enh >= Grades.enhance_cap(e["grade"]) and int(e["enh_exp"]) != 0:
			e["enh_exp"] = 0   # 없거나 음수면 팩을 쓸 때 멈춤, 상한이면 0 (Collection.add_item_exp와 같게)
			fixes += 1
		if int(e.get("owner", 0)) != 0 and not seen.has(int(e["owner"])):
			e["owner"] = 0   # 없는 캐릭터가 끼고 있던 장비
			fixes += 1
		if not (e.get("opts", []) is Array):
			e["opts"] = []
			fixes += 1
		seen[int(e["uid"])] = true
		max_uid = maxi(max_uid, int(e["uid"]))
		items.append(e)
	data["items"] = items
	# 출진 명단: 있는 캐릭터만, 겹치지 않게, 최대 인원까지
	var roster: Array = []
	var roster_ids: Dictionary = {}   # 기획서 5장: 같은 캐릭터는 한 번만
	for uid: Variant in data["roster"]:
		var u: int = int(uid) if (uid is int or uid is float) else 0
		var char_id: String = ""
		for c: Dictionary in chars:
			if int(c["uid"]) == u:
				char_id = String(c.get("id", ""))
		if char_id != "" and not roster.has(u) and not roster_ids.has(char_id) and roster.size() < int(DataDB.get_tuning()["party"]["max_members"]):
			roster.append(u)
			roster_ids[char_id] = true
		else:
			fixes += 1
	data["roster"] = roster
	if int(data["uid_next"]) <= max_uid:
		data["uid_next"] = max_uid + 1
		fixes += 1
	fixes += Consumables.sanitize(data)   # 다음 층 사냥 아이템·상점 아이템 칸
	fixes += Claw.sanitize(data)
	return fixes


func _fixed_grade(e: Dictionary) -> String:
	if not Grades.ORDER.has(String(e.get("grade", ""))):
		e["grade"] = "C"
	return String(e["grade"])


## 캐릭터·장비 공통 값: 등급, 별, 합성 막대, 레벨(level_cap > 0일 때). 고친 곳 수
func _fix_entry(e: Dictionary, level_cap: int) -> int:
	var fixes: int = 0
	if not Grades.ORDER.has(String(e.get("grade", ""))):
		e["grade"] = "C"
		fixes += 1
	var stars: int = clampi(int(e.get("stars", 0)), 0, Grades.max_stars() if Grades.is_max(e["grade"]) else 0)
	if stars != int(e.get("stars", 0)):
		e["stars"] = stars
		fixes += 1
	var fusion: float = clampf(float(e.get("fusion", 0.0)), 0.0, 0.999)
	if not is_equal_approx(fusion, float(e.get("fusion", 0.0))):
		e["fusion"] = fusion
		fixes += 1
	if level_cap > 0:
		var lv: int = clampi(int(e.get("level", 1)), 1, level_cap)
		if lv != int(e.get("level", 1)):
			e["level"] = lv
			fixes += 1
		if int(e.get("exp", 0)) < 0 or not e.has("exp"):
			e["exp"] = 0
			fixes += 1
	return fixes


## 스토리 분기 플래그 (예: lord_choice = trust / survivors). 저장 데이터가 없으면 tuning floors.branches의 default
func get_flag(flag: String) -> String:
	var flags: Dictionary = profile.get("flags", {})
	if flags.has(flag):
		return String(flags[flag])
	for f: String in DataDB.get_tuning()["floors"].get("branches", {}):
		var b: Dictionary = DataDB.get_tuning()["floors"]["branches"][f]
		if b is Dictionary and String(b.get("flag", "")) == flag:
			return String(b.get("default", ""))
	return ""


func set_flag(flag: String, value: String) -> void:
	if profile.is_empty():
		return
	if not profile.has("flags"):
		profile["flags"] = {}
	profile["flags"][flag] = value


func has_flag(flag: String) -> bool:
	return profile.get("flags", {}).has(flag)


func is_cleared(floor_num: int) -> bool:
	return profile.get("cleared", {}).has(str(floor_num))


## 층을 깼을 때: 출진한 전원 경험치(같은 양, 기획서 2-7), 클리어 기록, 상점 단계
## 돌려줌: {first: 처음 클리어인지, exp: 받은 경험치, levels: {uid: 오른 레벨}, hard_unlocked: 어려움이 막 열렸는지}
## 난이도별 층 경험치 배율 (tuning progression.exp_by_difficulty[난이도] [[이 층까지, 배율]], 없으면 1)
func exp_mult(floor_num: int) -> float:
	for step: Variant in DataDB.get_tuning()["progression"].get("exp_by_difficulty", {}).get(str(int(difficulty)), []):
		if floor_num <= int(step[0]):
			return float(step[1])
	return 1.0


## 재도전 보정 (tuning balance.retry_assist): 처음 깨기 전 이 층에서 전멸한 횟수
func retry_count(floor_num: int) -> int:
	return int(get_flag("retry_%d" % floor_num)) if not is_cleared(floor_num) else 0


func add_retry(floor_num: int) -> void:
	if not profile.is_empty() and not is_cleared(floor_num):
		set_flag("retry_%d" % floor_num, str(retry_count(floor_num) + 1))


## exp_bonus: 지혜의 부적 같은 소모품 경험치 배율
func on_floor_cleared(floor_num: int, member_uids: Array, exp_bonus: float = 1.0) -> Dictionary:
	var prog: Dictionary = DataDB.get_tuning()["progression"]
	var first: bool = not is_cleared(floor_num)
	var exp: int = roundi(float(prog["floor_exp"]) * floor_num * (1.0 if first else float(prog["repeat_mult"])) * exp_mult(floor_num) * exp_bonus)
	var levels: Dictionary = {}
	for uid: Variant in member_uids:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		if not c.is_empty():
			levels[int(uid)] = Collection.add_char_exp(c, exp)
	profile["cleared"][str(floor_num)] = true
	profile.get("flags", {}).erase("retry_%d" % floor_num)   # 재도전 보정 횟수 지움
	profile["highest"] = maxi(int(profile.get("highest", 0)), floor_num)
	if first:
		Shop.on_floor_first_clear(floor_num)
		Claw.on_floor_first_clear()
	Consumables.on_floor_cleared()   # 상점 아이템 진열은 층을 깰 때마다 바뀜
	var unlocked: bool = DifficultyRules.on_floor_cleared(floor_num)
	Achievements.on_floor_cleared(floor_num)
	return {"first": first, "exp": exp, "levels": levels, "hard_unlocked": unlocked}
