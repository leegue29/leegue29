class_name RibbonBanner
extends Control
## 리본 배너 연출 (2026-12-04 UI 3단계): 첫 클리어·레벨 업 같은 축하 글을 금 이름판 위에 띄움.
## 리본이 위아래로 펴지며 튀어나오고, 잠깐 머문 뒤 사라짐. 여러 개를 부르면 차례로 보여 줌.
## 시간은 실제 시간 (일시정지·히트스톱과 상관없이). 길이는 prototype_tuning.json feel.ribbon_time.

const RIBBON_SIZE: Vector2 = Vector2(240, 32)   # 금 이름판 (UiKit.draw_plate, 2026-12-30)

var _text: Label
var _queue: Array = []        # [[글, 색], ...]
var _busy: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = RIBBON_SIZE
	pivot_offset = RIBBON_SIZE / 2.0
	visible = false
	draw.connect(func() -> void: UiKit.draw_plate(self, Rect2(Vector2.ZERO, RIBBON_SIZE)))
	_text = Label.new()
	_text.size = RIBBON_SIZE
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s: LabelSettings = LabelSettings.new()
	s.font_size = GameFonts.px(15)
	s.font = GameFonts.heading()
	s.outline_size = 4
	s.outline_color = Color(0.05, 0.03, 0.02, 0.85)
	_text.label_settings = s
	add_child(_text)


## 화면 가로 가운데, 위에서 y만큼 (부모 너비 기준)
func place(parent_width: float, y: float) -> void:
	position = Vector2(roundf((parent_width - RIBBON_SIZE.x) / 2.0), y)


func play(text: String, color: Color = Color(1.0, 0.9, 0.55)) -> void:
	_queue.append([text, color])
	if not _busy:
		_next()


func is_playing() -> bool:
	return _busy


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		visible = false
		return
	_busy = true
	var item: Array = _queue.pop_front()
	_text.text = String(item[0])
	_text.label_settings.font_color = item[1]
	visible = true
	modulate.a = 1.0
	scale = Vector2(1.25, 0.1)
	var total: float = float(DataDB.get_tuning()["feel"].get("ribbon_time", 1.6))
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "scale", Vector2(1.0, 1.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.1, total - 0.5))
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(_next)
