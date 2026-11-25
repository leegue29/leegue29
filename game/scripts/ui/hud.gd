class_name Hud
extends CanvasLayer
## 화면 고정 UI: 플레이어 HP바, 웨이브 표시, GO → 안내, 결과 문구.
## 글은 모두 번역 키로 씀 (localization/translations.csv).

var _hp_back: ColorRect
var _hp_fill: ColorRect
var _hp_text: Label
var _wave_label: Label
var _go_label: Label
var _center_label: Label
var _sub_label: Label
var _go_blink: float = 0.35
var _go_time: float = 0.0


func _ready() -> void:
	layer = 10
	_hp_back = _rect(Vector2(10, 10), Vector2(124, 8), Color(0.08, 0.05, 0.06, 0.9))
	_hp_fill = _rect(Vector2(12, 12), Vector2(120, 4), Color(0.85, 0.2, 0.2))
	_hp_text = _label(Vector2(138, 6), 8, HORIZONTAL_ALIGNMENT_LEFT)
	_wave_label = _label(Vector2(10, 22), 8, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label = _label(Vector2(540, 160), 20, HORIZONTAL_ALIGNMENT_LEFT)
	_go_label.text = tr("UI_GO")
	_go_label.visible = false
	_center_label = _label(Vector2(0, 140), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label.size.x = 640
	_sub_label = _label(Vector2(0, 176), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_sub_label.size.x = 640


func _rect(pos: Vector2, rect_size: Vector2, color: Color) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.position = pos
	r.size = rect_size
	r.color = color
	add_child(r)
	return r


func _label(pos: Vector2, font_size: int, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.position = pos
	l.horizontal_alignment = align
	var s: LabelSettings = LabelSettings.new()
	s.font_size = font_size
	s.outline_size = 4
	s.outline_color = Color(0, 0, 0)
	l.label_settings = s
	add_child(l)
	return l


func set_go_blink(seconds: float) -> void:
	_go_blink = seconds


func set_hp(hp: int, max_hp: int) -> void:
	_hp_fill.size.x = roundf(120.0 * float(hp) / float(maxi(max_hp, 1)))
	_hp_text.text = "%d / %d" % [hp, max_hp]


func set_wave(zone: int, zone_count: int, wave: int, wave_count: int) -> void:
	_wave_label.text = tr("UI_WAVE") % [zone, zone_count, wave, wave_count]


func show_go(on: bool) -> void:
	_go_label.visible = on
	_go_time = 0.0


func show_center(key: String, sub_key: String = "", args: Array = []) -> void:
	_center_label.text = (tr(key) % args if not args.is_empty() else tr(key)) if key != "" else ""
	_sub_label.text = tr(sub_key) if sub_key != "" else ""


func _process(delta: float) -> void:
	if _go_label.visible:
		_go_time += delta
		_go_label.modulate.a = 1.0 if int(_go_time / _go_blink) % 2 == 0 else 0.25
