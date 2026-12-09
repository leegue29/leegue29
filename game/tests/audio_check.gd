extends Node
## 소리 점검: tuning audio 표의 효과음·음악 파일이 모두 열림, 음악은 반복, 효과음 칸 풀(새로 안 만듦)·간격 제한,
## 버스(SFX·Music) 연결, 층에 들어가면 전투 음악·보스전 음악, 맞히면 타격음.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/audio_check.tscn
## 소리는 헤드리스라 실제로 들리지 않음 — 재생 요청이 맞게 가는지만 봄.

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[AudioCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_files()
	_pool()
	_stage.call_deferred()


func _files() -> void:
	var cfg: Dictionary = DataDB.get_tuning()["audio"]
	var bad: Array = []
	for k: String in cfg["sfx"]:
		var st: Resource = load(String(cfg["sfx"][k]["file"])) if ResourceLoader.exists(String(cfg["sfx"][k]["file"])) else null
		if not st is AudioStream:
			bad.append(k)
	_ok(bad.is_empty(), "효과음 %d개 파일 모두 열림 %s" % [cfg["sfx"].size(), str(bad)])
	var loops: Array = []
	for k: String in cfg["music"]:
		var st: AudioStream = load(String(cfg["music"][k]))
		AudioBus._make_loop(st)
		var looped: bool = (st is AudioStreamMP3 and (st as AudioStreamMP3).loop) or 				(st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD)
		var ok: bool = looped and st.get_length() > 5.0
		loops.append("%s %.1f초%s" % [k, st.get_length(), "" if ok else " (반복 안 됨)"])
		if not ok:
			bad.append(k)
	_ok(bad.is_empty(), "음악 %s" % ", ".join(loops))
	# 게임 코드가 부르는 효과음 이름이 표에 다 있는지 (코드에서 AudioBus.sfx("...")·_sound("...")를 찾음)
	var used: Dictionary = {}
	var re: RegEx = RegEx.create_from_string("(?:AudioBus\\.sfx|_sound)\\(\"([a-z_]+)\"")
	var re2: RegEx = RegEx.create_from_string("AudioBus\\.sfx\\.bind\\(\"([a-z_]+)\"")
	for dir: String in ["res://scripts", "res://autoload"]:
		for f: String in _gd_files(dir):
			var text: String = FileAccess.get_file_as_string(f)
			for m: RegExMatch in re.search_all(text) + re2.search_all(text):
				used[m.get_string(1)] = true
	var missing: Array = []
	for k: String in used:
		if not cfg["sfx"].has(k):
			missing.append(k)
	_ok(missing.is_empty() and used.size() >= 20, "코드에서 부르는 효과음 %d개가 표에 있음 %s" % [used.size(), str(missing)])


func _gd_files(dir: String) -> Array:
	var out: Array = []
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


func _pool() -> void:
	var kids: int = AudioBus.get_child_count()
	var buses_ok: bool = true
	for c: Node in AudioBus.get_children():
		var p: AudioStreamPlayer = c as AudioStreamPlayer
		buses_ok = buses_ok and p != null and p.bus in ["SFX", "Music"] and AudioServer.get_bus_index(p.bus) >= 0
	_ok(buses_ok, "효과음·음악 칸이 SFX·Music 버스로 감")
	var before: int = AudioBus.played_count
	var first: bool = AudioBus.sfx("hit_heavy")
	var again: bool = AudioBus.sfx("hit_heavy")
	_ok(first and not again, "같은 소리를 곧바로 다시 부르면 건너뜀 (간격 제한)")
	_ok(not AudioBus.sfx("no_such_sound"), "표에 없는 소리는 울리지 않음")
	for k: String in DataDB.get_tuning()["audio"]["sfx"]:
		AudioBus._last_play.erase(k)
		AudioBus.sfx(k)
	_ok(AudioBus.get_child_count() == kids and AudioBus.played_count - before >= 25, "효과음 %d번 울려도 소리 칸 %d개 그대로 (풀)" % [AudioBus.played_count - before, kids])
	AudioBus.music("lobby")
	_ok(AudioBus.music_name == "lobby", "음악 → 로비")


## 음악 반복 지점·곡별 음량 (2026-12-09)
func _music_loop() -> void:
	var cfg: Dictionary = DataDB.get_tuning()["audio"]
	var fade: float = float(cfg.get("music_loop_fade", 1.0))
	for k: String in cfg["music"]:
		var t: Dictionary = AudioBus.track_cfg(k)
		var len_s: float = (load(String(cfg["music"][k])) as AudioStream).get_length()
		_ok(not t.is_empty() and float(t["loop_start"]) >= 0.0 and float(t["loop_start"]) < float(t["loop_end"]) - fade - 30.0
				and float(t["loop_end"]) <= len_s,
				"%s 반복 지점 %.1f~%.1f초 (곡 %.1f초)" % [k, float(t.get("loop_start", -1)), float(t.get("loop_end", -1)), len_s])
	var dbs: Array = ["lobby", "battle_s1", "battle_s2", "boss", "dragon"].map(func(k: String) -> float: return AudioBus.music_target_db(k))
	_ok(float(dbs[3]) < float(dbs[1]) and float(dbs[0]) > float(dbs[3]), "곡별 음량: 큰 보스 곡은 낮추고 조용한 로비 곡은 올림 %s" % str(dbs))
	# 반복 이음: 끝 페이드 직전으로 옮기면 다른 플레이어가 loop_start부터 이어 틂
	AudioBus.music("battle_s1")
	await get_tree().process_frame
	var t1: Dictionary = AudioBus.track_cfg("battle_s1")
	var cur: AudioStreamPlayer = AudioBus._music_players[AudioBus._music_on]
	cur.seek(float(t1["loop_end"]) - fade + 0.05)
	var loops: int = AudioBus.music_loops
	for i: int in 3:
		await get_tree().process_frame
	var nxt: AudioStreamPlayer = AudioBus._music_players[AudioBus._music_on]
	_ok(AudioBus.music_loops == loops + 1 and nxt != cur and nxt.playing and nxt.stream == cur.stream,
			"끝 페이드 전에 다른 플레이어로 이어 붙임 (이음 %d번)" % (AudioBus.music_loops - loops))
	_ok(absf(nxt.get_playback_position() - float(t1["loop_start"])) < 1.0,
			"이어 붙인 곳은 반복 시작점 %.1f초 근처 (%.2f초)" % [float(t1["loop_start"]), nxt.get_playback_position()])
	for i: int in 3:
		await get_tree().process_frame
	_ok(AudioBus.music_loops == loops + 1, "한 번만 이어 붙임")
	AudioBus.music("")


func _stage() -> void:
	await _music_loop()
	GameState.profile = {}
	GameState.current_floor = 20
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = 20
	st.auto_waves = false
	add_child(st)
	await get_tree().process_frame
	_ok(AudioBus.music_name == "battle_s1", "층에 들어가면 그 섹터 전투 음악 (섹터 1)")
	st._start_boss()
	_ok(AudioBus.music_name == "dragon", "20층 드래곤이 나오면 드래곤 음악")
	_ok(AudioBus.battle_track(2) == "battle_s2" and AudioBus.battle_track(5) == "battle", "섹터 2 전투 음악, 없는 섹터는 기본 전투 음악")
	var before: int = AudioBus.played_count
	AudioBus._last_play.clear()
	st.leader.controlled = true
	st.deal_hit(st.leader, st.boss, {"coef": 2.0, "crit": true})
	_ok(AudioBus.played_count > before, "리더가 보스를 치면 타격음")
	st.free()
	AudioBus.music("")
	_ok(AudioBus.music_name == "", "음악 끄기")
	print("[AudioCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
