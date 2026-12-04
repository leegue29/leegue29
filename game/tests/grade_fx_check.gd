extends Node
## 등급 필드 효과 (기획서 2-2, scripts/player/grade_fx.gd) 점검.
## C 없음 · B/A 발밑 원 · S/SS/SSS 오라 · SS 불꽃 · SSS 입자, 설정 밝기 0이면 숨김, 전투 중 노드를 새로 만들지 않음.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/grade_fx_check.tscn

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[GradeFxCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.profile = {}
	var cfg: Dictionary = DataDB.get_tuning()["grade_fx"]
	_ok(GameSettings.items().has("grade_fx") and int(GameSettings.get_value("grade_fx")) == 10, "설정 grade_fx 기본 10")
	_ok(tr("SET_GRADE_FX") != "SET_GRADE_FX", "번역 SET_GRADE_FX = %s" % tr("SET_GRADE_FX"))
	for g: String in Grades.ORDER:
		var stage: FloorStage = _make_stage(g)
		var p: Player = stage.leader
		var fx: GradeFx = p.grade_fx
		var ring: bool = cfg["ring"].has(g)
		var aura: bool = cfg["aura"].has(g)
		_ok(fx != null and fx.grade == g and fx.has_effect() == (g != "C"), "%s: 효과 %s" % [g, "있음" if fx.has_effect() else "없음"])
		_ok(fx.get_index() < p.body.get_index(), "%s: 효과가 캐릭터 그림 아래에 그려짐" % g)
		_ok((p.body.get_node_or_null("GradeAura") != null) == aura, "%s: 오라 %s" % [g, "있음" if aura else "없음"])
		_ok(not ring or fx._ring["rx"] > 0, "%s: 발밑 원 %s" % [g, "있음" if ring else "없음"])
		var before: int = _count(stage)
		for i: int in 30:
			await get_tree().process_frame
		_ok(_count(stage) == before, "%s: 30프레임 동안 노드 수 그대로 (%d)" % [g, before])
		if aura:
			var a: AnimatedSprite2D = p.body.get_node("GradeAura")
			var s: AnimatedSprite2D = p._sprite
			_ok(a.animation == s.animation and a.frame == s.frame and a.flip_h == s.flip_h and a.get_index() < s.get_index(),
					"%s: 오라가 그림과 같은 동작·프레임·방향, 그림 뒤 (%s/%s %d/%d %d<%d)" % [g, a.animation, s.animation, a.frame, s.frame, a.get_index(), s.get_index()])
		GameSettings.set_value("grade_fx", 0)
		await get_tree().process_frame
		_ok(not fx.visible and (not aura or not p.body.get_node("GradeAura").visible), "%s: 밝기 0이면 숨김" % g)
		GameSettings.set_value("grade_fx", 10)
		await get_tree().process_frame
		_ok(fx.visible == (g != "C"), "%s: 밝기 10이면 다시 보임" % g)
		stage.free()
	SaveManager.account = {}
	SaveManager.device = {}
	print("[GradeFxCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _make_stage(g: String) -> FloorStage:
	GameState.current_floor = 2
	var stage: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	stage.floor_override = 2
	stage.auto_waves = false
	stage.fallback_grade_override = g
	stage.roster_override = ["fighter"]
	add_child(stage)
	return stage


func _count(n: Node) -> int:
	var c: int = 1
	for ch: Node in n.get_children():
		c += _count(ch)
	return c
