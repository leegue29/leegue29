extends Node
## 체험판 데이터 빼기 점검 (DemoStrip, 2026-11-27 플레이 테스트 3-3). 실제 1~10층 플레이는
##   campaign_check -- --demo_strip --to=10

var _fails: int = 0


func _ok(cond: bool, msg: String) -> void:
	print("[DemoCheck] %s %s" % ["OK  " if cond else "FAIL", msg])
	if not cond:
		_fails += 1


func _ready() -> void:
	var tuning: Dictionary = DataDB.get_tuning().duplicate(true)
	var max_floor: int = DemoStrip.demo_max_floor(tuning)
	_ok(max_floor == 10, "체험판 층 수 10")
	# CSV
	var s1: Array[Dictionary] = DataDB.get_table("floors_sector1")
	_ok(DemoStrip.strip_rows("floors_sector1", s1, max_floor).size() == 10, "섹터 1 층 표는 1~10층만 남음")
	_ok(DemoStrip.strip_rows("floors_sector2", DataDB.get_table("floors_sector2"), max_floor).is_empty(), "섹터 2 층 표는 비움")
	_ok(DemoStrip.strip_rows("monsters_tier2", DataDB.get_table("monsters_tier2"), max_floor).is_empty(), "21층 이후 몬스터 표는 비움")
	var m1: Array[Dictionary] = DemoStrip.strip_rows("monsters_tier1", DataDB.get_table("monsters_tier1"), max_floor)
	_ok(m1.size() > 0 and m1.all(func(r: Dictionary) -> bool: return int(r["first_floor"]) <= 10), "1~10층 몬스터만 남음 (%d)" % m1.size())
	_ok(DemoStrip.strip_rows("dragons", DataDB.get_table("dragons"), max_floor).is_empty(), "드래곤 표 비움")
	_ok(DemoStrip.strip_rows("sectors", DataDB.get_table("sectors"), max_floor).size() == 1, "섹터 이야기는 섹터 1만")
	_ok(DemoStrip.strip_rows("grades", DataDB.get_table("grades"), max_floor).size() == DataDB.get_table("grades").size(), "층과 관계없는 표는 그대로")
	# CSV 쓰기·읽기 (따옴표·쉼표)
	var path: String = "user://test_saves/demo_csv.csv"
	DirAccess.make_dir_recursive_absolute("user://test_saves/")
	var rows: Array[Dictionary] = DataDB.get_table("sectors")
	var hdr: PackedStringArray = PackedStringArray(rows[0].keys())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(DemoStrip.write_csv(hdr, rows))
	f.close()
	var back: Dictionary = DemoStrip.read_csv(path)
	_ok(back["rows"].size() == rows.size() and back["rows"][0] == rows[0], "CSV 다시 쓰고 읽어도 같음 (쉼표·따옴표 칸)")
	# tuning
	var ff: Dictionary = DemoStrip.first_floor_map({"monsters_tier1": DataDB.get_table("monsters_tier1"),
			"monsters_tier2": DataDB.get_table("monsters_tier2")})
	var n: int = DemoStrip.strip_tuning(tuning, max_floor, ff)
	_ok(n > 0, "tuning에서 %d개 뺌" % n)
	var bosses: Array = tuning["bosses"].keys().filter(func(k: String) -> bool: return not k.begins_with("_"))
	_ok(bosses.size() > 0 and bosses.all(func(k: String) -> bool: return int(tuning["bosses"][k]["floor"]) <= 10), "보스는 10층까지만 (%s)" % str(bosses))
	var mons: Array = tuning["monsters"].keys().filter(func(k: String) -> bool: return not k.begins_with("_"))
	_ok(mons.size() == m1.size() and mons.all(func(k: String) -> bool: return k.is_valid_int() and int(ff.get(k, 99)) <= 10),
			"몬스터 설정은 10층까지 나오는 것만 %d개 (영주 같은 뒤 층 특수 몬스터도 뺌)" % mons.size())
	var fl: Dictionary = tuning["floors"]
	_ok(fl["events"].has("3") and not fl["events"].has("13") and fl["gimmicks"].keys().all(func(k: String) -> bool: return k.begins_with("_")) and fl["branches"].is_empty(), "층 이벤트·기믹·분기는 10층까지만")
	_ok(fl["backgrounds"].keys() == ["1"] and int(fl["max_floor"]) == 10, "배경은 섹터 1, max_floor 10")
	var no_bosses: Dictionary = tuning.duplicate(true)
	no_bosses.erase("achievements")   # 업적 조건 값(boss: silver_dragon)은 스팀 업적 목록이라 남김
	_ok(not JSON.stringify(no_bosses).contains("cryos") and not JSON.stringify(no_bosses).contains("silver_dragon"), "다른 표의 뒤 층 보스 이름 키도 뺌 (업적 조건 빼고)")
	_ok(DataDB.get_tuning()["bosses"].size() > tuning["bosses"].size(), "원본 데이터는 그대로")
	var meta: Dictionary = {"bosses/boss_silver_dragon": {}, "monsters/mob_001": {}, "monsters/mob_040": {}, "backgrounds/ch02/1sky": {}}
	var gone: int = DemoStrip.strip_sprite_meta(meta, PackedStringArray([" assets/backgrounds/ch02/*", " assets/monsters/mob_040.png", " assets/bosses/boss_silver_dragon.png"]))
	_ok(gone == 3 and meta.keys() == ["monsters/mob_001"], "빠지는 그림의 sprite_meta 정보도 뺌")
	print("[DemoCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
