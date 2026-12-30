class_name DamageNumber
extends Label
## 피해 숫자 (풀에서 재사용). 위로 떠오르며 사라짐.
## kind: normal(흰색), crit(노랑), weak(주황, 약점), skill(스킬 — 속성 색), player(빨강, 아군 피격), heal(초록), dot(보라, 지속 피해), miss(회색)
## 적에게 준 피해 숫자는 리더 것만 뜸(FloorStage.deal_hit). 리더 타격은 20 (제목 글꼴).
## 뜰 때 크게 튀어나왔다 줄어듦(치명은 더 크게).

const STYLES: Dictionary = {
	"normal": [Color(1, 1, 1), 20],
	"crit": [Color(1, 0.85, 0.2), 20],
	"weak": [Color(1, 0.6, 0.25), 20],
	"skill": [Color(0.6, 0.9, 1), 20],
	"player": [Color(1, 0.35, 0.3), 10],
	"heal": [Color(0.4, 1, 0.5), 10],
	"dot": [Color(0.8, 0.6, 1), 8],
	"miss": [Color(0.7, 0.7, 0.7), 8],
	"gold": [Color(1, 0.85, 0.3), 10],
}

var _time: float = 0.0
var _life: float = 0.6
var _rise: float = 18.0
var _start: Vector2 = Vector2.ZERO
var _settings: Dictionary = {}
var _pop: float = 1.0
const POP_TIME: float = 0.12
const POP: Dictionary = {"crit": 1.8, "skill": 1.5, "weak": 1.4, "normal": 1.3}
## 같은 대상 연타를 합치는 종류와 우선순위 (합친 숫자는 더 센 쪽 모양)
const MERGE: Dictionary = {"normal": 0, "skill": 1, "weak": 2, "crit": 3}
var _amount: int = 0
var owner_key: int = 0   # 어느 대상의 숫자인지 (풀에서 다른 대상에 다시 쓰였으면 합치지 않음)
var _kind: String = "normal"
var _tint: Color = Color(0, 0, 0, 0)


func _init() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	size = Vector2(64, 22)
	pivot_offset = size / 2.0
	z_index = 100
	for kind: String in STYLES:
		var s: LabelSettings = LabelSettings.new()
		s.font_color = STYLES[kind][0]
		s.font_size = GameFonts.px(int(STYLES[kind][1]))
		if int(STYLES[kind][1]) >= 14:
			s.font = GameFonts.heading()
		s.outline_size = 4
		s.outline_color = Color(0.03, 0.02, 0.05, 0.9)
		_settings[kind] = s


## tint: 스킬 숫자의 속성 색 (없으면 STYLES 색)
func show_number(world_pos: Vector2, amount: int, kind: String, life: float, rise: float, tint: Color = Color(0, 0, 0, 0)) -> void:
	_amount = amount
	_kind = kind
	_tint = tint
	match kind:
		"miss":
			text = tr("UI_EVADE")
		"heal":
			text = "+%d" % amount
		"gold":
			text = tr("UI_GOLD_AMOUNT") % amount
		_:
			text = str(amount)
	label_settings = _settings.get(kind, _settings["normal"])
	if tint.a > 0.0:
		var key: String = kind + tint.to_html()
		if not _settings.has(key):
			var s: LabelSettings = (label_settings as LabelSettings).duplicate()
			s.font_color = tint
			_settings[key] = s
		label_settings = _settings[key]
	_pop = float(POP.get(kind, 1.0))
	scale = Vector2(_pop, _pop)
	if kind == "crit":
		text += "!"
	_start = world_pos - Vector2(size.x / 2.0, size.y)
	position = _start
	_time = 0.0
	_life = life
	_rise = rise
	modulate.a = 1.0
	activate()


## 아직 반쯤 안 사라졌으면 합칠 수 있음
func can_merge() -> bool:
	return MERGE.has(_kind) and _time < _life * 0.6


## 연타 피해를 더해 다시 튀어나옴 (자리는 지금 자리에서 다시 떠오름)
func merge(amount: int, kind: String, tint: Color) -> void:
	var k: String = kind if int(MERGE.get(kind, 0)) > int(MERGE.get(_kind, 0)) else _kind
	var t: Color = tint if k == kind else _tint
	var here: Vector2 = position + Vector2(size.x / 2.0, size.y)
	show_number(here, _amount + amount, k, _life, _rise * 0.4, t)   # 합칠 때마다 덜 떠올라 너무 높이 가지 않게


func activate() -> void:
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


func deactivate() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func is_finished() -> bool:
	return _time >= _life


func _process(delta: float) -> void:
	_time += delta
	var t: float = clampf(_time / _life, 0.0, 1.0)
	position = (_start + Vector2(0, -_rise * (1.0 - pow(1.0 - t, 3.0)))).round()
	var k: float = clampf(_time / POP_TIME, 0.0, 1.0)
	var sc: float = lerpf(_pop, 1.0, k * k)
	scale = Vector2(sc, sc)
	modulate.a = 1.0 if t < 0.6 else 1.0 - (t - 0.6) / 0.4
