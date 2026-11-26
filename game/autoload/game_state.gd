extends Node
## 전역 게임 상태 (자동 로드: GameState)
## profile = 지금 저장 슬롯의 데이터 전부 (저장은 SaveManager). 구조는 new_profile() 참고.
## run = 이번 출진 설정 (전투 속도·자동 전투·반복 횟수·자동 카드 선택), 저장하지 않음.

enum Difficulty { EASY, NORMAL, HARD }

## 마지막으로 쓴 입력 기기가 바뀜 (keyboard / xbox / playstation / deck) → 화면의 버튼 이름을 다시 씀
signal input_device_changed(device: String)

const PROFILE_VERSION: int = 1

var difficulty: Difficulty = Difficulty.NORMAL
var current_floor: int = 0
var in_battle: bool = false  # 전투 중에는 저장 금지 (기획서 9-6)
var profile: Dictionary = {}
var run: Dictionary = {"speed": 1.0, "auto": false, "repeat": 1, "repeat_left": 0, "pick": "character", "results": []}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # 일시정지 중에도 입력 기기를 알아챔
	print("[GameState] 준비됨")


func _input(event: InputEvent) -> void:
	if GameInput.note_event(event):
		input_device_changed.emit(GameInput.device)


func has_profile() -> bool:
	return not profile.is_empty()


## 새로 시작 (기획서 2-5): 고른 직업의 C 직업 캐릭터 1명 + 같은 직업 C 하위 캐릭터 2장(1장 출진)
func new_profile(diff: Difficulty, start_class: String) -> void:
	difficulty = diff
	var start: Dictionary = DataDB.get_tuning()["start"]
	profile = {
		"version": PROFILE_VERSION, "difficulty": int(diff), "start_class": start_class,
		"gold": int(start.get("gold", 0)), "uid_next": 1, "play_time": 0.0,
		"chars": [], "items": [], "roster": [],
		"packs": {"char_S": 0, "char_M": 0, "char_L": 0, "equip_S": 0, "equip_M": 0, "equip_L": 0},
		"cleared": {}, "highest": 0, "shop": {"tier": 0, "stock": []},
		"settings": {"speed": 1.0, "pick": "character"}, "flags": {},
	}
	# 어려움 시작 보너스 (기획서 8-1): 시작 직업 캐릭터 B, 금화 +5,000
	var main_grade: String = start["grade"]
	if diff == Difficulty.HARD:
		var bonus: Dictionary = DataDB.get_tuning().get("difficulty", {}).get("hard_start", {})
		main_grade = String(bonus.get("grade", main_grade))
		profile["gold"] = int(profile["gold"]) + int(bonus.get("bonus_gold", 0))
	var main: Dictionary = Collection.add_char(start_class, main_grade)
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
	print("[GameState] 새로 시작: %s, 난이도 %d" % [start_class, int(diff)])


func load_profile(data: Dictionary) -> void:
	profile = data
	for it: Variant in profile.get("items", []):   # 추가 옵션이 생기기 전 저장: 모자란 옵션을 채움
		EquipOptions.fill(it as Dictionary)
	difficulty = int(data.get("difficulty", 1)) as Difficulty
	current_floor = mini(int(data.get("highest", 0)) + 1, int(DataDB.get_tuning()["floors"].get("max_floor", 20)))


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


func on_floor_cleared(floor_num: int, member_uids: Array) -> Dictionary:
	var prog: Dictionary = DataDB.get_tuning()["progression"]
	var first: bool = not is_cleared(floor_num)
	var exp: int = roundi(float(prog["floor_exp"]) * floor_num * (1.0 if first else float(prog["repeat_mult"])) * exp_mult(floor_num))
	var levels: Dictionary = {}
	for uid: Variant in member_uids:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		if not c.is_empty():
			levels[int(uid)] = Collection.add_char_exp(c, exp)
	profile["cleared"][str(floor_num)] = true
	profile["highest"] = maxi(int(profile.get("highest", 0)), floor_num)
	if first:
		Shop.on_floor_first_clear(floor_num)
	var unlocked: bool = DifficultyRules.on_floor_cleared(floor_num)
	Achievements.on_floor_cleared(floor_num)
	return {"first": first, "exp": exp, "levels": levels, "hard_unlocked": unlocked}
