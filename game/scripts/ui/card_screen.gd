class_name CardScreen
extends CanvasLayer
## 층 클리어 카드 보상 화면 (기획서 3-1) + 다음 행동 메뉴.
## show_cards(): 뒤집어 놓은 카드 3장 중 picks장 고르기 → 고른 카드만 뒤집혀 내용이 보이고 잠깐 뒤 finished(picked)
## show_menu(): 다음 층 / 다시 하기 / 로비 → menu_chosen(choice)

signal finished(picked: Array)
signal menu_chosen(choice: String)

var _root: Control
var _cards: Array = []
var _picks: int = 1
var _picked: Array = []
var _buttons: Array[Button] = []
var _info: Label
var _locked: bool = false   # 다 고른 뒤 결과를 보여 주는 동안 더 못 누름
var _revealed: bool = false  # 뽑기: 카드가 모두 앞면
var _opening: bool = false   # 팩 열기: 다 뒤집힌 뒤 누르면 전부 받고 닫음
var drawing: bool = false    # 지금 보이는 카드가 캐릭터 뽑기인지 (테스트가 화면 흐름을 따라갈 때)
var ribbon: RibbonBanner     # 첫 클리어·레벨 업 리본 (2026-12-04 UI 3단계)
const REVEAL_WAIT: float = 0.9   # 마지막 카드를 뒤집고 넘어가기까지 (초)


func _ready() -> void:
	layer = 20
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	ribbon = RibbonBanner.new()   # _root 밖에 붙여 카드 화면을 다시 그려도 남음
	add_child(ribbon)
	ribbon.place(640.0, 4.0)


func _clear() -> void:
	UiKit.clear(_root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_root.visible = true


## info = GameState.on_floor_cleared() 결과 {first, exp, levels}
## draw = true: 캐릭터 뽑기 (10층 단위) — 제목이 다르고, 엎어 둔 카드 중 1장을 눌러 뒤집음 (무엇이 나올지는 운.
##   2026-12-04: 다 뒤집어 보여 준 뒤 고르던 방식은 '뽑기'가 아니라서 바꿈)
func show_cards(cards: Array, picks: int, info: Dictionary, auto_pick: String = "", draw: bool = false) -> void:
	_clear()
	_cards = cards
	_picks = picks
	_picked = []
	_buttons = []
	_locked = false
	_revealed = false
	_opening = false
	drawing = draw
	var v: VBoxContainer = UiKit.vbox(6)
	v.position = Vector2(110, 40)
	v.custom_minimum_size = Vector2(420, 0)
	_root.add_child(v)
	var title: Label = UiKit.label(tr("DRAW_TITLE") if draw else tr("CARD_TITLE") % picks, 12, UiKit.FOCUS)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var lv_up: int = 0
	for uid: Variant in info.get("levels", {}):
		lv_up += int(info["levels"][uid])
	var sub: String = tr("CARD_EXP") % int(info.get("exp", 0))
	if info.get("first", false) and not draw:
		ribbon.play(tr("FX_FIRST_CLEAR"), Color(1.0, 0.88, 0.45))
	if lv_up > 0:
		sub += "  " + tr("CARD_LEVEL_UP") % lv_up
		AudioBus.sfx("level_up")
		if not draw:
			ribbon.play(tr("FX_LEVEL_UP"), Color(0.7, 1.0, 0.75))
	if info.get("first", false):
		sub = tr("CARD_FIRST_CLEAR") + "  " + sub
	if draw:
		sub = tr("DRAW_SUB")
	var s: Label = UiKit.label(sub, 8, UiKit.DIM)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	if info.has("bonus") and not draw:
		var bl: Label = UiKit.label(tr("CARD_BONUS_PACK") % CardRewards.describe(info["bonus"]), 8, Color(0.6, 1, 0.7))
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(bl)
	var h: HBoxContainer = UiKit.hbox(14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for i: int in cards.size():
		var b: Button = UiKit.card_button(cards[i], _on_card.bind(i), Vector2(110, 120), true)
		h.add_child(b)
		_buttons.append(b)
	_info = UiKit.label("", 8, UiKit.DIM)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_info)
	_buttons[0].grab_focus()
	if draw:
		_info.text = tr("DRAW_PICK")
	if auto_pick != "":
		# 자동 반복: 정한 순서로 골라 바로 넘어감 (기획서 3-5)
		_info.text = tr("CARD_AUTO")
		var order: String = auto_pick
		# 설정 '반복 중 결과 연출 생략'이면 반복 도중에는 바로 넘어감
		var wait: float = 0.6
		var left: int = int(GameState.run.get("repeat_left", 1))
		if GameSettings.get_bool("skip_repeat_results") and (left == 0 or left > 1):
			wait = float(DataDB.get_tuning()["settings"]["repeat_result_delay"])
		get_tree().create_timer(wait, true, false, true).timeout.connect(func() -> void:
			var remaining: Array = []
			for i: int in _cards.size():
				remaining.append(i)
			while _picked.size() < _picks and not remaining.is_empty():
				var options: Array = []
				for i: int in remaining:
					options.append(_cards[i])
				var k: int = remaining[CardRewards.auto_pick(options, order)]
				remaining.erase(k)
				_picked.append(_cards[k])
				UiKit.flip_card(_buttons[k])
			_finish_after(minf(wait, REVEAL_WAIT)))


## 팩 열기 (초보팩): 카드가 하나씩 뒤집혀 모두 받음. 다 보이면 아무 카드나 눌러 닫음 → finished(전부)
func show_pack(cards: Array, title: String, sub: String) -> void:
	show_cards(cards, cards.size(), {}, "", true)
	_opening = true
	_reveal_all()
	var v: VBoxContainer = _root.get_child(_root.get_child_count() - 1)
	(v.get_child(0) as Label).text = title
	(v.get_child(1) as Label).text = sub



## 팩 열기: 카드를 왼쪽부터 하나씩 뒤집어 다 보여 줌 (다 보일 때까지 잠금)
func _reveal_all() -> void:
	_locked = true
	var gap: float = float(DataDB.get_tuning().get("char_draw", {}).get("reveal_gap", 0.35))
	for i: int in _buttons.size():
		get_tree().create_timer(gap * (i + 1), true, false, true).timeout.connect(func() -> void:
			UiKit.flip_card(_buttons[i])
			AudioBus.sfx("card_pick"))
	get_tree().create_timer(gap * (_buttons.size() + 1), true, false, true).timeout.connect(func() -> void:
		_locked = false
		_revealed = true
		_info.text = tr("STARTER_CLOSE") if _opening else tr("DRAW_PICK"))


func _on_card(i: int) -> void:
	if _buttons[i].disabled or _locked:
		return
	if _opening:
		_opening = false
		_picked = _cards.duplicate()
		AudioBus.sfx("card_pick")
		_finish_after(0.1)
		return
	_picked.append(_cards[i])
	_buttons[i].disabled = true
	if not _revealed:
		UiKit.flip_card(_buttons[i])   # 고른 카드만 뒤집힘 (뽑기는 이미 다 뒤집혀 있음)
	AudioBus.sfx("gold" if _cards[i].get("type", "") == "gold" else "card_pick")
	if _picked.size() >= _picks:
		_finish_after(REVEAL_WAIT)
	else:
		_info.text = tr("CARD_PICK_MORE") % (_picks - _picked.size())
		for b: Button in _buttons:
			if not b.disabled:
				b.grab_focus()
				break


## 다 골랐으면 뒤집힌 카드를 잠깐 보여 주고 넘어감 (히트스톱·배속과 상관없이)
func _finish_after(seconds: float) -> void:
	_locked = true
	_info.text = ""
	get_tree().create_timer(seconds, true, false, true).timeout.connect(_done)


func _done() -> void:
	drawing = false
	_root.visible = false
	finished.emit(_picked)


## options: next / retry / lobby … (글은 MENU_<선택> 번역 키, labels에 있으면 그 글)
## notes: 제목 밑에 한 줄씩 보여 줄 안내 (전멸 화면의 진 이유·다음 할 일, 2026-12-09)
func show_menu(title: String, options: Array, labels: Dictionary = {}, notes: Array = []) -> void:
	_clear()
	var v: VBoxContainer = UiKit.vbox(6)
	var w: float = 200.0 if labels.is_empty() and notes.is_empty() else 320.0
	v.position = Vector2((640.0 - w) / 2.0, 110)
	v.custom_minimum_size = Vector2(w, 0)
	_root.add_child(v)
	var t: Label = UiKit.label(title, 12, UiKit.FOCUS)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = w
	v.add_child(t)
	for i: int in notes.size():
		var n: Label = UiKit.label(String(notes[i]), 9, UiKit.TEXT if i == 0 else UiKit.FOCUS)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.custom_minimum_size.x = w
		n.clip_text = true
		v.add_child(n)
		var font: Font = n.get_theme_default_font()   # 한 줄에 안 들어가면 글자를 줄임
		while n.label_settings.font_size > 8 and font.get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, n.label_settings.font_size).x > w - 4.0:
			n.label_settings.font_size -= 1
	var first: Button = null
	for o: String in options:
		var b: Button = UiKit.button(String(labels.get(o, tr("MENU_" + o.to_upper()))), func() -> void:
			_root.visible = false
			menu_chosen.emit(o), Vector2(w, 20))
		v.add_child(b)
		if first == null:
			first = b
	first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _root.visible and UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
