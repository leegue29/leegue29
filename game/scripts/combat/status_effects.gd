class_name StatusEffects
extends RefCounted
## 상태이상 (기획서 1-3). 지속 시간·피해 비율은 data/status_effects.csv에서 읽음.
## 화상·중독: 초당 최대 HP 비율 피해 / 빙결: 스택(3스택마다 이동 -10%, 10스택이면 얼어붙음)
## 마비: 일정 간격 경직 / 기절: 행동 불가 / 실명: 명중 -50%

signal dot_damage(amount: int, status: String)

static var _info: Dictionary = {}   # status -> {duration, values[]}

var _active: Dictionary = {}        # status -> {time: 남은 시간, stacks: int}
var _tick: float = 0.0
var _paralysis_timer: float = 0.0
var _freeze_bonus_ready: bool = false
var freeze_guard: bool = false   # 아군만: 얼어 있는 동안·풀린 뒤 잠깐은 빙결이 안 쌓임 (tuning status.freeze_guard_after)
var _freeze_guard_left: float = 0.0
var _cfg: Dictionary = {}


func _init() -> void:
	_cfg = DataDB.get_tuning().get("status", {})
	if _info.is_empty():
		for row: Dictionary in DataDB.get_table("status_effects"):
			_info[row["status"]] = {
				"duration": DataDB.parse_number_at(row.get("duration", ""), 0, 3.0),
				"effect": row.get("effect", ""),
			}


func _effect_number(status: String, index: int, default: float) -> float:
	return DataDB.parse_number_at(_info.get(status, {}).get("effect", ""), index, default)


func apply(status: String, stacks: int = 1) -> void:
	if not _info.has(status):
		return
	var entry: Dictionary = _active.get(status, {"time": 0.0, "stacks": 0})
	entry["time"] = float(_info[status]["duration"])
	match status:
		"poison":
			entry["stacks"] = mini(int(entry["stacks"]) + stacks, int(_effect_number("poison", 1, 5)))
		"freeze":
			if freeze_guard and float(_cfg.get("freeze_guard_after", 0.0)) > 0.0 and (_active.has("frozen") or _freeze_guard_left > 0.0):
				return   # 얼음 장판 위에서 계속 다시 얼어붙는 것 막음
			var full: int = int(_cfg.get("freeze_full_stacks", 10))
			entry["stacks"] = mini(int(entry["stacks"]) + stacks, full)
			if entry["stacks"] >= full and not _active.has("frozen"):
				_active["frozen"] = {"time": float(_cfg.get("freeze_lock", 2.0)), "stacks": 1}
				AudioBus.sfx("freeze")   # 얼어붙음
				_freeze_bonus_ready = true
				entry["stacks"] = 0
		_:
			entry["stacks"] = 1
	_active[status] = entry


func clear(status: String) -> void:
	_active.erase(status)


func clear_all() -> void:
	_active.clear()
	_freeze_bonus_ready = false
	_freeze_guard_left = 0.0


## 정화: 하나만 지움 (세이크리드 오라). 지운 게 있으면 true
func cleanse_one() -> bool:
	for s: String in ["stun", "frozen", "paralysis", "poison", "burn", "blind", "freeze"]:
		if _active.has(s):
			_active.erase(s)
			return true
	return false


func has(status: String) -> bool:
	return _active.has(status)


func stacks(status: String) -> int:
	return int(_active.get(status, {}).get("stacks", 0))


func list() -> Array:
	return _active.keys()


## 움직일 수 없는 상태 (기절·얼어붙음)
func is_locked() -> bool:
	return _active.has("stun") or _active.has("frozen")


func speed_mult() -> float:
	var per3: float = float(_cfg.get("freeze_speed_per_3", 0.1))
	return maxf(0.2, 1.0 - per3 * float(stacks("freeze") / 3))


func miss_chance() -> float:
	return float(_cfg.get("blind_miss", 0.5)) if _active.has("blind") else 0.0


## 얼어붙은 뒤 다음 피격 피해 배율 (한 번만)
func consume_freeze_bonus() -> float:
	if _freeze_bonus_ready and not _active.has("frozen"):
		_freeze_bonus_ready = false
		return float(_cfg.get("freeze_bonus", 1.2))
	return 1.0


## 매 프레임. 마비로 경직이 생기면 true를 돌려줌
func update(delta: float, max_hp: int) -> bool:
	var stagger: bool = false
	_freeze_guard_left = maxf(0.0, _freeze_guard_left - delta)
	_tick += delta
	var do_tick: bool = _tick >= 1.0
	if do_tick:
		_tick -= 1.0
	for s: String in _active.keys():
		# 지속 피해로 쓰러지면 목록이 비워질 수 있어서 매번 확인
		if not _active.has(s):
			continue
		var entry: Dictionary = _active[s]
		entry["time"] = float(entry["time"]) - delta
		if do_tick:
			if s == "burn":
				dot_damage.emit(maxi(1, roundi(max_hp * _effect_number("burn", 0, 2.0) / 100.0)), s)
			elif s == "poison":
				dot_damage.emit(maxi(1, roundi(max_hp * _effect_number("poison", 0, 1.5) / 100.0 * entry["stacks"])), s)
		if float(entry["time"]) <= 0.0 and _active.has(s):
			_active.erase(s)
			if s == "frozen" and freeze_guard:
				_freeze_guard_left = float(_cfg.get("freeze_guard_after", 0.0))
	if _active.has("paralysis"):
		_paralysis_timer += delta
		var interval: float = _effect_number("paralysis", 0, 0.5)
		if _paralysis_timer >= interval:
			_paralysis_timer -= interval
			stagger = true
	return stagger


## 그림 색 (상태이상 표시)
func tint() -> Color:
	if _active.has("frozen"):
		return Color(0.6, 0.85, 1.6)
	if _active.has("stun"):
		return Color(1.3, 1.3, 0.8)
	if _active.has("paralysis"):
		return Color(1.4, 1.4, 0.6) if int(Time.get_ticks_msec() / 80) % 2 == 0 else Color.WHITE
	if _active.has("burn"):
		return Color(1.4, 0.85, 0.7)
	if _active.has("poison"):
		return Color(0.8, 1.25, 0.7)
	if _active.has("freeze"):
		return Color(0.85, 0.95, 1.25)
	if _active.has("blind"):
		return Color(0.7, 0.6, 0.9)
	return Color.WHITE
