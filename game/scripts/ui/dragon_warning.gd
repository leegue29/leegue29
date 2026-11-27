class_name DragonWarning
extends CanvasLayer
## 드래곤 도전 조건이 모자란 채로 출진하려 할 때 한 번 묻는 창 (2026-11-27 플레이 테스트 4장 1번).
## 조건 칸마다 ✓/✗, 패널티(보호막·받는 피해), 보호막을 깨는 길 안내.
## 버튼: 합성하러 가기(추천, 처음 포커스) / 그래도 출진 / 돌아가기(Esc)

signal chosen(action: String)   # "fusion" · "go" · "cancel"

var _floor: int = 0
var _pen: Dictionary = {}
var _mythic_hint: bool = false


## pen = DifficultyRules.penalty() 결과, mythic_hint = 이미 깬 드래곤이 있어 신화 세트 안내를 붙일지
func setup(floor_num: int, pen: Dictionary, mythic_hint: bool) -> DragonWarning:
	_floor = floor_num
	_pen = pen
	_mythic_hint = mythic_hint
	return self


func _ready() -> void:
	layer = 20
	var root: Control = Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, Color(1, 0.5, 0.45), 1))
	panel.position = Vector2(150, 60)
	panel.custom_minimum_size = Vector2(340, 0)
	root.add_child(panel)
	var box: VBoxContainer = UiKit.vbox(4)
	panel.add_child(box)
	var title: Label = UiKit.label(tr("DRAGON_WARN_TITLE") % _floor, 12, Color(1, 0.6, 0.5))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(UiKit.label(tr("REQ_TITLE"), 8, UiKit.FOCUS))
	var c: Dictionary = _pen["check"]
	for s: Dictionary in c["slots"]:
		var ok: bool = bool(s["met"])
		box.add_child(UiKit.label(("✓ " if ok else "✗ ") + DifficultyRules.slot_label(s), 8,
				Color(0.55, 1, 0.55) if ok else Color(1, 0.5, 0.45)))
	var text: String = tr("REQ_UNMET_DAMAGE") % roundi(float(_pen["damage_taken"]) * 100.0)
	if _pen["shield"]:
		text = tr("REQ_UNMET_SHIELD") + " / " + text
	var help: String = tr("REQ_SHIELD_HELP_FUSION")
	if _pen["shield"] and _mythic_hint:
		help += " " + tr("REQ_SHIELD_HELP_MYTHIC")
	for t: Array in [[text, Color(1, 0.75, 0.6)], [help, UiKit.DIM]]:
		var l: Label = UiKit.label(t[0], 7, t[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(330, 0)
		box.add_child(l)
	var row: HBoxContainer = UiKit.hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var fuse: Button = UiKit.button(tr("DRAGON_WARN_FUSION"), _pick.bind("fusion"), Vector2(105, 18))
	row.add_child(fuse)
	row.add_child(UiKit.button(tr("DRAGON_WARN_GO"), _pick.bind("go"), Vector2(105, 18)))
	row.add_child(UiKit.button(tr("DRAGON_WARN_BACK"), _pick.bind("cancel"), Vector2(105, 18)))
	fuse.grab_focus.call_deferred()
	print("[DragonWarning] %d층 조건 미달 경고 (보호막 %s)" % [_floor, str(_pen["shield"])])


func _pick(action: String) -> void:
	AudioBus.sfx("ui_back" if action == "cancel" else "ui_select")
	chosen.emit(action)
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pick("cancel")
