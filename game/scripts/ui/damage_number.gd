class_name DamageNumber
extends Label
## 피해 숫자 (풀에서 재사용). 위로 떠오르며 사라짐.

var _time: float = 0.0
var _life: float = 0.6
var _rise: float = 18.0
var _start: Vector2 = Vector2.ZERO
var _settings_normal: LabelSettings
var _settings_crit: LabelSettings
var _settings_player: LabelSettings


func _init() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	size = Vector2(48, 14)
	z_index = 100
	_settings_normal = _make_settings(Color(1, 1, 1), 10)
	_settings_crit = _make_settings(Color(1, 0.85, 0.2), 13)
	_settings_player = _make_settings(Color(1, 0.35, 0.3), 10)


func _make_settings(color: Color, font_size: int) -> LabelSettings:
	var s: LabelSettings = LabelSettings.new()
	s.font_color = color
	s.font_size = font_size
	s.outline_size = 3
	s.outline_color = Color(0, 0, 0)
	return s


func show_number(world_pos: Vector2, amount: int, crit: bool, on_player: bool, life: float, rise: float) -> void:
	text = str(amount)
	label_settings = _settings_player if on_player else (_settings_crit if crit else _settings_normal)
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
