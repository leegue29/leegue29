extends Node
## 같은 캐릭터 두 장 출진 금지 (기획서 5장 "같은 캐릭터는 한 번만", 2026-12-09) 점검.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/roster_unique_check.tscn

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[RosterUniqueCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_helper_and_grid()
	_recommend()
	_preset_and_load()
	await _lobby()
	GameState.profile = {}
	print("[RosterUniqueCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## 명단에 있는 id 중복 수
func _dups(roster: Array) -> int:
	var seen: Dictionary = {}
	var n: int = 0
	for uid: Variant in roster:
		var id: String = String(Collection.char_by_uid(int(uid)).get("id", ""))
		if seen.has(id):
			n += 1
		seen[id] = true
	return n


func _helper_and_grid() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var main: int = int(p["roster"][0])
	var sq1: int = int(p["roster"][1])
	var sq2: Dictionary = Collection.add_char("squire", "C")
	var elf: Dictionary = Collection.add_char("elf", "C")
	_ok(Collection.roster_same_char(int(sq2["uid"]), p["roster"]) == sq1, "도우미: 두 번째 스콰이어는 명단의 스콰이어와 같은 캐릭터")
	_ok(Collection.roster_same_char(int(elf["uid"]), p["roster"]) == 0, "도우미: 엘프는 겹치지 않음")
	_ok(Collection.roster_same_char(sq1, p["roster"]) == 0, "도우미: 자기 자신은 겹침이 아님")
	# 칸 배치: 빈 칸에 두 번째 스콰이어 → 막힘
	var grid: Array = Collection.formation_grid()
	var empty: Vector2i = Vector2i(-1, -1)
	for r: int in 3:
		for k: int in 3:
			if int(grid[r][k]) == 0 and empty.x < 0:
				empty = Vector2i(r + 1, k)
	_ok(Collection.place_in_grid(int(sq2["uid"]), empty.x, empty.y) == "SORTIE_SAME_CHAR" and not p["roster"].has(int(sq2["uid"])),
			"빈 칸에 같은 캐릭터를 놓으면 SORTIE_SAME_CHAR")
	# 메인 파이터 칸에 두 번째 스콰이어 → 막힘 (다른 스콰이어가 명단에 있음)
	var main_c: Dictionary = Collection.char_by_uid(main)
	_ok(Collection.place_in_grid(int(sq2["uid"]), Collection.row_of(main_c), int(main_c.get("cell", 0))) == "SORTIE_SAME_CHAR",
			"다른 캐릭터 칸과 바꿔 넣어도 같은 캐릭터가 남으면 막힘")
	# 스콰이어 칸에 두 번째 스콰이어 → 바꿔 넣기는 허용
	var sq1_c: Dictionary = Collection.char_by_uid(sq1)
	var err: String = Collection.place_in_grid(int(sq2["uid"]), Collection.row_of(sq1_c), int(sq1_c.get("cell", 0)))
	_ok(err == "" and p["roster"].has(int(sq2["uid"])) and not p["roster"].has(sq1), "같은 캐릭터끼리 칸을 바꿔 넣는 건 됨")
	_ok(Collection.place_in_grid(int(elf["uid"]), empty.x, empty.y) == "" and p["roster"].has(int(elf["uid"])), "다른 캐릭터는 빈 칸에 들어감")
	_ok(_dups(p["roster"]) == 0, "칸 배치 뒤 명단에 겹침 없음: %s" % str(p["roster"]))


func _recommend() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	for i: int in 4:
		Collection.add_char("squire", "B")
	Collection.add_char("fighter", "C")
	var r: Array = Recommend.roster(2)
	_ok(_dups(r) == 0, "추천 명단: 스콰이어 여러 장이어도 한 장만 (%d명)" % r.size())
	for cls: String in ["elf", "mage", "thief", "dwarf", "cleric"]:
		Collection.add_char(cls, "C")
	r = Recommend.roster(2)
	_ok(_dups(r) == 0 and r.size() == int(DataDB.get_tuning()["party"]["max_members"]), "캐릭터가 많으면 서로 다른 5명 (%d명)" % r.size())
	for f: int in [1, 10, 19, 20, 39, 40]:
		_ok(_dups(Recommend.roster(f)) == 0, "%d층 추천 명단 겹침 없음" % f)


func _preset_and_load() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var sq2: Dictionary = Collection.add_char("squire", "C")
	var first: Array = p["roster"].duplicate()
	Collection.presets()[0] = first + [int(sq2["uid"])]
	_ok(Collection.preset_load(0) == 1 and p["roster"] == first, "프리셋에 같은 캐릭터가 둘이면 뒤의 것은 빼고 불러옴")
	# 예전 저장(겹친 명단)을 불러오면 뒤의 것을 뺌
	p["roster"] = first + [int(sq2["uid"])]
	SaveManager.save_current()
	GameState.load_profile(SaveManager.load_slot(int(GameState.difficulty)))
	var loaded: Array = (GameState.profile["roster"] as Array).map(func(v: Variant) -> int: return int(v))
	_ok(loaded == first.map(func(v: Variant) -> int: return int(v)), "겹친 명단 저장을 불러오면 고쳐짐: %s" % str(loaded))


func _lobby() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var sq2: Dictionary = Collection.add_char("squire", "C")
	var elf: Dictionary = Collection.add_char("elf", "C")
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	var before: int = p["roster"].size()
	lobby.call("_toggle_roster", int(sq2["uid"]))
	_ok(p["roster"].size() == before and not p["roster"].has(int(sq2["uid"])), "로비 출진 버튼: 같은 캐릭터는 안 들어감")
	lobby.call("_toggle_roster", int(elf["uid"]))
	_ok(p["roster"].has(int(elf["uid"])), "로비 출진 버튼: 다른 캐릭터는 들어감")
	lobby.call("_recommend")
	lobby.call("_recommend")
	await get_tree().process_frame
	_ok(_dups(p["roster"]) == 0, "로비 추천 버튼 뒤 겹침 없음: %s" % str(p["roster"]))
	_ok(tr("SORTIE_SAME_CHAR") != "SORTIE_SAME_CHAR", "안내 문구 번역 키 있음: %s" % tr("SORTIE_SAME_CHAR"))
	lobby.queue_free()
	await get_tree().process_frame
