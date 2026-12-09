extends Node
## 음악·효과음 재생 창구 (자동 로드: AudioBus)
## 소리는 이름으로 부름: AudioBus.sfx("hit_light"), AudioBus.music("battle"). 이름 → 파일·음량은 tuning audio 표.
## - 효과음: 플레이어 풀(audio.sfx_voices개)을 돌려 씀 (전투 중 새로 만들지 않음, CLAUDE.md 성능 규칙).
##   같은 소리는 gap초 안에 다시 울리지 않고, 음높이를 조금씩 흔들어 반복이 덜 거슬리게 함.
## - 음악: 플레이어 2개로 서로 엇갈려 줄였다 키움(크로스페이드). 끝과 처음이 이어지게 반복.
## 버스: 효과음 SFX, 음악 Music (볼륨은 설정 화면, GameSettings).
## - 모든 소리 파일은 시작할 때 뒤에서(스레드) 미리 불러 둠. 전투 중 처음 울리는 소리를 그때 불러오면
##   한 번에 7~28ms씩 화면이 멈췄음(전투 끊김 원인).

var _sfx_players: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _streams: Dictionary = {}     # 경로 -> AudioStream
var _loading: Dictionary = {}     # 뒤에서 불러오는 중인 경로 -> true
var _last_play: Dictionary = {}   # 소리 이름 -> 마지막으로 울린 시각
var _music_players: Array[AudioStreamPlayer] = []
var _music_on: int = 0
var music_name: String = ""
var played_count: int = 0         # 테스트용: 실제로 울린 효과음 수
var music_loops: int = 0          # 테스트용: 반복 지점에서 이어 붙인 수


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # 일시정지 메뉴에서도 버튼 소리
	GameSettings.ensure_buses()
	var cfg: Dictionary = _cfg()
	for i: int in int(cfg.get("sfx_voices", 16)):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)
	for i: int in 2:
		var m: AudioStreamPlayer = AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music_players.append(m)
	_preload_all(cfg)
	print("[AudioBus] 준비됨 (효과음 %d개 소리 칸, 음악 %d곡)" % [_sfx_players.size(), cfg.get("music", {}).size()])


## 효과음·음악 파일을 모두 뒤에서 불러오기 시작 (끝나기 전에 울리면 그 소리만 기다림)
func _preload_all(cfg: Dictionary) -> void:
	var paths: Array = []
	for e: Variant in cfg.get("sfx", {}).values():
		paths.append(String((e as Dictionary).get("file", "")))
	for path: Variant in cfg.get("music", {}).values():
		paths.append(String(path))
	for path: String in paths:
		if path == "" or _loading.has(path) or _streams.has(path) or not ResourceLoader.exists(path):
			continue
		if ResourceLoader.load_threaded_request(path, "AudioStream") == OK:
			_loading[path] = true


func _cfg() -> Dictionary:
	return DataDB.get_tuning().get("audio", {})


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		if _loading.has(path):
			_loading.erase(path)
			_streams[path] = ResourceLoader.load_threaded_get(path) as AudioStream
		else:
			_streams[path] = load(path) if ResourceLoader.exists(path) else null
		if _streams[path] == null:
			push_warning("[AudioBus] 소리 파일 없음: %s" % path)
	return _streams[path]


## 효과음. 돌려줌: 울렸는지 (간격 제한·파일 없음이면 false)
func sfx(event_name: String) -> bool:
	var cfg: Dictionary = _cfg()
	var e: Dictionary = cfg.get("sfx", {}).get(event_name, {})
	if e.is_empty():
		push_warning("[AudioBus] 모르는 효과음: %s" % event_name)
		return false
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(_last_play.get(event_name, -99.0)) < float(e.get("gap", cfg.get("default_gap", 0.02))):
		return false
	var st: AudioStream = _stream(String(e["file"]))
	if st == null:
		return false
	_last_play[event_name] = now
	# 쉬고 있는 칸, 없으면 가장 오래된 칸을 빼앗음
	var p: AudioStreamPlayer = null
	for i: int in _sfx_players.size():
		var c: AudioStreamPlayer = _sfx_players[(_next_voice + i) % _sfx_players.size()]
		if not c.playing:
			p = c
			break
	if p == null:
		p = _sfx_players[_next_voice % _sfx_players.size()]
	_next_voice = (_sfx_players.find(p) + 1) % _sfx_players.size()
	var jitter: float = float(cfg.get("pitch_jitter", 0.0))
	p.stream = st
	p.volume_db = float(e.get("db", 0.0))
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.play()
	played_count += 1
	return true


## 음악 바꾸기 (같은 곡이면 그대로). "" = 끄기
## 이 층의 전투 음악 이름: battle_s<섹터>가 설정에 있으면 그것, 없으면 battle
func battle_track(sector: int) -> String:
	var key: String = "battle_s%d" % sector
	return key if _cfg().get("music", {}).has(key) else "battle"


func music(track: String) -> void:
	if track == music_name:
		return
	music_name = track
	var fade: float = float(_cfg().get("music_fade", 0.8))
	var old: AudioStreamPlayer = _music_players[_music_on]
	_music_on = 1 - _music_on
	var cur: AudioStreamPlayer = _music_players[_music_on]
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(old, "volume_db", -80.0, fade)
	tw.chain().tween_callback(func() -> void:
		if _music_players[_music_on] != old:   # 그사이 반복 이음으로 다시 지금 곡이 됐으면 멈추지 않음
			old.stop())
	if track == "":
		return
	var path: String = String(_cfg().get("music", {}).get(track, ""))
	var st: AudioStream = _stream(path) if path != "" else null
	if st == null:
		return
	_make_loop(st)
	cur.stream = st
	cur.volume_db = -40.0
	cur.play()
	var tw2: Tween = create_tween()
	tw2.tween_property(cur, "volume_db", music_target_db(track), fade)
	print("[AudioBus] 음악: %s" % track)


## 곡 설정 (tuning audio.music_tracks.<파일 이름>, 없으면 {})
func track_cfg(track: String) -> Dictionary:
	var path: String = String(_cfg().get("music", {}).get(track, ""))
	return _cfg().get("music_tracks", {}).get(path.get_file().get_basename(), {})


## 곡 음량 = music_db + 곡별 db
func music_target_db(track: String) -> float:
	return float(_cfg().get("music_db", -6.0)) + float(track_cfg(track).get("db", 0.0))


func _process(_delta: float) -> void:
	_check_music_loop()


## 반복 이음: 끝 페이드(loop_end) 전에 다른 플레이어로 loop_start부터 틀고 엇갈려 줄였다 키움.
## 곡 끝의 무음·처음의 조용한 도입부가 반복마다 들리지 않게 (loop_end가 없으면 파일 끝에서 그냥 반복)
func _check_music_loop() -> void:
	if music_name == "":
		return
	var t: Dictionary = track_cfg(music_name)
	var end: float = float(t.get("loop_end", 0.0))
	var cur: AudioStreamPlayer = _music_players[_music_on]
	if end <= 0.0 or not cur.playing or cur.stream == null:
		return
	var fade: float = float(_cfg().get("music_loop_fade", 1.0))
	if cur.get_playback_position() < end - fade:
		return
	_music_on = 1 - _music_on
	var nxt: AudioStreamPlayer = _music_players[_music_on]
	nxt.stream = cur.stream
	nxt.volume_db = -40.0
	nxt.play(float(t.get("loop_start", 0.0)))
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(cur, "volume_db", -80.0, fade)
	tw.tween_property(nxt, "volume_db", music_target_db(music_name), fade)
	tw.chain().tween_callback(func() -> void:
		if _music_players[_music_on] != cur:
			cur.stop())
	music_loops += 1


func stop_music() -> void:
	music("")


## WAV는 가져오기 설정과 상관없이 끝까지 가면 처음부터 다시 (곡 길이 = 마디 단위라 이음매 없음)
static func _make_loop(st: AudioStream) -> void:
	if st is AudioStreamWAV:
		var w: AudioStreamWAV = st
		if w.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * float(w.mix_rate))
	elif st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	elif st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
