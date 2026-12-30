extends Node
## 스토어 스크린샷 촬영 (2026-12-01): 원하는 층·등급 파티로 스킬·필살기를 쓰게 하고 화면을 일정 간격으로 PNG로 저장.
## 게임 저장은 건드리지 않음 (test_saves). 창 모드로 실행해야 그림이 찍힘.
## 실행 (game 폴더에서):
##   godot --path . --resolution 640x360 --fixed-fps 60 res://tools/store_shots.tscn -- --mode=battle --floor=40 --grade=SSS --boss=1 --secs=14 --every=0.25 --out=C:/shots/f40
##   --lang=en : 화면 언어 (en, zh_CN)
##   --mode=draw : 같은 전투 뒤에 캐릭터 뽑기 화면(엎어 둔 카드 3장)을 띄움
##   --mode=fx : 같은 전투 뒤에 연출 시험 (리본·희귀 카드 빛·가장자리 번쩍임)
##   --mode=info --member=2 : 같은 전투 뒤에 직업 정보·장비 창(MemberInfo)을 띄움 (게임이 멈춰도 촬영은 계속)
## 트레일러 녹화용 (2026-12-05, tools/make_trailer.py가 --write-movie와 같이 부름):
##   --shots=0 : PNG를 저장하지 않음     --mute_music=1 : 게임 음악을 끔 (효과음만 녹화)
##   --mob_id=pool : 그 층에 나오는 몬스터들을 돌아가며 세움
##   --flip_at=5 : draw 모드에서 5초에 가운데 카드를 눌러 뒤집음
##   --draw_grades=A,SS,B : draw 모드 카드 3장의 등급을 정함 (직업은 차례로 elf, paladin, dwarf)

const ROSTER: Array = ["fighter", "paladin", "elf", "dwarf", "mage"]

var _args: Dictionary = {}
var _stage: FloorStage
var _time: float = 0.0
var _shot_timer: float = 0.0
var _cast_timer: float = 1.0
var _cast_i: int = 0
var _count: int = 0
var _drawn: bool = false
var _quiet: int = 0   # 번쩍임 없이 이어진 프레임 수 (화면 그림은 한두 프레임 늦게 나옴)


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.new_profile(int(_arg("diff", "1")) as GameState.Difficulty, "fighter")
	DirAccess.make_dir_recursive_absolute(_arg("out", "user://store_shots"))
	var f: int = int(_arg("floor", "40"))
	GameState.current_floor = f
	if _arg("lang", "") != "":
		TranslationServer.set_locale(_arg("lang", ""))   # 스토어 언어별 스크린샷 (en, zh_CN)
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = f
	_stage.auto_waves = false
	_stage.roster_override = ROSTER
	_stage.fallback_grade_override = _arg("grade", "SSS")
	_stage.fallback_level_override = int(_arg("level", "40"))
	add_child(_stage)
	_stage._hints = []
	_stage.incoming_damage_mult = 0.0
	if _arg("boss", "0") == "1" and _stage.plan.has("boss_id"):
		_stage._start_boss()
		_stage.boss.max_hp *= 40
		_stage.boss.hp = roundi(_stage.boss.max_hp * float(_arg("boss_hp", "0.72")))   # --boss_hp=0.66 이면 첫 타격에 2페이즈(드래곤 분노)
		_stage.boss.parts = []   # 부위 파괴 배너가 화면을 가리지 않게
		_stage._hud._banner_time = 0.0
		_stage._hud._hint_time = 0.0
	if _arg("mute_music", "0") == "1":
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	var pool: Array = Array(_stage.plan.get("pool", []))
	for i: int in int(_arg("mobs", "4")):
		var mob: String = _arg("mob_id", "1")
		if mob == "pool":
			mob = String(pool[i % pool.size()]) if not pool.is_empty() else "1"
		_stage.spawn_monster_at(_stage.leader.position + Vector2(80 + i * 24, -14 + i * 12), 999999, mob)


func _arg(k: String, d: String) -> String:
	return String(_args.get(k, d))


func _process(delta: float) -> void:
	Achievements.take_pending()   # 시험 프로필 업적 알림이 화면을 가리지 않게
	if _arg("clean_ui", "1") == "1":   # 층 이름 배너·부위 안내 글을 숨김 (스킬 이름·컷인은 그대로)
		_stage._hud._banner_time = 0.0
		_stage._hud._banner.modulate.a = 0.0
		_stage._hud._hint_time = 0.0
		_stage._hud._hint.modulate.a = 0.0
	if _arg("clean", "1") == "1":   # 빙결·화상 색이 적 그림을 덮지 않게 상태 이상을 지움
		for n: Node in _stage._actors.get_children():
			if n is Monster:
				(n as Monster).status.clear_all()
	_time += delta
	if _time > float(_arg("secs", "14")):
		get_tree().quit()
		return
	if _arg("mode", "battle") == "draw" and not _drawn and _time > float(_arg("draw_at", "3")):
		_drawn = true
		var f: int = int(_arg("floor", "20"))
		var draw: Array = _star_cards(f)
		if _arg("draw_grades", "") != "":
			draw = []
			var ids: Array = ["elf", "paladin", "dwarf"]
			for g: String in _arg("draw_grades", "").split(","):
				draw.append({"type": "character", "id": ids[draw.size() % ids.size()], "grade": g, "count": 1})
		_stage._card_screen.show_cards(draw, 1, {"first": true}, true)
	if _arg("mode", "battle") == "draw" and _drawn and _arg("flip_at", "") != "" and _time > float(_arg("flip_at", "")) and not has_meta("flipped"):
		set_meta("flipped", true)
		_stage._card_screen._on_card(1)
	if _arg("mode", "battle") == "fx" and not _drawn and _time > float(_arg("draw_at", "3")):
		_drawn = true   # UI 3단계 연출: 첫 클리어·레벨 업 리본, S·SS·SSS 카드 빛, 화면 가장자리 번쩍임
		var cards: Array = []
		for g: String in ["S", "SS", "SSS"]:
			cards.append({"type": "character", "id": "paladin", "grade": g, "count": 1})
		_stage._card_screen.show_cards(cards, 3, {"first": true, "exp": 100, "levels": {"x": 2}})
		for b: Button in _stage._card_screen._buttons:
			UiKit.flip_card(b)
		_stage._hud.edge_flash(Color(0.9, 0.08, 0.08), 1.0, 2.0)
	if _arg("mode", "battle") == "info" and not _drawn and _time > float(_arg("draw_at", "3")):
		_drawn = true
		process_mode = Node.PROCESS_MODE_ALWAYS   # 정보 창이 게임을 멈춰도 이 촬영 노드는 돌아감
		_stage.open_member_info(int(_arg("member", "0")))
	if not _drawn:
		_cast()
	_shot_timer -= delta
	_quiet = 0 if _flashing() else _quiet + 1
	if _shot_timer <= 0.0 and _time > 0.5 and _quiet >= 4 and _arg("shots", "1") == "1":
		_shot_timer = float(_arg("every", "0.25"))
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png(_arg("out", "user://store_shots").path_join("t%05.1f.png" % _time))
		_count += 1


## 파티가 돌아가며 스킬 1~4, 사이사이 필살기 (tools/showcase.gd와 같은 방식)
func _cast() -> void:
	_cast_timer -= get_process_delta_time()
	if _cast_timer > 0.0:
		return
	_cast_timer = float(_arg("cast_gap", "0.6"))
	var m: Player = _stage.party[_cast_i % _stage.party.size()]
	var slots: Array = ["skill_1", "skill_2", "skill_3", "skill_4"]
	var ult_every: int = int(_arg("ult_every", "7"))
	var slot: String = "ultimate" if _cast_i % ult_every == ult_every - 1 else slots[(_cast_i / _stage.party.size()) % slots.size()]
	m.mp = float(m.max_mp)
	for k: String in m.cooldowns:
		m.cooldowns[k] = 0.0
	if slot == "ultimate":
		m.ult = 100.0
	if not m.try_skill(slot):
		m.try_skill("skill_1")
	_cast_i += 1


## 맞아서 하얗게 번쩍이는 적이 있으면 찍지 않고 다음 프레임을 기다림
func _flashing() -> bool:
	for n: Node in _stage._actors.get_children():
		if n is Monster and n.visible and (n as Monster)._flash > 0.0:
			return true
	return _stage.boss != null and _stage.boss.visible and _stage.boss._flash > 0.0


## 특별 기계(직업 캐릭터)의 캡슐에서 카드 3장 (카드 뒤집기 촬영용)
func _star_cards(floor_num: int) -> Array:
	if GameState.has_profile():
		GameState.profile["highest"] = floor_num
	return Claw._star_cards().slice(0, 3)
