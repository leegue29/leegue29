extends Node
## Steam 연결 (로드맵 8단계, 기획서 9-8 업적). GodotSteam(GDExtension)이 있을 때만 동작하고,
## 없으면(에디터·테스트·플러그인을 아직 안 넣은 빌드) 아무것도 안 해서 게임은 그대로 돌아감.
## - 시작할 때 Steam 초기화 (앱 번호는 tuning steam.app_id, 체험판은 steam.demo_app_id)
## - 업적: Achievements._unlock이 unlock()을 부름. 시작할 때 계정 데이터에 이미 달성한 업적도 Steam에 맞춤(sync_achievements)
##   Steam 쪽 업적 이름(API 이름)은 tuning steam.achievement_api[id], 없으면 "ACH_" + id 대문자
## - 언어: 설정에서 고른 적이 없으면 Steam 언어(koreana·english·schinese)를 따름 (GameSettings.get_value)
## - 클라우드 저장은 코드가 아니라 Steamworks의 Steam 자동 클라우드 설정으로 함 (웜스파이어_스팀준비.md)
## GodotSteam 함수는 이름으로 부름(call): 플러그인이 없어도 스크립트 오류가 안 나게.

var ready_ok: bool = false     # Steam이 켜져 있고 초기화가 됐는지
var status_text: String = "off"
var _steam: Object = null


func _ready() -> void:
	var cfg: Dictionary = _cfg()
	if not bool(cfg.get("enabled", true)):
		status_text = "꺼짐 (tuning steam.enabled)"
		return
	if not Engine.has_singleton("Steam"):
		status_text = "GodotSteam 없음"
		print("[Steam] GodotSteam이 없어 Steam 기능 없이 실행")
		return
	_steam = Engine.get_singleton("Steam")
	var app_id: int = int(cfg.get("app_id", 0))
	if Demo.is_demo() and int(cfg.get("demo_app_id", 0)) > 0:
		app_id = int(cfg["demo_app_id"])
	if not _has("steamInitEx"):
		status_text = "GodotSteam 함수 없음 (판 확인)"
		push_warning("[Steam] steamInitEx가 없음: GodotSteam 판을 확인")
		return
	# embed_callbacks = true: GodotSteam이 매 프레임 콜백을 돌려 줌 (run_callbacks를 따로 안 불러도 됨)
	var res: Variant = _steam.call("steamInitEx", app_id, true)
	var code: int = int((res as Dictionary).get("status", -1)) if res is Dictionary else -1
	if code != 0:
		status_text = "초기화 실패 (%s)" % str(res)
		print("[Steam] 초기화 실패: %s — Steam이 켜져 있는지, 앱 번호(%d)가 맞는지 확인" % [str(res), app_id])
		return
	ready_ok = true
	status_text = "연결됨 (앱 %d)" % app_id
	print("[Steam] 연결됨: 앱 %d, 언어 %s, 클라우드 %s" % [app_id, steam_language(), cloud_status()])
	if _steam.has_signal("overlay_toggled"):
		_steam.connect("overlay_toggled", _on_overlay_toggled)
	sync_achievements.call_deferred()


func _cfg() -> Dictionary:
	return DataDB.get_tuning().get("steam", {})


func _has(method: String) -> bool:
	return _steam != null and _steam.has_method(method)


## 업적 id(tuning achievements.list) → Steam API 이름
func api_name(id: String) -> String:
	return String(_cfg().get("achievement_api", {}).get(id, "ACH_" + id.to_upper()))


## 업적 하나를 Steam에 달성으로 올림. 올렸으면 true
func unlock(id: String) -> bool:
	if not ready_ok or not _has("setAchievement"):
		return false
	var ok: bool = bool(_steam.call("setAchievement", api_name(id)))
	if _has("storeStats"):
		_steam.call("storeStats")
	print("[Steam] 업적 %s (%s): %s" % [id, api_name(id), "올림" if ok else "실패 (Steamworks에 그 API 이름이 있는지 확인)"])
	return ok


## 계정 데이터에 달성으로 남은 업적을 Steam에도 맞춤 (Steam 없이 달성했거나 올리다 실패한 것)
func sync_achievements() -> int:
	if not ready_ok:
		return 0
	var n: int = 0
	for a: Dictionary in Achievements.list():
		var id: String = String(a["id"])
		if not Achievements.is_unlocked(id):
			continue
		if _has("getAchievement"):
			var got: Variant = _steam.call("getAchievement", api_name(id))
			if got is Dictionary and bool((got as Dictionary).get("achieved", false)):
				continue
		if unlock(id):
			n += 1
	if n > 0:
		print("[Steam] 업적 %d개를 Steam에 맞춤" % n)
	return n


## Steam 클라우드 상태 (2026-12-04). 저장 동기화는 Steam Auto-Cloud가 파일로 함(웜스파이어_스팀준비.md 6장) — 코드는 확인용.
## "켜짐" / "계정에서 꺼짐" / "앱에서 꺼짐"(Steamworks 설정 전) / "" (Steam 없음)
func cloud_status() -> String:
	if not ready_ok or not _has("isCloudEnabledForAccount") or not _has("isCloudEnabledForApp"):
		return ""
	if not bool(_steam.call("isCloudEnabledForAccount")):
		return "계정에서 꺼짐"
	if not bool(_steam.call("isCloudEnabledForApp")):
		return "앱에서 꺼짐"
	return "켜짐"


## Steam 클라이언트 언어 → 게임 언어 (ko·en·zh_CN). Steam이 없거나 모르는 언어면 ""
func steam_language() -> String:
	if not ready_ok or not _has("getCurrentGameLanguage"):
		return ""
	var lang: String = String(_steam.call("getCurrentGameLanguage"))
	return String(_cfg().get("languages", {}).get(lang, ""))


## Steam 오버레이(Shift+Tab)가 열리면 전투를 멈춤 (tuning steam.pause_on_overlay)
func _on_overlay_toggled(active: bool, _user_initiated: bool = false, _app_id: int = 0) -> void:
	if active and bool(_cfg().get("pause_on_overlay", true)) and GameState.in_battle:
		var st: Node = get_tree().current_scene
		if st != null and st.has_method("open_pause"):
			st.call("open_pause")
