extends Node
## 튜토리얼 녹화: config/tutorial_video.json의 parts를 차례로 실제 게임 장면으로 띄우고 ops대로 입력을 흉내 내 녹화.
## 2026-12-09: 조작 안내 뒤에 '탑의 재미' 소개(세계·보스·등급 연출·전직·합성·강화·카드 뽑기·탑 꼭대기)를 이어 붙임.
## 자막·키 안내는 녹화하지 않음 (재생할 때 지금 언어·키 설정으로 겹쳐 그림, scripts/ui/tutorial_video.gd).
## 실행 (game 폴더에서, 창 모드):
##   godot --path . --resolution 640x360 --fixed-fps 30 --write-movie assets/video/tutorial.ogv res://tools/record_tutorial.tscn
##   -- --part=3 : 그 부분만 (확인용, 녹화 파일 없이 띄워 보기)   --trace : 위치 출력
##
## part 종류
##   clean_ui: true면 층 이름 배너·안내 글을 숨김, "hint"면 안내 글만
##   floor (기본): floor·roster·level·grade·advance{직업: 갈래}·enh·boss·max_floor·clean_ui·cast(파티가 돌아가며 스킬)·profile(시험 프로필)
##   lobby       : setup(프로필 준비 이름) 뒤 로비를 띄우고 ops의 call·press로 화면을 누름 (손가락 표시가 따라감)
## ops (시각은 그 part 안에서 초)
##   hold·tap·spawn·ult·hurt·auto : 조작 안내용 (예전과 같음)
##   mobs{n,hp}  : 그 층 몬스터 목록에서 n마리   ult_all : 파티 전원 필살기 게이지 가득
##   draw{grades}·flip{card} : 카드 보상 화면 (엎어 둔 카드) · 카드 뒤집기
##   call{method,args} : 로비 함수   press{key,index} : 번역 키 글자가 쓰인 버튼을 누름 (손가락이 먼저 감)

const CONFIG: String = "res://config/tutorial_video.json"
const FLOOR_SCENE: String = "res://scenes/stages/floor.tscn"
const LOBBY_SCENE: String = "res://scenes/ui/lobby.tscn"

var _cfg: Dictionary
var _parts: Array = []
var _part_i: int = -1
var _part: Dictionary
var _part_start: float = 0.0
var _scene: Node
var _stage: FloorStage
var _lobby: Control
var _ops: Array = []
var _releases: Array = []   # [끝나는 시각, 동작]
var _frame: int = 0
var _only: int = -1
var _cast_t: float = 0.0
var _cast_i: int = 0
var _pointer: Polygon2D
var _layer: CanvasLayer


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/tutorial/")   # 진짜 저장에 손대지 않음
	SaveManager.account = {}
	GameState.profile = {}
	_cfg = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	_parts = Array(_cfg["parts"])
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			_only = int(a.trim_prefix("--part="))
	_layer = CanvasLayer.new()
	_layer.layer = 50
	add_child(_layer)
	_pointer = Polygon2D.new()   # 로비에서 누를 곳을 가리키는 손가락 (화살표 모양)
	_pointer.polygon = PackedVector2Array([Vector2(0, 0), Vector2(0, 14), Vector2(4, 10), Vector2(7, 16), Vector2(9, 15), Vector2(6, 9), Vector2(11, 9)])
	_pointer.color = Color(1, 1, 1)
	_pointer.visible = false
	var outline: Line2D = Line2D.new()
	outline.points = _pointer.polygon
	outline.closed = true
	outline.width = 1.0
	outline.default_color = Color(0, 0, 0)
	_pointer.add_child(outline)
	_layer.add_child(_pointer)
	_next_part(0.0)


func _process(delta: float) -> void:
	_frame += 1
	var t: float = float(_frame) / float(_cfg["fps"])
	var local: float = t - _part_start
	if local >= float(_part["length"]):
		if _only >= 0 or _part_i >= _parts.size() - 1:
			get_tree().quit()
			return
		_next_part(t)
		local = 0.0
	for r: Array in _releases.duplicate():
		if t >= float(r[0]):
			Input.action_release(String(r[1]))
			_releases.erase(r)
	while not _ops.is_empty() and local >= float(_ops[0]["at"]):
		_run(_ops.pop_front(), t)
	if _stage != null:
		Achievements.take_pending()   # 시험 프로필 업적 알림이 화면을 가리지 않게
		var clean: Variant = _part.get("clean_ui", false)
		if clean is bool and clean:
			_stage._hud._banner_time = 0.0
			_stage._hud._banner.modulate.a = 0.0
		if (clean is bool and clean) or str(clean) == "hint":   # "hint": 층 이름 배너는 두고 안내 글만 숨김
			_stage._hud._hint_time = 0.0
			_stage._hud._hint.modulate.a = 0.0
		if bool(_part.get("cast", false)):
			_cast(delta)
	if _frame % 15 == 0 and OS.get_cmdline_user_args().has("--trace") and _stage != null:
		print("part=%d t=%.1f x=%.0f enemies=%d" % [_part_i, local, _stage.leader.position.x, _stage.enemies().size()])


## 다음 부분: 앞 장면을 지우고 새 장면을 띄움
func _next_part(t: float) -> void:
	for r: Array in _releases:
		Input.action_release(String(r[1]))
	_releases.clear()
	_part_i = _only if _only >= 0 and _part_i < 0 else _part_i + 1
	_part = _parts[_part_i]
	_part_start = t
	_ops = Array(_part.get("ops", [])).duplicate()
	_ops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["at"]) < float(b["at"]))
	_cast_t = 0.3
	_cast_i = 0
	_pointer.visible = false
	if _scene != null:
		_scene.free()
	_stage = null
	_lobby = null
	Engine.time_scale = 1.0
	get_tree().paused = false
	if String(_part.get("type", "floor")) == "lobby":
		_open_lobby()
	else:
		_open_floor()


func _open_floor() -> void:
	var p: Dictionary = _part
	DataDB.get_tuning()["floors"]["max_floor"] = int(p.get("max_floor", 40))   # 41층 이후 맛보기는 이 녹화 안에서만
	GameState.profile = {}
	if bool(p.get("profile", false)):   # 카드 뽑기처럼 보유 목록이 필요한 장면
		GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
		GameState.set_flag("starter_pack", "done")
	GameState.current_floor = int(p["floor"])
	_stage = (load(FLOOR_SCENE) as PackedScene).instantiate() as FloorStage
	_stage.floor_override = int(p["floor"])
	_stage.auto_waves = false
	_stage.roster_override = Array(p["roster"])
	_stage.fallback_level_override = int(p.get("level", 10))
	_stage.fallback_grade_override = String(p.get("grade", ""))
	_stage.fallback_enh = int(p.get("enh", 0))
	_stage.advance_override = Dictionary(p.get("advance", {}))
	_scene = _stage
	add_child(_stage)
	_stage._hints = []   # 게임 안 안내 문구는 끄고 재생 화면 자막으로
	_stage.incoming_damage_mult = float(p.get("incoming_damage_mult", 0.3))
	if bool(p.get("boss", false)) and _stage.plan.has("boss_id"):
		_stage._start_boss()
		_stage.boss.max_hp *= 40
		_stage.boss.hp = roundi(_stage.boss.max_hp * float(p.get("boss_hp", 0.9)))
		_stage._hud._banner_time = 0.0
		_stage._hud._hint_time = 0.0


func _open_lobby() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var prof: Dictionary = GameState.profile
	prof["gold"] = 80000
	prof["highest"] = 30
	GameState.set_flag("starter_pack", "done")   # 초보팩 창이 화면을 가리지 않게
	match String(_part.get("setup", "")):
		"advance":
			var f: Dictionary = Collection.char_by_uid(int(prof["roster"][0]))
			f["grade"] = "S"
			f["level"] = 20
			prof["tutorial_target"] = int(f["uid"])
		"fusion":
			var target: Dictionary = Collection.add_char("paladin", "B")
			prof["tutorial_target"] = int(target["uid"])
			for i: int in int(_part.get("copies", 6)):
				Collection.add_char("paladin", "B")
		"enhance":
			var w: Dictionary = Collection.add_item("longsword", "A")
			w["enh"] = int(_part.get("enh", 3))
			prof["tutorial_target"] = int(w["uid"])
			Consumables.add(Consumables.STONE, 10)
			Consumables.add(Consumables.BLESSED, 2)
			Consumables.add(Consumables.PROTECT, 2)
			seed(int(_part.get("seed", 7)))   # 강화 결과가 녹화마다 같게
	_lobby = (load(LOBBY_SCENE) as PackedScene).instantiate() as Control
	_scene = _lobby
	add_child(_lobby)


func _run(op: Dictionary, t: float) -> void:
	match String(op["op"]):
		"hold":
			Input.action_press(String(op["action"]))
			_releases.append([t + float(op["for"]), String(op["action"])])
		"tap":
			Input.action_press(String(op["action"]))
			_releases.append([t + 2.0 / float(_cfg["fps"]), String(op["action"])])
		"spawn":
			var leader: Player = _stage.leader
			var pos: Vector2 = leader.position + Vector2(float(op["dx"]), float(op["dy"]))
			pos.y = clampf(pos.y, _stage.band.x + 4.0, _stage.band.y - 4.0)
			var cam_x: float = _stage._camera.position.x   # 화면 밖에 나오지 않게
			var half: float = FloorStage.VIEW_W / 2.0 - 40.0
			pos.x = clampf(pos.x, cam_x - half, cam_x + half)
			_stage.spawn_monster_at(pos, int(op["hp"]), String(op.get("id", "1")))
		"mobs":
			var pool: Array = Array(_stage.plan.get("pool", []))
			for i: int in int(op.get("n", 4)):
				var id: String = String(pool[i % pool.size()]) if not pool.is_empty() else "1"
				var pos2: Vector2 = _stage.leader.position + Vector2(float(op.get("dx", 90)) + i * 26, -18 + (i % 3) * 16)
				pos2.y = clampf(pos2.y, _stage.band.x + 4.0, _stage.band.y - 4.0)
				_stage.spawn_monster_at(pos2, int(op.get("hp", 999999)), id)
		"ult":
			_stage.leader.ult = 100.0
		"ult_all":
			for m: Player in _stage.party:
				m.ult = 100.0
		"hurt":
			_stage.leader.hp = int(float(_stage.leader.max_hp) * float(op["ratio"]))
		"auto":
			_stage.auto_battle = true
			_stage._hud.set_run_state(false, true)
		"draw":
			var cards: Array = []
			var ids: Array = Array(op.get("ids", ["elf", "paladin", "dwarf"]))
			for g: String in Array(op["grades"]):
				cards.append({"type": "character", "id": ids[cards.size() % ids.size()], "grade": g, "count": 1})
			_stage._card_screen.show_cards(cards, 1, {"first": true}, "", true)
		"flip":   # 고른 카드만 뒤집어 보여 주고 화면은 그대로 둠 (실제 고르기는 0.9초 뒤 넘어가 버림)
			var btn: Button = _stage._card_screen._buttons[int(op.get("card", 1))]
			UiKit.flip_card(btn)
			AudioBus.sfx("card_pick")
		"call":
			var args: Array = []
			for a: Variant in Array(op.get("args", [])):
				args.append(GameState.profile.get("tutorial_target", 0) if a is String and a == "$target" else a)
			_lobby.callv(String(op["method"]), args)
		"point":
			var b: Button = _find_button(_lobby, tr(String(op["key"])), int(op.get("index", 0)))
			if b != null:
				_move_pointer(b)
		"press":
			var b2: Button = _find_button(_lobby, tr(String(op["key"])), int(op.get("index", 0)))
			if b2 == null:
				push_warning("[Tutorial] 버튼 없음: %s" % op["key"])
				return
			_move_pointer(b2)
			b2.pressed.emit()


func _move_pointer(b: Button) -> void:
	var to: Vector2 = b.get_global_rect().get_center() + Vector2(2, 2)
	if not _pointer.visible:
		_pointer.position = to + Vector2(30, 40)
		_pointer.visible = true
	var tw: Tween = create_tween()
	tw.tween_property(_pointer, "position", to, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_pointer, "scale", Vector2(0.8, 0.8), 0.06)
	tw.tween_property(_pointer, "scale", Vector2.ONE, 0.08)


func _find_button(root: Node, text: String, index: int) -> Button:
	var found: Array = []
	_collect_buttons(root, text.split("%")[0].strip_edges(), found)
	return found[index] if index < found.size() else null


func _collect_buttons(n: Node, text: String, out: Array) -> void:
	if n is Button and (n as Button).visible and text in (n as Button).text:
		out.append(n)
	for c: Node in n.get_children():
		_collect_buttons(c, text, out)


## 파티가 돌아가며 스킬 1~4, 사이사이 필살기 (tools/store_shots.gd와 같은 방식)
func _cast(delta: float) -> void:
	_cast_t -= delta
	if _cast_t > 0.0:
		return
	_cast_t = float(_part.get("cast_gap", 0.55))
	var m: Player = _stage.party[_cast_i % _stage.party.size()]
	var slots: Array = ["skill_1", "skill_2", "skill_3", "skill_4"]
	var ult_every: int = int(_part.get("ult_every", 0))
	var slot: String = "ultimate" if ult_every > 0 and _cast_i % ult_every == ult_every - 1 else slots[(_cast_i / _stage.party.size()) % slots.size()]
	_cast_i += 1
	m.mp = float(m.max_mp)
	for k: String in m.cooldowns:
		m.cooldowns[k] = 0.0
	if slot == "ultimate":
		m.ult = 100.0
	if not m.try_skill(slot):
		m.try_skill("skill_1")
