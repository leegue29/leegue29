class_name Skills
extends RefCounted
## 스킬 실행 (기획서 1-6). 계수·MP·쿨타임·속성은 data/skills.csv, 모양(범위·속도 등)은 tuning의 skills.
## cast()는 시전자가 묶여 있는 시간(초)을 돌려준다.


## 스킬 연출을 시전자 등급에 맞춰 꺼냄 (2026-11-30): 선 굵기 + A부터 등급 색 잔상 고리, S부터 불꽃 파편, SSS 금빛 반짝이.
## 범위를 알려 주는 예고·구슬·잔상 선은 크기를 바꾸지 않음 (판정 범위와 달라 보이지 않게). 수치는 tuning skill_grade_fx
static func fx(m: Player, params: Dictionary) -> void:
	var stage: FloorStage = m.stage
	if String(params.get("kind", "")) == "none":   # 연속 그림이 대신 나오는 필살기
		return
	var g: Dictionary = DataDB.get_tuning().get("skill_grade_fx", {}).get(m.grade, {})
	if g.is_empty() or GameSettings.get_value("grade_fx") == 0:
		stage.spawn_fx(params)
		return
	var kind: String = String(params.get("kind", "ring"))
	params["width"] = float(g.get("width", 1.0))
	stage.spawn_fx(params)
	if not kind in ["ring", "slash", "impact", "burst", "pillar", "cross", "aura"]:
		return
	var gc: Color = Color.html(String(g["color"])) if g.has("color") else Grades.color(m.grade)
	var r: float = float(params.get("radius", 30.0))
	var life: float = float(params.get("life", 0.3))
	if float(g.get("echo", 0.0)) > 0.0:
		var e: Dictionary = params.duplicate()
		e["kind"] = "ring" if kind != "slash" else "slash"
		e["radius"] = r * 1.15
		e["color"] = gc
		e["life"] = life * 1.4
		e["width"] = float(g.get("width", 1.0)) * float(g["echo"])
		stage.spawn_fx(e)
	if int(g.get("sparks", 0)) > 0:
		stage.spawn_fx({"kind": "spark", "pos": params.get("pos", m.position), "radius": maxf(r, 24.0), "color": gc,
				"life": life * 1.6, "count": int(g["sparks"]), "follow": params.get("follow", null)})
	if int(g.get("glitter", 0)) > 0:
		stage.spawn_fx({"kind": "glitter", "pos": params.get("pos", m.position), "radius": maxf(r, 30.0),
				"color": Color.html(String(g.get("glitter_color", "#FFEC96"))), "life": life * 2.5, "count": int(g["glitter"])})


static var _adv_cfg_cache: Dictionary = {}


## 스킬 모양 (tuning skills). 전직 스킬은 기존 스킬 모양에 tuning advance.skills[id]를 덮어씀 (전직기획 4장)
static func cfg(skill_id: String) -> Dictionary:
	var t: Dictionary = DataDB.get_tuning()
	if t["skills"].has(skill_id):
		return t["skills"][skill_id]
	if _adv_cfg_cache.has(skill_id):
		return _adv_cfg_cache[skill_id]
	var over: Dictionary = t.get("advance", {}).get("skills", {}).get(skill_id, {})
	var from: String = String(over.get("from", ""))
	if not over.has("from"):
		for row: Dictionary in DataDB.get_table("advance_skills"):
			if row["id"] == skill_id:
				from = String(row.get("base_skill", ""))
				break
	var out: Dictionary = (t["skills"].get(from, {}) as Dictionary).duplicate(true)
	for k: String in over:
		if k != "from" and not k.begins_with("_"):
			out[k] = over[k]
	_adv_cfg_cache[skill_id] = out
	return out


static func _color(c: Dictionary, default: Color = Color.WHITE) -> Color:
	return Color.html(c["color"]) if c.has("color") else default


## 1타 계수와 타수. 표에 "× N회"가 있으면 그대로, 없고 tuning에 hits가 있으면 총 계수를 나눔
static func per_hit(row: Dictionary, c: Dictionary) -> Dictionary:
	var parsed: Dictionary = Combat.parse_skill_coef(row.get("effect", ""))
	var hits: int = int(parsed["hits"])
	var coef: float = float(parsed["coef"])
	if hits == 1 and c.has("hits"):
		hits = int(c["hits"])
		coef = coef / float(hits)
	return {"coef": coef, "hits": hits}


## 스킬을 쓰고 시전자가 묶여 있는 시간(초)을 돌려줌. 모양별 타격 뒤에 전직 스킬 덧붙임 효과(파티 버프 등)
static func cast(m: Player, row: Dictionary) -> float:
	var c: Dictionary = cfg(row["id"])
	var pic: Dictionary = sheet_cfg(String(row["id"]))
	if not pic.is_empty():   # 전용 연속 그림이 있으면 도형 연출은 끔
		c = c.duplicate()
		c["fx"] = "none"
	var ph: Dictionary = per_hit(row, c)
	ph["coef"] = float(ph["coef"]) * m.skill_coef_mult(row.get("slot", ""))
	var element: String = row.get("element", "physical")
	if element == "lightning|ice":
		m.elemental_toggle = not m.elemental_toggle
		element = "ice" if m.elemental_toggle else "lightning"
	ph["coef"] = float(ph["coef"]) * m.elem_chain_mult(element)   # 원소 지배
	var t: float = _cast_body(m, row, c, ph, element)
	_cast_extras(m, row, c, ph, element)
	if pic.is_empty():
		adv_fx(m, String(row["id"]))
	else:
		_sheet_fx(m, pic)
	return t


## 필살기 전용 연속 그림 설정 (tuning fx_sheets.skills[스킬 id]). 그림 파일이 없으면 빈 칸 → 예전 도형 연출
static func sheet_cfg(skill_id: String) -> Dictionary:
	var e: Dictionary = DataDB.get_tuning().get("fx_sheets", {}).get("skills", {}).get(skill_id, {})
	return e if not e.is_empty() and SkillFx.sheet_texture(String(e["sheet"])) != null else {}


## 이 파티원이 쓸 그림을 층 시작 때 미리 불러 둠 (전투 중 끊김 방지)
static func preload_sheets(m: Player) -> void:
	for slot: String in m.skills:
		var id: String = String((m.skills[slot] as Dictionary).get("id", ""))
		if not sheet_cfg(id).is_empty():
			continue
		for e: Dictionary in DataDB.get_tuning().get("advance", {}).get("skill_fx", {}).get(id, []):
			SkillFx.kind_cfg(String(e.get("kind", "")))


## at·dx·dy는 adv_fx와 같음. w = 게임 칸으로 잰 그림 폭
static func _sheet_fx(m: Player, e: Dictionary) -> void:
	var stage: FloorStage = m.stage
	if stage == null:
		return
	var off: Vector2 = Vector2(float(e.get("dx", 0.0)) * m.facing, float(e.get("dy", 0.0)))
	var pos: Vector2 = (stage.screen_center() if String(e.get("at", "self")) == "screen" else m.position) + off
	stage.spawn_fx({"kind": "sheet", "sheet": String(e["sheet"]), "pos": pos, "radius": float(e.get("w", 320.0)) * 0.5,
			"life": float(e.get("life", 1.0)), "facing": m.facing, "ground": float(e.get("ground", 0.82))})


## 전직 갈래 연출 (2026-12-08, 전직기획 5-1 표): tuning advance.skill_fx[스킬 id] = 이펙트 목록.
## 각 항목: kind(SkillFx 종류), at(self = 시전자 발밑 / front = 앞으로 dx / screen = 화면 가운데), dx·dy, radius, color,
## life, delay(초), count, solid, follow(true면 시전자를 따라다님). 판정과는 상관없는 그림만.
static func adv_fx(m: Player, skill_id: String) -> void:
	var list: Array = DataDB.get_tuning().get("advance", {}).get("skill_fx", {}).get(skill_id, [])
	if list.is_empty() or m.stage == null:
		return
	var stage: FloorStage = m.stage
	for e: Dictionary in list:
		var spawn: Callable = func() -> void:
			if m.is_dead:
				return
			var at: String = String(e.get("at", "self"))
			var off: Vector2 = Vector2(float(e.get("dx", 0.0)) * m.facing, float(e.get("dy", 0.0)))
			var pos: Vector2 = (stage.screen_center() if at == "screen" else m.position) + off
			var p: Dictionary = {"kind": String(e.get("kind", "ring")), "pos": pos, "radius": float(e.get("radius", 30.0)),
					"color": Color.html(String(e.get("color", "ffffff"))), "life": float(e.get("life", 0.4)),
					"facing": m.facing, "count": int(e.get("count", 0)), "solid": bool(e.get("solid", false))}
			if bool(e.get("follow", false)):
				p["follow"] = m
				p["follow_offset"] = off
			stage.spawn_fx(p)
		var delay: float = float(e.get("delay", 0.0))
		if delay > 0.0:
			stage.schedule(delay, spawn)
		else:
			spawn.call()


static func _cast_body(m: Player, row: Dictionary, c: Dictionary, ph: Dictionary, element: String) -> float:
	var stage: FloorStage = m.stage
	var id: String = row["id"]
	var base: Dictionary = {
		"coef": ph["coef"], "element": element, "stagger": 50,
		"knockback": 50.0 * m.facing, "hitstop": 0.05, "shake": 1.5, "skill": id,
	}
	for k: String in ["crit_bonus", "part_mult", "extra_status", "boss_status", "shield_break", "boss_slow", "part_break", "execute_undead"]:   # 전직 스킬 타격 값
		if c.has(k):
			base[k] = c[k]
	if c.has("status"):
		base["status"] = c["status"]
	if c.has("statuses"):
		base["status"] = c["statuses"].get(element, [])
	if c.get("launch", false):
		base["knockdown"] = true
		base["launch"] = true
	if c.get("sure_crit", false):
		base["crit"] = true
	if c.has("bonus_vs"):
		base["bonus_vs"] = c["bonus_vs"]
		base["bonus"] = float(c.get("bonus", 1.5))
	var color: Color = _color(c)
	var hits: int = int(ph["hits"])
	var interval: float = float(c.get("interval", 0.1))

	match String(c.get("kind", "")):
		"melee":
			for i: int in hits:
				stage.schedule(i * interval, func() -> void:
					if m.is_dead:
						return
					if c.has("step"):
						m.position.x += float(c["step"]) * m.facing
					var targets: Array = stage.enemies_in_front(m, float(c.get("range", 50)))
					for t: Node2D in targets:
						stage.deal_hit(m, t, base)
						if c.has("pull"):
							t.position.x = move_toward(t.position.x, m.position.x + 26.0 * m.facing, float(c["pull"]))
					if c.has("steal_chance") and not targets.is_empty() and randf() < float(c["steal_chance"]):
						fx(m, {"kind": "burst", "pos": targets[0].position, "radius": 14.0, "color": Color(1, 0.85, 0.3), "life": 0.4})
						print("[Skills] 플런더: 강탈 성공 (보상 시스템은 6단계)")
					fx(m, {"kind": "slash", "pos": m.position + Vector2(18 * m.facing, 0), "radius": float(c.get("range", 50)) * 0.6, "color": color, "facing": m.facing, "life": 0.18}))
			return hits * interval + 0.2
		"circle":
			for i: int in hits:
				stage.schedule(i * interval, func() -> void:
					if m.is_dead:
						return
					var hit: Dictionary = base.duplicate()
					hit["knockback"] = 0.0
					if i == hits - 1 and c.has("final_stagger"):   # 사신의 춤: 마지막 타 보스 경직
						hit["stagger"] = float(c["final_stagger"])
					for t: Node2D in stage.enemies_in_circle(m.position, float(c["radius"])):
						if c.get("no_damage", false):
							t.status.apply(c["status"][0], int(c["status"][1]))
						else:
							stage.deal_hit(m, t, hit)
					fx(m, {"kind": c.get("fx", "ring"), "pos": m.position, "radius": float(c["radius"]), "color": color, "facing": m.facing, "life": 0.25}))
			return hits * interval + 0.25
		"dash":
			var dist: float = float(c["distance"])
			var time: float = float(c["time"])
			m.skill_velocity = Vector2(dist / time * m.facing, 0)
			var already: Array = []
			var steps: int = 6
			for i: int in steps:
				stage.schedule(time * float(i + 1) / steps, func() -> void:
					for t: Node2D in stage.enemies_in_front(m, 30.0, true):
						if not already.has(t):
							already.append(t)
							stage.deal_hit(m, t, base)
					fx(m, {"kind": "trail", "pos": m.position, "points": PackedVector2Array([Vector2(-30 * m.facing, -30), Vector2(0, -30)]), "color": color, "life": 0.2}))
			stage.schedule(time, func() -> void: m.skill_velocity = Vector2.ZERO)
			return time + 0.15
		"target_area":
			var center: Vector2 = m.position + Vector2(float(c.get("offset", 50)) * m.facing, 0)
			if c.has("aim"):   # 2026-12-06: aim px 안 가장 가까운 적 자리에 (중·원거리에서도 닿게)
				var aimed: Node2D = stage.nearest_enemy(m.position, float(c["aim"]))
				if aimed != null:
					center = aimed.position
			var delay: float = float(c.get("delay", 0.0))
			if c.get("telegraph", false):
				fx(m, {"kind": "telegraph", "pos": center, "radius": float(c["radius"]), "color": color, "life": delay})
			for i: int in hits:
				stage.schedule(delay + i * interval, func() -> void:
					for t: Node2D in stage.enemies_in_circle(center, float(c["radius"])):
						stage.deal_hit(m, t, base)
						if c.has("mark") and t is Monster and not (t as Monster).is_dead:   # 팔라딘 심판의 낙인
							(t as Monster).mark(float(c["mark"]["taken_mult"]), float(c["mark"]["duration"]))
							fx(m, {"kind": "ring", "pos": t.position, "follow": t, "radius": 18.0, "color": color, "life": float(c["mark"]["duration"])})
					fx(m, {"kind": c.get("fx", "ring"), "pos": center, "radius": float(c["radius"]), "color": color, "life": 0.35})
					stage.add_shake(3.0))
			return 0.45
		"projectile":
			_cast_projectiles(m, stage, c, base, hits, interval, color)
			return 0.3 + (hits - 1) * interval
		"chain":
			var first: Node2D = stage.nearest_enemy(m.position, float(c["range"]))
			if first == null:
				return 0.3
			var chain: Array = [first]
			while chain.size() < int(c["max_targets"]):
				var next: Node2D = null
				var best: float = float(c["jump"])
				for t: Node2D in stage.enemies():
					if chain.has(t):
						continue
					var d: float = t.position.distance_to(chain[-1].position)
					if d < best:
						best = d
						next = t
				if next == null:
					break
				chain.append(next)
			var pts: PackedVector2Array = [m.position + Vector2(0, -40)]
			for t: Node2D in chain:
				stage.deal_hit(m, t, base)
				pts.append(t.position + Vector2(randf_range(-4, 4), -30))
			if c.has("cdr_per_hit"):   # 가속 연쇄: 맞힌 적 수만큼 아군 쿨타임 감소
				for a: Player in stage.allies():
					for slot: String in a.cooldowns:
						a.cooldowns[slot] = maxf(0.0, float(a.cooldowns[slot]) - float(c["cdr_per_hit"]) * chain.size())
			fx(m, {"kind": "bolt", "pos": Vector2.ZERO, "points": pts, "color": color, "life": 0.3})
			return 0.35
		"screen":
			for i: int in hits:
				var hit_i: Dictionary = base.duplicate()
				if c.has("status_cycle"):   # 원소 붕괴: 불·얼음·번개 차례
					hit_i["status"] = c["status_cycle"][i % (c["status_cycle"] as Array).size()]
				if i == hits - 1 and c.has("final_stagger"):   # 사신의 춤: 마지막 타 경직
					hit_i["stagger"] = float(c["final_stagger"])
				stage.schedule(0.15 + i * interval, func() -> void:
					for t: Node2D in stage.enemies_on_screen():
						stage.deal_hit(m, t, hit_i)
						fx(m, {"kind": c.get("fx", "ring") if c.get("fx", "") != "bolt" else "bolt", "pos": t.position if c.get("fx", "") != "bolt" else Vector2.ZERO,
								"points": PackedVector2Array([t.position + Vector2(8, -200), t.position + Vector2(-4, -60), t.position + Vector2(2, -20)]),
								"radius": 40.0, "color": color, "life": 0.3})
					if c.get("fx", "") == "cross":
						fx(m, {"kind": "cross", "pos": stage.screen_center(), "radius": 120.0, "color": color, "life": 0.4})
					stage.add_shake(4.0))
			return 0.3 + hits * interval
		"buff":
			var targets: Array = [m] if c.get("self_only", false) else stage.allies()
			for a: Player in targets:
				a.add_buff(id, float(c["duration"]), c)
				fx(m, {"kind": "aura", "pos": a.position, "follow": a, "radius": 24.0, "color": color, "life": 0.5})
			if c.has("cleanse_every"):
				var every: float = float(c["cleanse_every"])
				for k: int in int(float(c["duration"]) / every):
					stage.schedule(every * (k + 1), func() -> void:
						for a: Player in stage.allies():
							if a.has_buff(id):
								a.status.cleanse_one())
			return 0.4
		"heal":
			for a: Player in stage.allies():
				if a.position.distance_to(m.position) <= float(c["radius"]):
					a.heal(roundi(a.max_hp * float(c["ratio"]) * m.heal_mult()))
					if c.get("cleanse_all", false):   # 축복의 빛: 상태이상 모두 정화
						a.status.clear_all()
					fx(m, {"kind": "aura", "pos": a.position, "follow": a, "radius": 20.0, "color": color, "life": 0.5})
			return 0.4
		"counter":
			m.counter = {"until": m.clock + float(c["window"]), "coef": ph["coef"], "element": element,
					"stun": c.get("stun", false), "skill": id}
			fx(m, {"kind": "ring", "pos": m.position, "radius": 22.0, "color": color, "life": float(c["window"]), "follow": m})
			if c.has("taunt"):   # 팔라딘 도발 (2026-12-06): 주변 적·보스가 팔라딘만 노림
				for t: Node2D in stage.enemies_in_circle(m.position, float(c.get("taunt_radius", 160))):
					(t as Monster).taunt(m, float(c["taunt"]))
				fx(m, {"kind": "ring", "pos": m.position, "radius": float(c.get("taunt_radius", 160)) * 0.5, "color": Color(1, 0.5, 0.3), "life": 0.4})
			return float(c["window"])
		"teleport":
			var target: Node2D = stage.nearest_enemy(m.position, float(c["range"]))
			if target == null:
				return 0.2
			var from: Vector2 = m.position
			m.position = Vector2(target.position.x - float(c["behind"]) * target.facing, target.position.y)
			m.set_facing(signi(roundi(target.position.x - m.position.x)))
			fx(m, {"kind": "trail", "pos": Vector2.ZERO, "points": PackedVector2Array([from + Vector2(0, -30), m.position + Vector2(0, -30)]), "color": color, "life": 0.25})
			stage.deal_hit(m, target, base)
			return 0.3
		"summon":
			var duration: float = float(c["duration"])
			fx(m, {"kind": "orb", "pos": m.position, "follow": m, "follow_offset": Vector2(-14 * m.facing, 0), "color": color, "life": duration})
			for k: int in int(duration / float(c["interval"])):
				stage.schedule(float(c["interval"]) * (k + 1), func() -> void:
					if m.is_dead:
						return
					var t: Node2D = stage.nearest_enemy(m.position, float(c["range"]))
					if t == null:
						return
					var dir: Vector2 = (t.position - m.position).normalized()
					stage.spawn_projectile({"shooter": m, "hit": base, "pos": m.position + Vector2(-14 * m.facing, 0),
							"velocity": dir * float(c["speed"]), "radius": 8.0, "life": 1.0, "shape": "orb", "color": color}))
			return 0.4
	push_warning("[Skills] 모양이 정해지지 않은 스킬: %s" % id)
	return 0.2


static func _cast_projectiles(m: Player, stage: FloorStage, c: Dictionary, base: Dictionary,
		hits: int, interval: float, color: Color) -> void:
	var speed: float = float(c["speed"])
	var life: float = float(c["life"])
	var windup: float = float(c.get("windup", 0.0))   # 관통 저격: 조준한 뒤 쏨
	for i: int in hits:
		stage.schedule(windup + (i * interval if c.has("interval") else 0.0), func() -> void:
			if m.is_dead:
				return
			var vel: Vector2 = Vector2(speed * m.facing, 0)
			if c.has("spread_deg") and hits > 1:
				var ang: float = deg_to_rad(float(c["spread_deg"])) * (float(i) / float(hits - 1) - 0.5)
				vel = Vector2(cos(ang) * speed * m.facing, sin(ang) * speed * 0.5)
			if c.get("lob", false):
				var land: Vector2 = m.position + Vector2((40.0 + randf() * float(c.get("spread", 60))) * m.facing, randf_range(-20, 20))
				if c.get("line", false):   # 융단 폭격: 앞쪽 일직선으로 차례로
					land = m.position + Vector2((40.0 + float(c.get("line_step", 22)) * i) * m.facing, 0)
				vel = (land - m.position) / life
			stage.spawn_projectile({"shooter": m, "hit": base, "pos": m.position + Vector2(10 * m.facing, 0),
					"velocity": vel, "radius": float(c.get("radius", 10)), "life": life,
					"pierce": c.get("pierce", false), "explode": float(c.get("explode", 0)) * m.blast_mult(),
					"lob": c.get("lob", false), "shape": c.get("shape", "orb"), "color": color}))


## 전직 스킬 덧붙임 효과 (tuning advance.skills): 검기·마무리 회오리, 도발, 파티 버프·회복·필살기·보호막·피격 무효, 은신
static func _cast_extras(m: Player, row: Dictionary, c: Dictionary, ph: Dictionary, element: String) -> void:
	var stage: FloorStage = m.stage
	var id: String = row["id"]
	var color: Color = _color(c)
	var hit: Dictionary = {"coef": ph["coef"], "element": element, "stagger": 40, "knockback": 40.0 * m.facing,
			"hitstop": 0.04, "shake": 1.0, "skill": id}
	if c.has("wave"):   # 초승 검기: 끌어모은 뒤 검기가 날아감
		var w: Dictionary = c["wave"]
		var wh: Dictionary = hit.duplicate()
		wh["coef"] = float(ph["coef"]) * float(w.get("coef_ratio", 1.0))
		stage.schedule(0.12, func() -> void:
			if m.is_dead:
				return
			stage.spawn_projectile({"shooter": m, "hit": wh, "pos": m.position + Vector2(16 * m.facing, 0),
					"velocity": Vector2(float(w["speed"]) * m.facing, 0), "radius": float(w.get("radius", 10)),
					"life": float(w["life"]), "pierce": true, "shape": String(w.get("shape", "crescent")), "color": color}))
	if c.has("finisher"):   # 폭풍 검무: 마지막 회오리
		var f: Dictionary = c["finisher"]
		var fh: Dictionary = hit.duplicate()
		fh["coef"] = float(f["coef"]) * m.skill_coef_mult(row.get("slot", ""))
		fh["knockback"] = 0.0
		var delay: float = int(ph["hits"]) * float(c.get("interval", 0.1)) + 0.05
		stage.schedule(delay, func() -> void:
			if m.is_dead:
				return
			for t: Node2D in stage.enemies_in_circle(m.position, float(f["radius"])):
				stage.deal_hit(m, t, fh)
			fx(m, {"kind": "ring", "pos": m.position, "radius": float(f["radius"]), "color": color, "life": 0.3}))
	if c.has("taunt") and String(c.get("kind", "")) != "counter":   # 전장의 함성: 주변 적 도발
		for t: Node2D in stage.enemies_in_circle(m.position, float(c.get("taunt_radius", 160))):
			(t as Monster).taunt(m, float(c["taunt"]))
	if c.has("party_buff"):   # 돌격 명령
		var pb: Dictionary = c["party_buff"]
		for a: Player in stage.allies():
			a.add_buff(String(pb.get("id", id + "_party")), float(pb["duration"]), pb)
	if c.has("party_heal"):   # 군기의 창·시간 역행
		for a: Player in stage.allies():
			a.heal(roundi(a.max_hp * float(c["party_heal"]) * m.heal_mult()))
	if c.has("party_ult"):   # 시간 역행: 필살기 게이지
		for a: Player in stage.allies():
			a.ult = minf(100.0, a.ult + float(c["party_ult"]))
	if c.has("party_shield"):   # 성역의 장벽
		var sh: Dictionary = c["party_shield"]
		for a: Player in stage.allies():
			if a.position.distance_to(m.position) <= float(sh.get("radius", 160)):
				a.add_shield(roundi(a.max_hp * float(sh["ratio"]) * m.heal_mult()), float(sh["duration"]))
				fx(m, {"kind": "aura", "pos": a.position, "follow": a, "radius": 20.0, "color": color, "life": 0.6})
	if c.has("party_negate"):   # 성역: 파티원 각자 피격 1회 무효
		for a: Player in stage.allies():
			a.set_negate(float(c["party_negate"]))
	if c.has("invuln"):   # 그림자 은신
		m.set_invulnerable(float(c["invuln"]))
	if c.has("next_hit_mult"):
		m.set_next_hit(float(c["next_hit_mult"]))
