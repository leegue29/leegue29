extends Node
## 이펙트 그림 점검 (2026-12-29): 필살기 18개·공용 종류·투사체가 그림과 짝지어졌는지,
## 보스 공격 예고는 도형 그대로인지, 그림이 바뀌어도 풀에서 다시 쓸 때 앞 설정이 남지 않는지.

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[FxSheetCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	var cfg: Dictionary = DataDB.get_tuning()["fx_sheets"]
	# 필살기: 기본 6 + 전직 12
	var ults: Array = []
	for table: String in ["skills", "advance_skills"]:
		for row: Dictionary in DataDB.get_table(table):
			if String(row.get("slot", "")) == "ultimate":
				ults.append(String(row["id"]))
	var none: Array = ults.filter(func(id: String) -> bool: return Skills.sheet_cfg(id).is_empty())
	_ok(ults.size() >= 18 and none.is_empty(), "필살기 %d개에 전용 그림 (없는 것 %s)" % [ults.size(), str(none)])
	var lost: Array = cfg["skills"].keys().filter(func(id: String) -> bool: return not ults.has(id))
	_ok(lost.is_empty(), "설정에만 있는 스킬 없음 %s" % str(lost))
	_ok(Skills.sheet_cfg("no_such_skill").is_empty(), "그림 없는 스킬은 예전 연출")
	# 공용 종류
	var fx: SkillFx = SkillFx.new()
	add_child(fx)
	var bad: Array = []
	for k: String in cfg["kinds"]:
		fx.setup({"kind": k, "life": 0.3, "color": Color.RED, "points": PackedVector2Array([Vector2.ZERO, Vector2(-60, 10)])})
		if fx._pic.is_empty() or fx.tex == null or fx.life < float(cfg["kinds"][k].get("min_life", 0.0)):
			bad.append(k)
		if (fx.material != null) != bool(cfg["kinds"][k].get("tint", true)):
			bad.append(k + ":tint")
		await get_tree().process_frame
	_ok(bad.is_empty(), "공용 종류 %d개가 그림으로 나옴 %s" % [cfg["kinds"].size(), str(bad)])
	# 보스 예고는 판정 범위라 그대로
	for k: String in ["telegraph", "tele_rect"]:
		fx.setup({"kind": k, "life": 0.8, "color": Color.RED})
		_ok(fx._pic.is_empty() and fx.material == null and fx.life == 0.8, "%s는 도형·시간 그대로, 앞 그림 설정이 안 남음" % k)
	fx.setup({"kind": "ring", "life": 5.0})
	_ok(fx._pic.is_empty() and fx.life == 5.0, "오래 뜨는 표시 고리는 도형")
	# 투사체: 폭탄은 불꽃 색으로 터지고, 색 있는 검기만 물들임
	var p: Projectile = Projectile.new()
	add_child(p)
	p.setup({"shape": "bomb", "color": Color(0.2, 0.2, 0.25)})
	_ok(p._blast_color().v > 0.9 and p.material == null, "폭탄은 불꽃 색으로 터짐")
	p.setup({"shape": "crescent", "color": Color.RED, "radius": 12.0})
	_ok(p.material != null and p.radius == 12.0, "붉은 검기는 속성 색, 맞는 범위 그대로")
	p.setup({"shape": "arrow"})
	_ok(p.material == null, "화살로 다시 쓰면 물들이기 꺼짐")
	SkillFx.clear_sheets()
	_ok(SkillFx._sheets.is_empty(), "층을 나가면 그림 비움")
	fx.queue_free()
	p.queue_free()
	print("[FxSheetCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
