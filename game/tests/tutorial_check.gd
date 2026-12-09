extends Node
## 튜토리얼 영상 점검 (2026-12-09 새 튜토리얼): 설정 파일 parts, 자막 번역 키 3개 언어, 자막 시각이 part 안에 있고 겹치지 않음,
## 자막이 상자 안에 한 줄로 들어감 (사용자 요청: 두 줄 금지 — 기본 글자 크기에서 넘치면 실패), 영상 파일 길이·재생 화면.

const MIN_FIT_PX: int = 10   # 재생 화면이 글자를 줄이는 하한보다 넉넉하게: 이 크기에서도 안 들어가면 문장을 줄여야 함

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[TutorialCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TutorialVideo.CONFIG))
	var parts: Array = cfg.get("parts", [])
	_ok(parts.size() >= 10, "parts %d개 (조작 + 탑의 재미 소개)" % parts.size())
	var total: float = 0.0
	var titles: Dictionary = {}
	var bad_time: Array = []
	var hints: Array = []
	for part: Dictionary in parts:
		var length: float = float(part["length"])
		var last: float = 0.0
		for cap: Dictionary in part.get("captions", []):
			if float(cap["from"]) < last - 0.001 or float(cap["to"]) > length + 0.001 or float(cap["from"]) >= float(cap["to"]):
				bad_time.append("%s@%.1f" % [cap["hint"], total + float(cap["from"])])
			last = float(cap["to"])
			hints.append([cap, part])
		titles[String(part.get("title", ""))] = true
		total += length
	_ok(bad_time.is_empty(), "자막 시각이 part 안에 있고 겹치지 않음 %s" % str(bad_time))
	for t: String in ["TUT_T_WORLD", "TUT_T_BOSS", "TUT_T_GRADE", "TUT_T_ADVANCE", "TUT_T_FUSION", "TUT_T_ENHANCE", "TUT_T_DRAW", "TUT_T_TOWER"]:
		_ok(titles.has(t), "소개 장면 " + t)
	# 번역·한 줄
	var font: Font = ThemeDB.fallback_font
	var theme: Theme = UiKit.theme()
	if theme != null and theme.default_font != null:
		font = theme.default_font
	var w: float = float(cfg.get("overlay_width", 640)) - float(cfg.get("caption_margin", 40)) * 2.0 - 16.0 - 4.0
	var missing: Array = []
	var too_long: Array = []
	for loc: String in ["ko", "en", "zh_CN"]:
		TranslationServer.set_locale(loc)
		for pair: Array in hints:
			var cap: Dictionary = pair[0]
			var key: String = String(cap["hint"])
			if tr(key) == key:
				missing.append("%s:%s" % [loc, key])
				continue
			var names: Array = []
			for action: String in cap["keys"]:
				names.append(Hud.key_name(action))
			var text: String = tr(key) % names if not names.is_empty() else tr(key)
			var px: int = GameFonts.px(MIN_FIT_PX)
			if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
				too_long.append("%s:%s" % [loc, key])
		for t: String in titles:
			if t != "" and tr(t) == t:
				missing.append("%s:%s" % [loc, t])
	TranslationServer.set_locale("ko")
	_ok(missing.is_empty(), "자막·제목 번역 3개 언어 %s" % str(missing))
	_ok(too_long.is_empty(), "자막이 한 줄에 들어감 %s" % str(too_long))
	# 영상
	_ok(ResourceLoader.exists(String(cfg["video"])), "영상 파일 있음")
	var stream: VideoStream = load(String(cfg["video"]))
	var player: VideoStreamPlayer = VideoStreamPlayer.new()
	player.stream = stream
	add_child(player)
	var len_s: float = player.get_stream_length()
	_ok(len_s <= 0.0 or absf(len_s - total) < 1.0, "영상 길이 %.1f초 = parts 합 %.1f초" % [len_s, total])
	player.queue_free()
	# 재생 화면: 장면마다 제목·자막이 바뀜
	var tv: TutorialVideo = (load(TutorialVideo.SCENE) as PackedScene).instantiate() as TutorialVideo
	TutorialVideo.config_path = TutorialVideo.CONFIG
	add_child(tv)
	await get_tree().process_frame
	_ok(tv._caps.size() == hints.size() and is_equal_approx(float(tv._cfg["length"]), total), "재생 화면이 parts 자막을 이어 붙임 (%d개, %.1f초)" % [tv._caps.size(), total])
	tv._time = float(tv._ranges[5][0]) + 0.5
	tv._update_part()
	_ok(tv._rib == null, "보스 장면은 제목 리본을 숨김 (보스 HP 막대)")
	tv._time = float(tv._ranges[11][0]) + 0.5
	tv._update_part()
	_ok(tv._rib != null and is_equal_approx(tv._caption_box.position.y, float(parts[11].get("caption_y", 0))), "로비 장면은 자막을 아래로")
	tv._done = true
	tv.queue_free()
	print("[TutorialCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
