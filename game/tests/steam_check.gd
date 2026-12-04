extends Node
## Steam 연결 점검 (로드맵 8단계, autoload/steam_service.gd).
## 1) GodotSteam이 없을 때: 게임이 그대로 돌아가고 업적은 계정 데이터에만 남음
## 2) 가짜 Steam 객체를 끼워서: 업적 올리기·API 이름·시작할 때 맞추기·언어 따라가기·설정이 먼저
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/steam_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0


## GodotSteam 대신 쓰는 가짜 (함수 이름·돌려주는 모양만 같게)
class FakeSteam:
	extends Object
	var achieved: Dictionary = {}
	var stored: int = 0
	var lang: String = "english"
	func setAchievement(api: String) -> bool:
		achieved[api] = true
		return true
	func getAchievement(api: String) -> Dictionary:
		return {"ret": true, "achieved": achieved.has(api)}
	func storeStats() -> bool:
		stored += 1
		return true
	func getCurrentGameLanguage() -> String:
		return lang
	var cloud_account: bool = true
	var cloud_app: bool = false
	func isCloudEnabledForAccount() -> bool:
		return cloud_account
	func isCloudEnabledForApp() -> bool:
		return cloud_app


func _ok(cond: bool, text: String) -> void:
	print("[SteamCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	_without_plugin()
	_with_fake()
	SteamService._steam = null
	SteamService.ready_ok = false
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.profile = {}
	print("[SteamCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _without_plugin() -> void:
	# 플러그인이 있어도 Steam 클라이언트가 꺼져 있으면(테스트·CI) 연결 안 됨. Steam을 켜고 돌리면 이 점검은 건너뜀
	# 아래 점검은 Steam이 없는 상태로 돌림 (Steam이 켜져 있어도 시험 앱 480에 업적을 올리지 않게)
	print("[SteamCheck] 플러그인 %s, Steam %s" % ["있음" if Engine.has_singleton("Steam") else "없음", SteamService.status_text])
	_ok(SteamService.status_text != "off", "SteamService가 시작할 때 상태를 정함 (%s)" % SteamService.status_text)
	SteamService.ready_ok = false
	_ok(Achievements._unlock("first_fusion") and Achievements.is_unlocked("first_fusion"), "Steam 없이도 업적은 계정 데이터에 달성")
	_ok(not SteamService.unlock("first_fusion") and SteamService.sync_achievements() == 0, "Steam 없으면 올리기·맞추기는 아무 일 없음")
	_ok(SteamService.steam_language() == "", "Steam 없으면 언어는 설정 기본값 그대로")
	var cfg: Dictionary = DataDB.get_tuning()["steam"]
	_ok(int(cfg["app_id"]) > 0, "앱 번호 %d (480 = Valve 시험용, 출시 전 진짜 번호로)" % int(cfg["app_id"]))


func _with_fake() -> void:
	var fake: FakeSteam = FakeSteam.new()
	SteamService._steam = fake
	SteamService.ready_ok = true
	_ok(SteamService.api_name("dragon_green") == "ACH_DRAGON_GREEN", "API 이름 기본값: ACH_ + id 대문자")
	# 시작할 때 맞추기: 계정에 달성(first_fusion)이 있으면 Steam에도
	var n: int = SteamService.sync_achievements()
	_ok(n == 1 and fake.achieved.has("ACH_FIRST_FUSION") and fake.stored >= 1, "시작할 때 이미 달성한 업적을 Steam에 맞춤 (%d개)" % n)
	_ok(SteamService.sync_achievements() == 0, "Steam에 이미 있으면 다시 안 올림")
	# 새로 달성하면 바로 Steam에
	_ok(Achievements._unlock("party_of_five") and fake.achieved.has("ACH_PARTY_OF_FIVE"), "새 업적을 달성하면 바로 Steam에 올림")
	# 언어: 고른 적 없으면 Steam 언어
	SaveManager.account["settings"] = {}
	fake.lang = "koreana"
	_ok(GameSettings.get_value("language") == "ko", "언어를 고른 적 없으면 Steam 언어(koreana → ko)")
	fake.lang = "schinese"
	_ok(GameSettings.get_value("language") == "zh_CN", "schinese → zh_CN")
	fake.lang = "french"
	_ok(GameSettings.get_value("language") == String(GameSettings.items()["language"]["default"]), "모르는 언어면 기본값")
	GameSettings.set_value("language", "en")
	fake.lang = "koreana"
	_ok(GameSettings.get_value("language") == "en", "설정에서 고른 언어가 Steam 언어보다 먼저")
	# 업적 10개 모두 번역 이름이 있음 (Steamworks에 등록할 이름·설명)
	var missing: Array = []
	for a: Dictionary in Achievements.list():
		var id: String = String(a["id"])
		if Achievements.title(id) == "ACH_" + id.to_upper() or Achievements.desc(id) == "ACH_" + id.to_upper() + "_DESC":
			missing.append(id)
	_ok(missing.is_empty(), "업적 %d개 이름·설명 번역 있음 %s" % [Achievements.list().size(), str(missing)])
	# 클라우드 상태 (Auto-Cloud 확인용)
	var c1: String = SteamService.cloud_status()
	fake.cloud_app = true
	var c2: String = SteamService.cloud_status()
	fake.cloud_account = false
	_ok(c1 == "앱에서 꺼짐" and c2 == "켜짐" and SteamService.cloud_status() == "계정에서 꺼짐", "클라우드 상태: %s → %s → %s" % [c1, c2, SteamService.cloud_status()])
	SteamService._steam = null
	fake.free()
