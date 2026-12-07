extends Node
## 저장·불러오기 (자동 로드: SaveManager) — 기획서 9-6
## - 난이도마다 슬롯 1개씩 3개(user://saves/slot_0~2.json) + 계정 데이터 1개(account.json)
## - 파일 = {version, saved_at, sig, data}. data는 JSON 글자 그대로 넣고, sig = 그 글자의 HMAC-SHA256 (게임 안 숨긴 키)
##   (숫자가 다시 읽힐 때 모양이 바뀌어도 검사값이 흔들리지 않게). 키를 모르면 파일을 고친 뒤 검사값을 다시 못 만듦 → 업적 보호
## - 예전 형식(checksum = 키 없는 SHA-256)은 디버그 빌드에서만 읽음. 출시 빌드에는 그런 저장이 없음 (2026-11-27 플레이 테스트 3-1)
## - 저장할 때마다 이전 파일 2개를 .bak1 / .bak2 로 돌려가며 보관. 깨졌으면 가장 최근의 정상 파일로 되돌림
## - 전투 중에는 저장하지 않음. 파일을 고친 것을 막지는 않고, 검사값만 확인함
## - 버전이 바뀌면 migrate()에서 자동 변환 (앞서 해보기 저장이 정식 출시까지 이어지게)
## - Steam 클라우드 (2026-12-04): Steam Auto-Cloud가 saves/ 폴더의 account.json·slot_*.json(+.bak)만 올림 (웜스파이어_스팀준비.md 6장).
##   서명 키가 모든 컴퓨터에서 같아서 다른 컴퓨터의 저장도 그대로 읽힘. 창 크기·수직 동기화처럼 그 컴퓨터에만 맞는 설정은
##   device.json(saves/ 밖, 클라우드에 안 올림)에 따로 둠 — 스팀 덱과 PC가 창 설정을 서로 덮어쓰지 않게

const SAVE_VERSION: int = 2   # 2: 전직(char.advance)·재료(profile.materials), 2026-12-07
const SLOT_COUNT: int = 3
const BACKUP_COUNT: int = 2
const SAVE_DIR: String = "user://saves/"
const MAX_BYTES: int = 1024 * 1024   # 슬롯당 1MB 이하
# 서명 키: 한 덩어리 글자로 두지 않고 두 조각을 섞어 씀 (파일을 뜯어 바로 찾기 어렵게. 완전히 막지는 못함)
const _K1: Array[int] = [15, 92, 140, 122, 62, 217, 215, 6, 14, 84, 136, 159, 84, 146, 7, 34, 107, 87, 49, 158, 233, 6, 23, 99, 222, 0, 227, 122, 60, 224, 179, 94]
const _K2: Array[int] = [53, 17, 124, 169, 2, 208, 8, 209, 104, 35, 223, 161, 202, 216, 117, 213, 120, 250, 33, 0, 159, 123, 133, 127, 77, 139, 130, 83, 209, 163, 105, 80]

var account: Dictionary = {}
var device: Dictionary = {}       # 이 컴퓨터에만 맞는 설정 {settings: {...}} (GameSettings.is_device_local)
var save_dir: String = SAVE_DIR   # 테스트는 다른 폴더를 써서 실제 저장을 건드리지 않음


func _ready() -> void:
	use_dir(SAVE_DIR)
	GameSettings.apply_all()   # 설정은 계정 데이터에 있음 (기획서 9-6)
	print("[SaveManager] 준비됨 (저장 버전 %d, 폴더 %s)" % [SAVE_VERSION, ProjectSettings.globalize_path(save_dir)])


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		GameSettings.on_focus(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		GameSettings.on_focus(true)


## 계정 데이터만 저장 (설정 바꾼 뒤). 전투 중에도 됨 — 슬롯(진행)은 건드리지 않음
func save_account() -> void:
	_write(save_dir + "account.json", account)
	_write(device_path(), device)


## 기기 설정 파일: 실제 저장은 saves/ 바깥(user://device.json)이라 클라우드에 안 올라감. 테스트 폴더면 그 안에
func device_path() -> String:
	return "user://device.json" if save_dir == SAVE_DIR else save_dir + "device.json"


func use_dir(dir: String) -> void:
	save_dir = dir
	DirAccess.make_dir_recursive_absolute(save_dir)
	account = _read_valid(save_dir + "account.json")
	device = _read_valid(device_path())   # 예전 저장의 기기 설정 옮기기는 GameSettings.move_device_settings (apply_all)


func slot_path(slot: int) -> String:
	return save_dir + "slot_%d.json" % slot


func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot)) or FileAccess.file_exists(slot_path(slot) + ".bak1")


## 지금 GameState.profile을 그 난이도 슬롯에 저장. 성공하면 true
func save_current() -> bool:
	if GameState.in_battle:
		push_warning("[SaveManager] 전투 중에는 저장하지 않음")
		return false
	if not GameState.has_profile():
		return false
	var ok: bool = _write(slot_path(int(GameState.difficulty)), GameState.profile)
	save_account()
	return ok


func load_slot(slot: int) -> Dictionary:
	var data: Dictionary = _read_valid(slot_path(slot))
	return migrate(data) if not data.is_empty() else {}


## 슬롯 고르기 화면용 요약
func slot_summary(slot: int) -> Dictionary:
	var data: Dictionary = load_slot(slot)
	if data.is_empty():
		return {}
	return {"highest": int(data.get("highest", 0)), "gold": int(data.get("gold", 0)),
			"chars": data.get("chars", []).size(), "start_class": data.get("start_class", "")}


func delete_slot(slot: int) -> void:
	for suffix: String in ["", ".bak1", ".bak2"]:
		if FileAccess.file_exists(slot_path(slot) + suffix):
			DirAccess.remove_absolute(slot_path(slot) + suffix)


## JSON은 숫자를 모두 실수로 읽어서, 정수였던 값(uid·레벨·금화 등)을 다시 정수로
func _ints(v: Variant) -> Variant:
	if v is Dictionary:
		for k: Variant in v.keys():
			v[k] = _ints(v[k])
		return v
	if v is Array:
		for i: int in v.size():
			v[i] = _ints(v[i])
		return v
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	return v


func migrate(data: Dictionary) -> Dictionary:
	var v: int = int(data.get("version", 1))
	if v < 2:   # 전직이 생기기 전 저장: 재료 칸만 만듦 (캐릭터 advance는 없으면 "")
		if not data.has("materials") and data.has("chars"):
			data["materials"] = {"oblivion_water": 0}
		v = 2
	data["version"] = maxi(v, SAVE_VERSION)
	return data


# ---------------------------------------------------------------- 파일

func _write(path: String, data: Dictionary) -> bool:
	var data_text: String = JSON.stringify(data)
	var body: Dictionary = {"version": SAVE_VERSION, "saved_at": Time.get_datetime_string_from_system(),
			"sig": sign_text(data_text), "data": data_text}
	var text: String = JSON.stringify(body, "", true)
	if text.length() > MAX_BYTES:
		push_error("[SaveManager] 저장 파일이 너무 큼: %d bytes" % text.length())
		return false
	# 이전 저장 돌려 보관: .bak1 → .bak2, 지금 → .bak1
	if FileAccess.file_exists(path + ".bak1"):
		DirAccess.rename_absolute(path + ".bak1", path + ".bak2")
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak1")
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("[SaveManager] 쓸 수 없음: %s" % path)
		return false
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(tmp, path)
	return true


## data 글자의 서명 (HMAC-SHA256, 16진수)
func sign_text(data_text: String) -> String:
	var key: PackedByteArray = PackedByteArray()
	for i: int in _K1.size():
		key.append(_K1[i] ^ _K2[(i * 7 + 3) % _K2.size()])
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, data_text.to_utf8_buffer()).hex_encode()


func _sig_ok(body: Dictionary, data_text: String) -> bool:
	if body.has("sig"):
		return String(body["sig"]) == sign_text(data_text)
	# 서명 전 형식: 개발 중 저장만 (출시 빌드에서는 거부)
	return OS.is_debug_build() and String(body.get("checksum", "")) == data_text.sha256_text()


## 정상 파일을 찾아 data를 돌려줌 (본 파일 → .bak1 → .bak2 순서)
func _read_valid(path: String) -> Dictionary:
	for suffix: String in ["", ".bak1", ".bak2"]:
		var p: String = path + suffix
		if not FileAccess.file_exists(p):
			continue
		var f: FileAccess = FileAccess.open(p, FileAccess.READ)
		var too_big: bool = f == null or f.get_length() > MAX_BYTES * 2   # 겉 JSON까지 넉넉히. 이보다 크면 읽지 않음
		if f != null:
			f.close()
		if too_big:
			push_warning("[SaveManager] 파일이 너무 큼: %s" % p)
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if parsed is Dictionary and parsed.get("data", null) is String:
			var data_text: String = parsed["data"]
			var data: Variant = JSON.parse_string(data_text)
			if _sig_ok(parsed, data_text) and data is Dictionary:
				if suffix != "":
					push_warning("[SaveManager] %s 이(가) 깨져서 %s 로 되돌림" % [path, suffix])
				return _ints(data)
		push_warning("[SaveManager] 검사값이 맞지 않음: %s" % p)
	return {}
