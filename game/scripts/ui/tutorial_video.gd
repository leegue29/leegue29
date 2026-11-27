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
var _caption_box: ColorRect
var _bar: ColorRect
var _shown: int = -1
var _time: float = 0.0
var _pop: float = 0.0
var _done: bool = false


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
	# 아래: 제목·건너뛰기 줄 + 자막 상자 + 진행 막대 (위쪽은 녹화된 HUD가 있어서 비움)
	# overlay_width: 자막을 덮을 너비. 게임 녹화는 오른쪽에 상태 화면이 찍혀 있어 싸움 화면(512)만 덮음
	var w: float = float(_cfg.get("overlay_width", 640))
	var ox: float = 640.0 - w   # 덮는 부분은 오른쪽에 붙음 (튜토리얼은 왼쪽 128px이 상태 화면)
	var m: float = 40.0 if w >= 640.0 else 16.0
	var strip: ColorRect = ColorRect.new()
	strip.color = Color(0.03, 0.02, 0.06, 0.82)
	strip.position = Vector2(ox + m, 290)
	strip.size = Vector2(w - m * 2.0, 14)
	add_child(strip)
	var title: Label = UiKit.label(tr(String(_cfg.get("title", "TUT_TITLE"))), 7, UiKit.FOCUS)
	title.position = Vector2(ox + m + 6.0, 290)
	add_child(title)
	var skip: Label = UiKit.label(tr("TUT_SKIP") % Hud.key_name("pause"), 7, UiKit.DIM)
	skip.position = Vector2(ox + w - m - 200.0, 290)
	skip.size = Vector2(194, 14)
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(skip)
	_caption_box = ColorRect.new()
	_caption_box.color = Color(0.03, 0.02, 0.06, 0.82)
	_caption_box.position = Vector2(ox + m, 304)
	_caption_box.size = Vector2(w - m * 2.0, 42)
	_caption_box.visible = false
	add_child(_caption_box)
	_caption = UiKit.label("", 16, Color(1, 1, 1))
	_caption.position = Vector2(ox + m + 4.0, 304)
	_caption.size = Vector2(w - m * 2.0 - 8.0, 42)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.pivot_offset = _caption.size / 2.0
	add_child(_caption)
	var back: ColorRect = ColorRect.new()
	back.color = Color(0, 0, 0, 0.6)
	back.position = Vector2(ox, 357)
	back.size = Vector2(w, 3)
	add_child(back)
	_bar = ColorRect.new()
	_bar.color = UiKit.FOCUS
	_bar.position = Vector2(ox, 357)
	_bar.size = Vector2(0, 3)
	add_child(_bar)
	_video.play()


func _process(delta: float) -> void:
	if _done:
		return
	_time = _video.stream_position if _video.is_playing() else _time + delta
	var length: float = float(_cfg["length"])
	_bar.size.x = roundf(float(_cfg.get("overlay_width", 640)) * clampf(_time / length, 0.0, 1.0))
	var idx: int = -1
	var caps: Array = _cfg["captions"]
	for i: int in caps.size():
		if _time >= float(caps[i]["from"]) and _time < float(caps[i]["to"]):
			idx = i
	if idx != _shown:
		_shown = idx
		_caption_box.visible = idx >= 0
		_caption.text = _caption_text(caps[idx]) if idx >= 0 else ""
		_pop = 0.15
	# 자막이 바뀌면 살짝 커졌다 돌아옴
	_pop = maxf(0.0, _pop - delta)
	_caption.scale = Vector2.ONE * (1.0 + _pop)
	if _time > length + 1.0:   # 영상이 끝 신호를 못 줘도 멈추지 않게
		_finish()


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
