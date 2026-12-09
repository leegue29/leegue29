class_name TutorialVideo
extends Control
## 안내 영상 재생: 영상(ogv) 위에 설정 파일의 captions를 시간에 맞춰 겹쳐 보여 줌 (지금 언어·키 설정으로).
##  - 조작 튜토리얼 (config/tutorial_video.json): 새 게임을 시작할 때 (난이도 슬롯마다 처음 한 번)
##  - 드래곤 입장 (config/intro_dragon_<층>.json): 그 층에 처음 들어갈 때
## 끝나거나 건너뛰면 next_scene으로.

const CONFIG: String = "res://config/tutorial_video.json"
const SCENE: String = "res://scenes/ui/tutorial_video.tscn"

static var next_scene: String = "res://scenes/ui/lobby.tscn"
static var config_path: String = CONFIG

var _cfg: Dictionary
var _video: VideoStreamPlayer
var _caption: Label
var _caption_box: Control
var _bar: ColorRect
var _bar_w: float = 640.0
var _shown: int = -1
var _time: float = 0.0
var _pop: float = 0.0
var _done: bool = false
var _caps: Array = []          # 자막 (영상 전체 시각). parts가 있으면 part마다 시각을 이어 붙임
var _ranges: Array = []        # [시작, 끝, part] — part마다 리본 제목·자막 자리를 바꿈
var _range_i: int = -1
var _rib: Control
var _ox: float = 0.0
var _m: float = 40.0
var _cap_px: int = 0            # 지금 part의 자막 기본 글자 크기 (px)


## 영상을 보여 준 뒤 next 장면으로 (영상 파일이 없으면 바로 next)
static func play_then(tree: SceneTree, next: String, config: String = CONFIG) -> void:
	next_scene = next
	config_path = config
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(config))
	if cfg is Dictionary and ResourceLoader.exists(String(cfg["video"])):
		tree.change_scene_to_file(SCENE)
	else:
		tree.change_scene_to_file(next)


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cfg = JSON.parse_string(FileAccess.get_file_as_string(config_path))
	_flatten()
	AudioBus.music("")
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	_video = VideoStreamPlayer.new()
	_video.stream = load(String(_cfg["video"]))
	_video.expand = true
	_video.position = Vector2.ZERO
	_video.size = Vector2(640, 360)
	_video.bus = "SFX"
	_video.finished.connect(_finish)
	add_child(_video)
	# 2026-12-06 새 디자인: 제목은 빨간 리본, 자막은 전투 화면 띠와 같은 나무 테두리 상자, 진행 막대는 금색.
	# 자리(y)는 설정 파일: 조작 튜토리얼은 녹화된 위·아래 띠(HUD)를 가리지 않게 그 사이에 둠.
	# overlay_width: 자막을 덮을 너비 (가운데 정렬, 기본 640)
	var w: float = float(_cfg.get("overlay_width", 640))
	var ox: float = (640.0 - w) / 2.0
	var m: float = float(_cfg.get("caption_margin", 40))
	var title_y: float = float(_cfg.get("title_y", 286))
	var cap_y: float = float(_cfg.get("caption_y", 304))
	var cap_h: float = float(_cfg.get("caption_h", 44))
	var bar_y: float = float(_cfg.get("bar_y", 357))
	_ox = ox
	_m = m
	_set_title(String(_cfg.get("title", "TUT_TITLE")), title_y)
	var skip: Label = UiKit.label(tr("TUT_SKIP") % Hud.key_name("pause"), 7, Color(0.9, 0.88, 0.95))
	skip.label_settings.outline_size = 3
	skip.position = Vector2(ox + w - m - 200.0, title_y + 4.0)
	skip.size = Vector2(200, 14)
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(skip)
	_caption_box = NinePatchRect.new()
	if ResourceLoader.exists(UiKit.FRAME_DIR + "bar.png"):
		(_caption_box as NinePatchRect).texture = load(UiKit.FRAME_DIR + "bar.png")
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		(_caption_box as NinePatchRect).set_patch_margin(side, UiKit.FRAME_MARGIN)
	_caption_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_caption_box.modulate = Color(1, 1, 1, 0.94)
	_caption_box.position = Vector2(ox + m, cap_y)
	_caption_box.size = Vector2(w - m * 2.0, cap_h)
	_caption_box.visible = false
	add_child(_caption_box)
	_caption = UiKit.label("", 14, Color(1, 1, 1))
	_caption.position = Vector2(ox + m + 8.0, cap_y)
	_caption.size = Vector2(w - m * 2.0 - 16.0, cap_h)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_OFF   # 자막은 늘 한 줄 (넘치면 글자를 줄임, _fit_caption)
	_caption.pivot_offset = _caption.size / 2.0
	add_child(_caption)
	var back: ColorRect = ColorRect.new()
	back.color = Color(0, 0, 0, 0.6)
	back.position = Vector2(ox + m, bar_y)
	back.size = Vector2(w - m * 2.0, 3)
	add_child(back)
	_bar = ColorRect.new()
	_bar.color = UiKit.FOCUS
	_bar.position = Vector2(ox + m, bar_y)
	_bar.size = Vector2(0, 3)
	add_child(_bar)
	_bar_w = w - m * 2.0
	_video.play()


func _process(delta: float) -> void:
	if _done:
		return
	_time = _video.stream_position if _video.is_playing() else _time + delta
	var length: float = float(_cfg["length"])
	_bar.size.x = roundf(_bar_w * clampf(_time / length, 0.0, 1.0))
	var idx: int = -1
	_update_part()
	var caps: Array = _caps
	for i: int in caps.size():
		if _time >= float(caps[i]["from"]) and _time < float(caps[i]["to"]):
			idx = i
	if idx != _shown:
		_shown = idx
		_caption_box.visible = idx >= 0
		_caption.text = _caption_text(caps[idx]) if idx >= 0 else ""
		_fit_caption()
		_pop = 0.15
	# 자막이 바뀌면 살짝 커졌다 돌아옴
	_pop = maxf(0.0, _pop - delta)
	_caption.scale = Vector2.ONE * (1.0 + _pop)
	if _time > length + 1.0:   # 영상이 끝 신호를 못 줘도 멈추지 않게
		_finish()


## parts(2026-12-09 새 튜토리얼)가 있으면 part마다의 자막 시각을 영상 전체 시각으로 바꿔 이어 붙임
func _flatten() -> void:
	if not _cfg.has("parts"):
		_caps = Array(_cfg["captions"])
		return
	var t: float = 0.0
	for part: Dictionary in _cfg["parts"]:
		var length: float = float(part["length"])
		_ranges.append([t, t + length, part])
		for cap: Dictionary in part.get("captions", []):
			var c: Dictionary = cap.duplicate()
			c["from"] = t + float(cap["from"])
			c["to"] = t + float(cap["to"])
			_caps.append(c)
		t += length
	_cfg["length"] = t


func _set_title(key: String, y: float) -> void:
	if _rib != null:
		_rib.queue_free()
		_rib = null
	if key == "":   # 제목 없는 part (보스 HP 막대를 가리지 않게)
		return
	_rib = UiKit.ribbon(tr(key), 170.0, 8)
	_rib.position = Vector2(_ox + _m - 14.0, y)
	add_child(_rib)
	move_child(_rib, 2)   # 영상 위, 자막 상자 아래


## 지금 part가 바뀌면 리본 제목·자막 자리를 그 part 설정으로 (없으면 전체 설정)
func _update_part() -> void:
	for i: int in _ranges.size():
		if _time >= float(_ranges[i][0]) and _time < float(_ranges[i][1]):
			if i == _range_i:
				return
			var prev: Dictionary = _ranges[_range_i][2] if _range_i >= 0 else {}
			_range_i = i
			var part: Dictionary = _ranges[i][2]
			var title_y: float = float(part.get("title_y", _cfg.get("title_y", 286)))
			var title: String = String(part.get("title", _cfg.get("title", "TUT_TITLE")))
			if prev.is_empty() or String(prev.get("title", "")) != title or float(prev.get("title_y", -1)) != float(part.get("title_y", -1)) or bool(prev.get("hide_title", false)) != bool(part.get("hide_title", false)):
				_set_title("" if bool(part.get("hide_title", false)) else title, title_y)
			var cap_y: float = float(part.get("caption_y", _cfg.get("caption_y", 304)))
			var cap_h: float = float(part.get("caption_h", _cfg.get("caption_h", 44)))
			_caption_box.position.y = cap_y
			_caption_box.size.y = cap_h
			_caption.position.y = cap_y
			_caption.size.y = cap_h
			_caption.pivot_offset = _caption.size / 2.0
			_cap_px = GameFonts.px(int(part.get("caption_size", 14)))
			_fit_caption()
			_bar.position.y = float(part.get("bar_y", _cfg.get("bar_y", 357)))
			_bar.get_parent().get_child(_bar.get_index() - 1).position.y = _bar.position.y
			return


## 자막이 상자 너비를 넘으면 한 줄에 들어갈 때까지 글자를 줄임 (최소 8px)
func _fit_caption() -> void:
	if _cap_px <= 0:
		_cap_px = _caption.label_settings.font_size
	var font: Font = _caption.label_settings.font if _caption.label_settings.font != null else _caption.get_theme_default_font()
	var room: float = _caption.size.x - 4.0
	var px: int = _cap_px
	while px > 8 and font.get_string_size(_caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	_caption.label_settings.font_size = px


func _caption_text(cap: Dictionary) -> String:
	var names: Array = []
	for action: String in cap["keys"]:
		names.append(Hud.key_name(action))
	return tr(String(cap["hint"])) % names if not names.is_empty() else tr(String(cap["hint"]))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_video.stop()
	get_tree().change_scene_to_file.call_deferred(next_scene)
