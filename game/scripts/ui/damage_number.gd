class_name DamageNumber
extends Label
## 피해 숫자 (풀에서 재사용). 위로 떠오르며 사라짐.
## kind: normal(흰색), crit(노랑·크게), weak(주황, 약점), player(빨강, 아군 피격), heal(초록), dot(보라, 지속 피해), miss(회색)

const STYLES: Dictionary = {
	"normal": [Color(1, 1, 1), 10],
	"crit": [Color(1, 0.85, 0.2), 13],
	"weak": [Color(1, 0.6, 0.25), 11],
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


func _init() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	size = Vector2(48, 14)
	z_index = 100
	for kind: String in STYLES:
		var s: LabelSettings = LabelSettings.new()
		s.font_color = STYLES[kind][0]
		s.font_size = GameFonts.px(int(STYLES[kind][1]))   # 픽셀 글꼴 크기 (치명은 20)
		s.outline_size = 3
		s.outline_color = Color(0, 0, 0)
		_settings[kind] = s


func show_number(world_pos: Vector2, amount: int, kind: String, life: float, rise: float) -> void:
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
	_start = world_pos - Vector2(size.x / 2.0, size.y)
	position = _start
	_time = 0.0
	_life = life
	_rise = rise
	modulate.a = 1.0
	activate()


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
	modulate.a = 1.0 if t < 0.6 else 1.0 - (t - 0.6) / 0.4
