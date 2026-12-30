class_name ClawScreen
extends CanvasLayer
## 인형뽑기 화면 (2026-12-28). 왼쪽 = 기계 정면, 오른쪽 = 위에서 내려다본 모습. 규칙은 scripts/meta/claw.gd.
## 코인을 넣으면 제한 시간 동안 move_*로 집게를 옮기고 약공격·Enter(또는 '내리기')로 잡음. 마우스는 화면을 누른 채 끌기.
## 결과는 집게를 내리는 순간 정해져 저장되고, 뒤는 보여 주기만 함 (도중에 꺼도 잃지 않음).
## 나가면 closed. 쓰는 쪽: 로비 출진·상점 탭, 층 클리어 메뉴.

signal closed

enum State { IDLE, PLAY, DROP, RESULT }

const DIR: String = "res://assets/hd/ui/claw/"   # tools/make_claw_lux.py
const PANEL: Vector2 = Vector2(300, 214)
# 2026-12-30 새 배치: 왼쪽에 큰 기계, 오른쪽 위에서 본 모습 + 도움 아이템·자동·확률. 두 그림은 PANEL 칸에 그려 배율로 키우고 줄임
const FRONT_AT: Vector2 = Vector2(12, 32)
const FRONT_SCALE: float = 1.16
const TOP_AT: Vector2 = Vector2(372, 32)
const TOP_PANEL_SCALE: float = 0.853
const RIGHT_W: float = 256.0
const TOP_SCALE: float = 1.14          # 칸(240×150) → 위 화면
const LIFT: float = 0.62               # 정면에서 위층 캡슐을 띄우는 높이 (캡슐 크기의 배수)
const HELPERS: Array[String] = [Claw.GRIP, Claw.MAGNET, Claw.HOURGLASS, Claw.STARDUST, Claw.TWIN, Claw.LENS, Claw.SHAKE]
const PREFERS: Array[String] = ["character", "equip", "item", "gold"]
const TINTS: Dictionary = {"character": Color(0.35, 0.6, 1.0), "equip": Color(1.0, 0.4, 0.4), "item": Color(0.45, 0.85, 0.5),
		"gold": Color(1.0, 0.8, 0.3), "char_pack": Color(0.75, 0.5, 1.0), "equip_pack": Color(1.0, 0.6, 0.3)}

var kind: String = Claw.NORMAL
var state: State = State.IDLE
var pos: Vector2                       # 집게 위치 (칸 좌표)
var _vel: Vector2 = Vector2.ZERO
var _sway: Vector2 = Vector2.ZERO      # 흔들림 (실제로 내려가는 곳 = pos + _sway)
var _sway_v: Vector2 = Vector2.ZERO
var _time_left: float = 0.0
var _height: float = 0.0               # 집게 높이 0 = 위, 1 = 바닥
var _closed_claw: bool = false
var _carry: Array = []                 # 집게에 매달린 캡슐
var _fall: float = -1.0                # 놓친 캡슐이 떨어지는 정도 (0~1, 음수 = 없음)
var _fall_cap: Dictionary = {}
var _dip_z: float = 0.0                # 집는 캡슐의 층 (위층이면 집게가 덜 내려감)
var _vis: Array = []                   # 화면에 그리는 캡슐
var _helpers: Array = []               # 이번 뽑기에 같이 쓸 도움 아이템
var _tween: Tween
var _root: Control
var _front: Control
var _top: Control
var _ui: Control
var _overlay: Control
var _msg: Label
var _status: Label
var _main: Button
var _tex: Dictionary = {}
static var _icons: Dictionary = {}     # 캡슐 그림 {경로: Texture2D}


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in ["capsule_back", "capsule_tint", "capsule_gloss",
			"claw_open", "claw_closed", "claw_top"]:
		_tex[n] = load(DIR + n + ".png")
	if Claw.coins(Claw.STAR) > 0 and Claw.coins(Claw.NORMAL) <= 0:
		kind = Claw.STAR
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg: Control = Control.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.draw.connect(_draw_bg.bind(bg))
	_root.add_child(bg)
	_front = _panel(FRONT_AT, _draw_front, FRONT_SCALE)
	_top = _panel(TOP_AT, _draw_top, TOP_PANEL_SCALE)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_ui)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	_root.add_child(_overlay)
	_reset()


func _panel(at: Vector2, draw_fn: Callable, k: float) -> Control:
	var c: Control = Control.new()
	c.position = at
	c.size = PANEL
	c.scale = Vector2(k, k)
	c.clip_contents = true
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(draw_fn)
	_root.add_child(c)
	return c


## 뽑기 준비 상태로 (화면을 다시 그림)
func _reset(text: String = "") -> void:
	state = State.IDLE
	pos = Claw.field() * Vector2(0.5, 0.5)
	_vel = Vector2.ZERO
	_sway = Vector2.ZERO
	_sway_v = Vector2.ZERO
	_height = 0.0
	_closed_claw = false
	_carry = []
	_vis = Claw.capsules(kind).duplicate()
	_helpers = _helpers.filter(func(h: String) -> bool: return Consumables.count(h) > 0)
	_overlay.visible = false
	UiKit.clear(_overlay)
	_build_ui(text)


# ---------------------------------------------------------------- 버튼·글

func _build_ui(text: String = "") -> void:
	UiKit.clear(_ui)
	var top: HBoxContainer = UiKit.hbox(6)
	top.position = Vector2(14, 5)
	top.size = Vector2(614, 22)
	_ui.add_child(top)
	var title: Label = UiKit.label(tr("CLAW_TITLE"), 15, UiKit.FOCUS)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title)
	for k: String in [Claw.NORMAL, Claw.STAR]:
		var b: Button = UiKit.button("%s ×%d" % [tr("CLAW_MACHINE_" + k.to_upper()), Claw.coins(k)], _set_kind.bind(k), Vector2(150, 21))
		UiKit.set_consumable_icon(b, Claw.COINS[k], 15)
		UiKit.mark_selected(b, k == kind)
		top.add_child(b)
	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(UiKit.button(tr("CLAW_EXIT"), _exit, Vector2(76, 21)))
	_status = _line("", Vector2(14, 283), 9, UiKit.FOCUS)
	_status.size.x = 346
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 도움 아이템 칸: 누르면 이번 뽑기에 같이 씀 (돋보기·섞기는 바로). 올려 두면 아래에 설명
	var cell: float = (RIGHT_W - 3.0 * float(HELPERS.size() - 1)) / float(HELPERS.size())
	for i: int in HELPERS.size():
		var id: String = HELPERS[i]
		var n: int = Consumables.count(id)
		var on: bool = _helpers.has(id)
		var b: Button = UiKit.button("", _press_helper.bind(id), Vector2(cell, 37))
		b.position = Vector2(TOP_AT.x + (cell + 3.0) * float(i), 220)
		b.size = Vector2(cell, 37)
		b.add_theme_stylebox_override("normal", UiKit.selected_box() if on else UiKit.slot_box())
		b.add_theme_stylebox_override("disabled", UiKit.button_box(-0.04, 0.5))
		var tip: String = "%s: %s" % [Consumables.item_name(id), Consumables.item_desc(id)]
		b.tooltip_text = tip
		b.disabled = n <= 0
		var ic: TextureRect = UiKit.consumable_icon(id, 24)
		ic.position = Vector2((cell - 24.0) / 2.0, 2)
		ic.size = Vector2(24, 24)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.modulate = Color.WHITE if n > 0 else Color(1, 1, 1, 0.35)
		b.add_child(ic)
		var cl: Label = UiKit.label(tr("CLAW_HELPER_ON") if on else "×%d" % n, 7, UiKit.FOCUS if on else (UiKit.TEXT if n > 0 else UiKit.DIM.darkened(0.3)))
		cl.position = Vector2(0, 25)
		cl.size = Vector2(cell, 10)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cl)
		b.focus_entered.connect(func() -> void: _say(tip))
		b.mouse_entered.connect(func() -> void:
			if state == State.IDLE:
				_say(tip))
		_ui.add_child(b)
	_main = UiKit.button(tr("CLAW_INSERT"), _press_main, Vector2(260, 34))
	_main.position = Vector2(56, 300)
	_main.size = Vector2(260, 34)
	_main.disabled = Claw.reason(kind) != ""
	UiKit.set_consumable_icon(_main, Claw.COINS[kind], 20)
	UiKit.make_primary(_main, 13)
	_ui.add_child(_main)
	var autos: Array = [[tr("CLAW_AUTO_ONE"), _auto.bind(false)], [tr("CLAW_AUTO_ALL"), _auto.bind(true)]]
	for i: int in autos.size():
		var b: Button = UiKit.button(autos[i][0], autos[i][1], Vector2(126, 21))
		_ui.add_child(b)   # 테마가 적용된 뒤에 크기를 정해야 낮은 버튼이 됨
		b.position = Vector2(TOP_AT.x + 130.0 * float(i), 263)
		b.size = Vector2(126, 21)
		b.disabled = _main.disabled
	if kind == Claw.NORMAL:
		var pb: Button = UiKit.button(tr("CLAW_PREFER") % tr("CLAW_TYPE_" + _prefer().to_upper()), _cycle_prefer, Vector2(RIGHT_W, 19))
		_ui.add_child(pb)
		pb.position = Vector2(TOP_AT.x, 288)
		pb.size = Vector2(RIGHT_W, 19)
	_build_odds()
	_msg = _line("", Vector2(14, 341), 8, Color(0.7, 1, 0.78))
	var why: String = Claw.reason(kind)
	_say(text if text != "" else tr(why) if why != "" else tr("CLAW_HINT_IDLE"))
	if not _main.disabled:
		_focus_main.call_deferred()
	else:
		(top.get_child(top.get_child_count() - 1) as Button).grab_focus.call_deferred()


## 등급 확률: 등급 색 막대를 비율대로 이어 붙이고 아래에 숫자
func _build_odds() -> void:
	var odds: Array = Claw.grade_odds(kind)
	var texts: Array[String] = []
	for o: Dictionary in odds:
		texts.append("%s %d%%" % [Grades.label(o["grade"], false), roundi(float(o["rate"]) * 100.0)])
	var c: Control = Control.new()
	c.position = Vector2(TOP_AT.x, 313)
	c.size = Vector2(RIGHT_W, 6)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(-0.6, -0.6, RIGHT_W + 1.2, 7.2), UiKit.LINE)
		var x: float = 0.0
		for o: Dictionary in odds:
			var w: float = RIGHT_W * float(o["rate"])
			var col: Color = Grades.color(o["grade"])
			c.draw_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + w, 0), Vector2(x + w, 6), Vector2(x, 6)]),
					PackedColorArray([col.lightened(0.25), col.lightened(0.25), col.darkened(0.3), col.darkened(0.3)]))
			x += w)
	_ui.add_child(c)
	var l: Label = _line(tr("CLAW_ODDS") % " · ".join(texts), Vector2(TOP_AT.x, 321), 7, UiKit.DIM)
	l.size.x = RIGHT_W
	l.tooltip_text = l.text


func _focus_main() -> void:
	if state == State.IDLE and is_instance_valid(_main):
		_main.grab_focus()


func _line(text: String, at: Vector2, size: int, color: Color) -> Label:
	var l: Label = UiKit.label(text, size, color)
	l.position = at
	l.size = Vector2(612, 14)
	l.clip_text = true
	_ui.add_child(l)
	return l


func _say(text: String) -> void:
	_msg.text = text


func _set_kind(k: String) -> void:
	kind = k
	_reset()


func _prefer() -> String:
	var p: String = String(GameState.profile["settings"].get("pick", "character"))
	return p if PREFERS.has(p) else "character"


func _cycle_prefer() -> void:
	GameState.profile["settings"]["pick"] = PREFERS[(PREFERS.find(_prefer()) + 1) % PREFERS.size()]
	_build_ui()


func _press_helper(id: String) -> void:
	if Claw.INSTANT.has(id):
		var err: String = Claw.use_instant(id, kind)
		if err == "":
			AudioBus.sfx("level_up")
			SaveManager.save_current()
		_reset(tr(err) if err != "" else tr("CLAW_USED") % Consumables.item_name(id))
		return
	if _helpers.has(id):
		_helpers.erase(id)
	else:
		_helpers.append(id)
	_build_ui("%s: %s" % [Consumables.item_name(id), Consumables.item_desc(id)])


func _exit() -> void:
	SaveManager.save_current()
	closed.emit()


# ---------------------------------------------------------------- 조종

func _press_main() -> void:
	if state == State.PLAY:
		drop()
	elif state == State.IDLE and Claw.reason(kind) == "":
		_start_play()


func _start_play() -> void:
	state = State.PLAY
	pos = Vector2(Claw.radius(), Claw.field().y - Claw.radius())
	_time_left = float(Claw.cfg()["time_limit"]) + (Consumables.value(Claw.HOURGLASS) if _helpers.has(Claw.HOURGLASS) else 0.0)
	AudioBus.sfx("gold")
	for c: Node in _ui.get_children():
		if c is Button and c != _main:
			(c as Button).disabled = true
		elif c is HBoxContainer:
			for b: Node in c.get_children():
				if b is Button:
					(b as Button).disabled = true
	_main.text = tr("CLAW_DROP")
	_main.focus_mode = Control.FOCUS_NONE   # 키보드는 _input에서 직접 받음
	_say(tr("CLAW_HINT_PLAY"))


func aim() -> Vector2:
	return (pos + _sway).clamp(Vector2.ZERO, Claw.field())


func _process(delta: float) -> void:
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	if state == State.PLAY:
		_steer(dt)
		_time_left -= dt
		var i: int = Claw.target_at(kind, aim())
		if i >= 0:
			_status.text = tr("CLAW_STATUS") % [ceili(maxf(0.0, _time_left)), CardRewards.describe(Claw.capsules(kind)[i]["card"]),
					roundi(Claw.hold_chance(kind, aim(), _helpers) * 100.0)]
			_status.label_settings.font_color = Color(1, 0.5, 0.45) if _time_left < 5.0 else UiKit.TEXT
		if _time_left <= 0.0:
			drop()
	_front.queue_redraw()
	_top.queue_redraw()


func _steer(dt: float) -> void:
	var c: Dictionary = Claw.cfg()
	var dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var m: Vector2 = _root.get_local_mouse_position()
		if Rect2(TOP_AT, PANEL * TOP_PANEL_SCALE).has_point(m):
			dir = (((m - TOP_AT) / TOP_PANEL_SCALE - _top_origin()) / TOP_SCALE - pos) / 12.0
		elif Rect2(FRONT_AT, PANEL * FRONT_SCALE).has_point(m):
			dir = Vector2((((m.x - FRONT_AT.x) / FRONT_SCALE - PANEL.x / 2.0) + Claw.field().x / 2.0 - pos.x) / 12.0, 0.0)
	dir = dir.limit_length(1.0)
	var before: Vector2 = _vel
	_vel = _vel.move_toward(dir * float(c["speed"]), (float(c["accel"]) if dir != Vector2.ZERO else float(c["friction"])) * dt)
	pos += _vel * dt
	var lim: Vector2 = Claw.field()
	if pos.x < 0.0 or pos.x > lim.x:
		_vel.x = 0.0
	if pos.y < 0.0 or pos.y > lim.y:
		_vel.y = 0.0
	pos = pos.clamp(Vector2.ZERO, lim)
	# 줄에 매달린 집게: 속도가 바뀌면 반대로 흔들리다 잦아듦
	var max_sway: float = float(c["swing_calm"] if _helpers.has(Claw.HOURGLASS) else c["swing"])
	_sway_v += (-_sway * 60.0 - _sway_v * 3.2) * dt - (_vel - before) * 0.35 * max_sway / 5.0
	_sway = (_sway + _sway_v * dt).limit_length(max_sway)


func _input(event: InputEvent) -> void:
	var press: bool = event.is_action_pressed("attack_light") or event.is_action_pressed("ui_accept") or event.is_action_pressed("jump")
	var back: bool = event.is_action_pressed("ui_cancel") or event.is_action_pressed("dodge")
	match state:
		State.PLAY:
			if press:
				drop()
			if press or back or event is InputEventKey or event is InputEventJoypadButton:
				get_viewport().set_input_as_handled()
		State.DROP:
			if press or back or event is InputEventMouseButton and event.is_pressed():
				skip()
				get_viewport().set_input_as_handled()
		State.RESULT:
			if back:
				_reset()
				get_viewport().set_input_as_handled()
		State.IDLE:
			if back:
				get_viewport().set_input_as_handled()
				_exit()


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 집게 내리기

func drop() -> void:
	if state != State.PLAY:
		return
	var at: Vector2 = aim()
	pos = at
	_sway = Vector2.ZERO
	_vis = Claw.capsules(kind).duplicate()
	var r: Dictionary = Claw.pull(kind, at, _helpers)
	if r["error"] != "":
		_reset(tr(r["error"]))
		return
	SaveManager.save_current()
	state = State.DROP
	_status.text = ""
	_main.disabled = true
	_say(tr("CLAW_SKIP"))
	AudioBus.sfx("swing")
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_dip(r["target"], [r["target"]] if r["slipped"] else r["got"])
	if r["slipped"]:
		_tween.tween_property(self, "_height", 0.55, 0.3)
		_tween.tween_callback(_slip)
		_tween.tween_property(self, "_fall", 1.0, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		_tween.tween_callback(_landed)
		_tween.tween_property(self, "pos", _at(r["got"][0]), 0.3).set_trans(Tween.TRANS_SINE)
		_dip(r["got"][0], r["got"])
	_tween.tween_property(self, "_height", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, "pos", Vector2(0.0, Claw.field().y), 0.5).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func() -> void: _show_result([r]))


## 캡슐로 내려가 집음
func _dip(cap: Dictionary, take: Array) -> void:
	_tween.tween_callback(func() -> void: _dip_z = float(cap["z"]))
	_tween.tween_property(self, "_height", 1.0, 0.42).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property(self, "pos", _at(cap), 0.42).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func() -> void:
		_closed_claw = true
		AudioBus.sfx("guard")
		_carry = take.duplicate()
		for c: Dictionary in take:
			_vis.erase(c))
	_tween.tween_interval(0.18)


func _slip() -> void:
	_fall_cap = _carry[0]
	_fall = 0.0
	_carry = []
	_closed_claw = false
	AudioBus.sfx("dodge")
	_say(tr("CLAW_SLIPPED"))


func _landed() -> void:
	_vis.append(_fall_cap)
	_fall = -1.0
	_fall_cap = {}
	AudioBus.sfx("hit_light")


## 연출 건너뛰기
func skip() -> void:
	if state == State.DROP and _tween != null and _tween.is_valid():
		_tween.custom_step(20.0)


func _at(cap: Dictionary) -> Vector2:
	return Vector2(float(cap["x"]), float(cap["y"]))


# ---------------------------------------------------------------- 자동 뽑기

func _auto(all: bool) -> void:
	var results: Array = []
	while Claw.reason(kind) == "":
		results.append(Claw.auto_pull(kind, _prefer() if kind == Claw.NORMAL else "character"))
		if not all:
			break
	if results.is_empty():
		_build_ui()
		return
	SaveManager.save_current()
	_show_result(results)


# ---------------------------------------------------------------- 결과

func _show_result(results: Array) -> void:
	state = State.RESULT
	_carry = []
	UiKit.clear(_overlay)
	_overlay.visible = true
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.07, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var got: Array = []
	var ups: Array = []
	var gold: int = 0
	for r: Dictionary in results:
		got.append_array(r["got"])
		ups.append_array(r["star_up"])
		gold += int(r["gold"])
	var title: String = tr("CLAW_RESULT")
	if results.size() == 1 and bool(results[0]["slipped"]):
		title = tr("CLAW_RESULT_SLIP") % CardRewards.describe(results[0]["target"]["card"])
	if gold > 0:
		title = tr("BAG_FULL_TO_GOLD") % gold
	var tl: Label = UiKit.label(title, 16, UiKit.FOCUS)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.position = Vector2(20, 58)
	tl.size = Vector2(600, 24)
	tl.clip_text = true
	_overlay.add_child(tl)
	if got.size() <= 4:
		var w: float = 120.0 * float(got.size()) - 10.0
		for i: int in got.size():
			_open_capsule(got[i], bool(ups[i]), Vector2(320.0 - w / 2.0 + 120.0 * float(i), 102))
	else:
		_result_list(got, ups)
	var row: HBoxContainer = UiKit.hbox(10)
	row.position = Vector2(170, 284)
	row.size = Vector2(300, 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay.add_child(row)
	var ok: Button = UiKit.button(tr("CLAW_OK"), _reset, Vector2(120, 26))
	UiKit.make_primary(ok, 11)
	row.add_child(ok)
	if results.size() == 1 and Claw.reason(kind) == "":
		var more: Button = UiKit.button(tr("CLAW_MORE") % Claw.coins(kind), func() -> void:
			_reset()
			_start_play(), Vector2(160, 26))
		row.add_child(more)
	ok.grab_focus.call_deferred()


## 캡슐이 흔들리다 열리며 카드가 나옴 (등급은 이때 처음 보임)
func _open_capsule(cap: Dictionary, up: bool, at: Vector2) -> void:
	var card: Dictionary = cap["card"]
	var ball: Control = Control.new()
	ball.size = Vector2(84, 84)
	ball.pivot_offset = ball.size / 2.0
	ball.position = at + Vector2(13, 28)
	ball.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ball.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ball.draw.connect(func() -> void: _draw_capsule(ball, ball.size / 2.0, 84.0, cap, false))
	_overlay.add_child(ball)
	var b: Button = UiKit.card_button(card, _reset, Vector2(110, 140))
	b.position = at
	b.size = Vector2(110, 140)
	b.pivot_offset = b.size / 2.0
	b.focus_mode = Control.FOCUS_NONE
	b.visible = false
	_overlay.add_child(b)
	var tw: Tween = ball.create_tween()
	tw.set_ignore_time_scale(true)
	for a: float in [0.22, -0.22, 0.16, -0.16, 0.0]:
		tw.tween_property(ball, "rotation", a, 0.08)
	tw.tween_property(ball, "scale", Vector2(1.35, 1.35), 0.12)
	tw.parallel().tween_property(ball, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func() -> void:
		ball.visible = false
		b.visible = true
		b.scale = Vector2(0.6, 0.6)
		b.create_tween().set_ignore_time_scale(true).tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		AudioBus.sfx("gold" if card["type"] == "gold" else "card_pick")
		if card["type"] in ["character", "equip"]:
			UiKit.rare_reveal(b, String(card["grade"]))
		if up:
			var l: Label = UiKit.label(tr("CLAW_STAR_UP"), 10, Color(1, 0.9, 0.4))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.position = Vector2(0, 142)
			l.size = Vector2(110, 14)
			b.add_child(l))


## 한꺼번에 뽑은 결과: 작은 칸 여러 개
func _result_list(got: Array, ups: Array) -> void:
	var sc: ScrollContainer = UiKit.scroll(Vector2(560, 186))
	sc.position = Vector2(40, 88)
	sc.size = Vector2(560, 186)
	_overlay.add_child(sc)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 6
	sc.add_child(grid)
	for i: int in got.size():
		var card: Dictionary = got[i]["card"]
		var v: VBoxContainer = UiKit.vbox(0)
		v.custom_minimum_size = Vector2(88, 58)
		var ball: Control = Control.new()
		ball.custom_minimum_size = Vector2(88, 34)
		ball.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ball.draw.connect(func() -> void: _draw_capsule(ball, Vector2(44, 17), 32.0, got[i], false))
		v.add_child(ball)
		var graded: bool = card["type"] in ["character", "equip"]
		for t: Array in [[CardRewards.describe(card), UiKit.TEXT],
				[(Grades.label(card["grade"], card["type"] == "equip") + (" ▲" if ups[i] else "")) if graded else "", Grades.color(card["grade"])]]:
			var l: Label = UiKit.label(t[0], 7, t[1])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.custom_minimum_size = Vector2(88, 0)
			l.clip_text = true
			v.add_child(l)
		grid.add_child(v)
	AudioBus.sfx("level_up")


# ---------------------------------------------------------------- 그리기

func _top_origin() -> Vector2:
	return Vector2((PANEL.x - Claw.field().x * TOP_SCALE) / 2.0, 14.0 + (PANEL.y - 22.0 - Claw.field().y * TOP_SCALE) / 2.0)


## 칸 좌표 → 정면 화면의 바닥 점 (뒤쪽일수록 위·가운데로 모임)
func _front_ground(p: Vector2) -> Vector2:
	var t: float = p.y / Claw.field().y
	return Vector2(PANEL.x / 2.0 + (p.x - Claw.field().x / 2.0) * lerpf(0.98, 1.14, t), lerpf(136.0, 200.0, t))


func _front_scale(p: Vector2) -> float:
	return lerpf(0.84, 1.08, p.y / Claw.field().y)


func _capsule_size() -> float:
	return Claw.radius() * 2.0 * 1.12


func _draw_capsule(c: Control, center: Vector2, size: float, cap: Dictionary, show_grade: bool = true, buried: bool = false) -> void:
	var card: Dictionary = cap["card"]
	var r: Rect2 = Rect2(center - Vector2(size, size) / 2.0, Vector2(size, size))
	c.draw_texture_rect(_tex["capsule_back"], r, false)
	c.draw_texture_rect(_tex["capsule_tint"], r, false, Color(TINTS.get(card["type"], Color.WHITE), 0.92))
	var icon: Texture2D = card_texture(card)
	if icon != null:
		var s: float = size * 0.7
		var ir: Rect2 = Rect2(center - Vector2(s, s) / 2.0, Vector2(s, s))
		c.draw_texture_rect(icon, Rect2(ir.position + Vector2(1, 1), ir.size), false, Color(0, 0, 0, 0.45))
		c.draw_texture_rect(icon, ir, false)
	else:   # 경험치팩: 글자로
		var fs: int = maxi(8, int(size * 0.34))
		c.draw_string_outline(c.get_theme_default_font(), center + Vector2(-size / 2.0, size * 0.12), "EXP", HORIZONTAL_ALIGNMENT_CENTER, size, fs, 3, Color.BLACK)
		c.draw_string(c.get_theme_default_font(), center + Vector2(-size / 2.0, size * 0.12), "EXP", HORIZONTAL_ALIGNMENT_CENTER, size, fs, Color(1, 0.95, 0.7))
	c.draw_texture_rect(_tex["capsule_gloss"], r, false)
	if buried:   # 위 캡슐에 눌려 아직 못 집음
		c.draw_circle(center, size * 0.49, Color(0.02, 0.03, 0.12, 0.45))
	if show_grade and bool(cap["seen"]) and card["type"] in ["character", "equip"]:
		var col: Color = Grades.color(card["grade"])
		c.draw_arc(center, size * 0.52, 0.0, TAU, 28, col, 2.0)
		var at: Vector2 = center + Vector2(-size / 2.0, size * 0.52)
		c.draw_string_outline(c.get_theme_default_font(), at, String(card["grade"]), HORIZONTAL_ALIGNMENT_CENTER, size, 10, 4, Color.BLACK)
		c.draw_string(c.get_theme_default_font(), at, String(card["grade"]), HORIZONTAL_ALIGNMENT_CENTER, size, 10, col.lightened(0.3))


## 캡슐 겉에 그려진 그림 (등급은 티 나지 않게 장비는 늘 C 모양). 없으면 null
static func card_texture(card: Dictionary) -> Texture2D:
	var path: String = ""
	match String(card["type"]):
		"character":
			path = "res://assets/ui/portraits/%s.png" % card["id"]
		"equip":
			path = Collection.item_icon({"kind": card["kind"], "grade": "C", "element": card.get("element", "")})
		"item":
			path = Consumables.icon_path(String(card["id"]))
		"gold":
			path = "res://assets/ui/gold.png"
	if path == "":
		return null
	if not _icons.has(path):   # 붙잡아 두지 않으면 그리기 전에 사라져 흰 네모로 보임
		_icons[path] = load(HdArt.path(path)) if ResourceLoader.exists(path) else null
	return _icons[path] as Texture2D


## 정면에서 그리는 차례 (위층은 받치고 있는 캡슐보다 나중)
func _depth(cap: Dictionary) -> float:
	return float(cap["y"]) + float(cap["z"]) * Claw.radius()


## 화면 뒤: 짙은 남색에 위에서 내려오는 은은한 빛
func _draw_bg(c: Control) -> void:
	var s: Vector2 = c.size
	c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
			PackedColorArray([Color(0.055, 0.08, 0.2), Color(0.055, 0.08, 0.2), Color(0.012, 0.018, 0.055), Color(0.012, 0.018, 0.055)]))
	c.draw_texture_rect(UiKit.glow_texture(), Rect2(-80, -160, 560, 480), false, Color(0.3, 0.42, 0.95, 0.2))
	c.draw_set_transform(Vector2(96, 27))
	UiKit.draw_divider(c, 448.0)
	c.draw_set_transform(Vector2.ZERO)


## 네 꼭짓점을 위 색 → 아래 색으로 채움
func _fill(c: Control, p: PackedVector2Array, a: Color, b: Color) -> void:
	c.draw_polygon(p, PackedColorArray([a, a, b, b]))


## 기계 안(정면): 밤하늘빛 벽 + 마름모 무늬 + 바닥 + 금 레일
func _draw_machine_front() -> void:
	var w: float = PANEL.x
	var h: float = PANEL.y
	_fill(_front, PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, 128), Vector2(0, 128)]), Color(0.05, 0.08, 0.24), Color(0.12, 0.2, 0.52))
	for i: int in 13:   # 벽 마름모 무늬
		for j: int in 6:
			var p: Vector2 = Vector2(float(i) * 25.0 + (12.5 if j % 2 == 1 else 0.0), 10.0 + float(j) * 22.0)
			_front.draw_polyline(PackedVector2Array([p + Vector2(0, -11), p + Vector2(12.5, 0), p + Vector2(0, 11)]), Color(0.75, 0.82, 1.0, 0.06), 0.5, true)
	_front.draw_texture_rect(UiKit.glow_texture(), Rect2(w * 0.5 - 150, -30, 300, 190), false, Color(0.45, 0.6, 1.0, 0.3))
	_fill(_front, PackedVector2Array([Vector2(20, 128), Vector2(w - 20, 128), Vector2(w, h), Vector2(0, h)]), Color(0.17, 0.2, 0.46), Color(0.07, 0.08, 0.22))
	_fill(_front, PackedVector2Array([Vector2(0, 128), Vector2(20, 128), Vector2(0, h), Vector2(0, h)]), Color(0.06, 0.09, 0.26), Color(0.03, 0.04, 0.13))
	_fill(_front, PackedVector2Array([Vector2(w - 20, 128), Vector2(w, 128), Vector2(w, h), Vector2(w, h)]), Color(0.06, 0.09, 0.26), Color(0.03, 0.04, 0.13))
	_front.draw_line(Vector2(20, 128), Vector2(w - 20, 128), Color(UiKit.LINE, 0.7), 0.8, true)
	_front.draw_line(Vector2(20, 128), Vector2(0, h), Color(UiKit.LINE, 0.35), 0.6, true)
	_front.draw_line(Vector2(w - 20, 128), Vector2(w, h), Color(UiKit.LINE, 0.35), 0.6, true)
	_fill(_front, PackedVector2Array([Vector2(0, 11), Vector2(w, 11), Vector2(w, 17), Vector2(0, 17)]), Color(1.0, 0.9, 0.64), Color(0.55, 0.38, 0.14))


## 위에서 본 바닥: 남색 벨벳 + 옅은 금 격자
func _draw_machine_top() -> void:
	_fill(_top, PackedVector2Array([Vector2.ZERO, Vector2(PANEL.x, 0), PANEL, Vector2(0, PANEL.y)]), Color(0.13, 0.17, 0.42), Color(0.06, 0.08, 0.23))
	_top.draw_texture_rect(UiKit.glow_texture(), Rect2(-20, -40, PANEL.x + 40, PANEL.y + 80), false, Color(0.4, 0.55, 1.0, 0.16))
	for i: int in range(1, 10):
		_top.draw_line(Vector2(float(i) * 30.0, 0), Vector2(float(i) * 30.0, PANEL.y), Color(UiKit.LINE, 0.13), 0.5)
		if i < 8:
			_top.draw_line(Vector2(0, float(i) * 30.0 - 13.0), Vector2(PANEL.x, float(i) * 30.0 - 13.0), Color(UiKit.LINE, 0.13), 0.5)


## 유리 반사 + 금테 두 줄 + 모서리 마름모
func _draw_glass(c: Control) -> void:
	for x: float in [18.0, 52.0]:
		var ww: float = 22.0 if x < 40.0 else 8.0
		_fill(c, PackedVector2Array([Vector2(x + 30.0, 0), Vector2(x + 30.0 + ww, 0), Vector2(x - 25.0 + ww, PANEL.y), Vector2(x - 25.0, PANEL.y)]), Color(1, 1, 1, 0.075), Color(1, 1, 1, 0.0))
	c.draw_rect(Rect2(Vector2.ONE, PANEL - Vector2.ONE * 2.0), Color(0.03, 0.04, 0.12), false, 5.0)
	c.draw_rect(Rect2(Vector2.ONE * 0.7, PANEL - Vector2.ONE * 1.4), UiKit.LINE, false, 1.4)
	c.draw_rect(Rect2(Vector2.ONE * 4.2, PANEL - Vector2.ONE * 8.4), Color(UiKit.FOCUS, 0.7), false, 0.7)
	for p: Vector2 in [Vector2(5, 5), Vector2(PANEL.x - 5, 5), Vector2(5, PANEL.y - 5), PANEL - Vector2(5, 5)]:
		c.draw_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]),
				PackedColorArray([Color(1, 0.96, 0.8), Color(0.88, 0.7, 0.36), Color(0.66, 0.47, 0.18), Color(0.95, 0.83, 0.55)]))


func _draw_front() -> void:
	_draw_machine_front()
	var at: Vector2 = aim() if state != State.DROP else pos
	var ground: Vector2 = _front_ground(at)
	var target: int = Claw.target_at(kind, at) if state == State.PLAY else -1
	var order: Array = range(_vis.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _depth(_vis[a]) < _depth(_vis[b]))
	var claw_drawn: bool = false
	for i: int in order:
		var p: Vector2 = _at(_vis[i])
		if not claw_drawn and _depth(_vis[i]) > at.y + 2.0 + _dip_z * Claw.radius() and state == State.DROP:
			_draw_claw_front(ground, at)
			claw_drawn = true
		var size: float = _capsule_size() * _front_scale(p)
		var g: Vector2 = _front_ground(p)
		if int(_vis[i]["z"]) == 0:
			_front.draw_set_transform(g, 0.0, Vector2(1.0, 0.32))
			_front.draw_circle(Vector2.ZERO, size * 0.5, Color(0, 0, 0.04, 0.45))
			_front.draw_set_transform(Vector2.ZERO)
		g.y -= float(_vis[i]["z"]) * size * LIFT
		_draw_capsule(_front, g - Vector2(0, size * 0.46), size, _vis[i], true, not Claw.covers(_vis, i).is_empty())
		if i == target:
			_front.draw_arc(g - Vector2(0, size * 0.46), size * 0.56, 0.0, TAU, 28, Color(1, 0.95, 0.5), 1.5)
	if not claw_drawn:
		_draw_claw_front(ground, at)
	_draw_glass(_front)


func _draw_claw_front(ground: Vector2, at: Vector2) -> void:
	var s: float = _front_scale(at)
	var claw_size: Vector2 = Vector2(52, 44) * s
	var lift: float = _dip_z * _capsule_size() * s * LIFT if state == State.DROP else 0.0
	var low: float = ground.y - _capsule_size() * s * 0.35 - lift
	var tip: float = lerpf(66.0, low, _height)
	var x: float = ground.x
	if state == State.PLAY:   # 바닥 그림자로 깊이를 알려 줌
		_front.draw_set_transform(ground, 0.0, Vector2(1.0, 0.35))
		_front.draw_arc(Vector2.ZERO, 12.0 * s, 0.0, TAU, 24, Color(1, 0.86, 0.5, 0.9), 2.0)
		_front.draw_set_transform(Vector2.ZERO)
		_front.draw_dashed_line(Vector2(x, tip), ground, Color(1, 0.86, 0.5, 0.6), 1.0, 3.0)
	var rail_x: float = _front_ground(pos).x
	_front.draw_line(Vector2(rail_x, 15), Vector2(x, tip - claw_size.y + 2.0), Color(0.02, 0.03, 0.1), 3.4)
	_front.draw_line(Vector2(rail_x, 15), Vector2(x, tip - claw_size.y + 2.0), Color(0.86, 0.72, 0.42), 1.8)
	for i: int in _carry.size():
		_draw_capsule(_front, Vector2(x + float(i) * 14.0 * s, tip - 4.0 * s), _capsule_size() * s, _carry[i])
	_front.draw_texture_rect(_tex["claw_closed" if _closed_claw else "claw_open"], Rect2(Vector2(x - claw_size.x / 2.0, tip - claw_size.y), claw_size), false)
	if _fall >= 0.0:
		_draw_capsule(_front, Vector2(x, lerpf(tip, ground.y - _capsule_size() * s * 0.46 - lift, _fall)), _capsule_size() * s, _fall_cap)


func _draw_top() -> void:
	_draw_machine_top()
	var o: Vector2 = _top_origin()
	var at: Vector2 = aim() if state != State.DROP else pos
	var size: float = _capsule_size() * TOP_SCALE
	for z: int in 2:   # 아래층부터
		for i: int in _vis.size():
			if int(_vis[i]["z"]) == z:
				_top.draw_circle(o + _at(_vis[i]) * TOP_SCALE + Vector2(2, 3), size * 0.48, Color(0, 0, 0.04, 0.4))
		for i: int in _vis.size():
			if int(_vis[i]["z"]) == z:
				_draw_capsule(_top, o + _at(_vis[i]) * TOP_SCALE, size, _vis[i], true, not Claw.covers(_vis, i).is_empty())
	var c: Vector2 = o + at * TOP_SCALE
	if _fall >= 0.0:
		_draw_capsule(_top, c, size, _fall_cap)
	for i: int in _carry.size():
		_draw_capsule(_top, c + Vector2(float(i) * 14.0, 0), size * (1.0 + 0.15 * (1.0 - _height)), _carry[i])
	if state == State.PLAY:
		var i: int = Claw.target_at(kind, at)
		if i >= 0:
			_top.draw_arc(o + _at(Claw.capsules(kind)[i]) * TOP_SCALE, size * 0.56, 0.0, TAU, 28, Color(1, 0.95, 0.5), 2.0)
		_top.draw_line(Vector2(0, c.y), Vector2(PANEL.x, c.y), Color(1, 0.86, 0.5, 0.45), 1.0)
		_top.draw_line(Vector2(c.x, 0), Vector2(c.x, PANEL.y), Color(1, 0.86, 0.5, 0.45), 1.0)
	var k: float = lerpf(1.0, 0.82, _height)
	_top.draw_texture_rect(_tex["claw_top"], Rect2(c - Vector2(22, 22) * k, Vector2(44, 44) * k), false, Color(1, 1, 1, 0.55 if state == State.PLAY else 0.9))
	_draw_glass(_top)
