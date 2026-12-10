class_name Demo
extends RefCounted
## 체험판(데모) 모드 (기획서 9-8 '1~10층 체험판'). 내보내기 설정 '데모'의 기능 태그 demo, 또는 실행 인자 --demo로 켬.
## 켜지면 tuning demo 값으로 덮어씀: 마지막 층(max_floor) 10, 어려움 해금 없음.
## 데모 빌드는 내보내기 설정에서 11층 이후 그림(배경·몬스터·보스)을 빼서, 파일을 뜯어도 게임 전체가 나오지 않음.


static var forced: bool = false   # 테스트용


static func is_demo() -> bool:
	return forced or OS.has_feature("demo") or OS.get_cmdline_user_args().has("--demo")


## DataDB가 조절값을 처음 읽을 때 부름: 데모면 층 수 등을 데모 값으로
static func apply(tuning: Dictionary) -> void:
	if not is_demo() or not tuning.has("demo"):
		return
	var d: Dictionary = tuning["demo"]
	tuning["floors"]["max_floor"] = int(d.get("max_floor", 10))
	print("[Demo] 체험판 모드: %d층까지" % int(tuning["floors"]["max_floor"]))


## 체험판 마지막 층을 깼는지 (이 층 다음은 없음)
static func is_last_floor(floor_num: int) -> bool:
	return is_demo() and floor_num >= int(DataDB.get_tuning()["floors"]["max_floor"])


## 체험판 새로 시작에서 전직 갈래를 고르는지 (tuning demo.start_advance, 2026-12-10)
static func picks_advance() -> bool:
	return is_demo() and bool(DataDB.get_tuning().get("demo", {}).get("start_advance", false))


## 전직한 채 시작하는 캐릭터의 등급·레벨
static func advance_grade() -> String:
	return String(DataDB.get_tuning().get("demo", {}).get("advance_grade", "C"))


static func advance_level() -> int:
	return int(DataDB.get_tuning().get("demo", {}).get("advance_level", 1))
