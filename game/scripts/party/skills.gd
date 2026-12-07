class_name Skills
extends RefCounted
## 스킬 실행 (기획서 1-6). 계수·MP·쿨타임·속성은 data/skills.csv, 모양(범위·속도 등)은 tuning의 skills.
## cast()는 시전자가 묶여 있는 시간(초)을 돌려준다.


## 스킬 연출을 시전자 등급에 맞춰 꺼냄 (2026-11-30): 선 굵기 + A부터 등급 색 잔상 고리, S부터 불꽃 파편, SSS 금빛 반짝이.
## 범위를 알려 주는 예고·구슬·잔상 선은 크기를 바꾸지 않음 (판정 범위와 달라 보이지 않게). 수치는 tuning skill_grade_fx
static func fx(m: Player, params: Dictionary) -> void:
	var stage: FloorStage = m.stage
	var g: Dictionary = DataDB.get_tuning().get("skill_grade_fx", {}).get(m.grade, {})
	if g.is_empty() or GameSettings.get_value("grade_fx") == 0:
		stage.spawn_fx(params)
		return
	var kind: String = String(params.get("kind", "ring"))
	params["width"] = float(g.get("width", 1.0))
	stage.spawn_fx(params)
	if not kind in ["ring", "slash", "impact", "burst", "pillar", "cross"]:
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


static func cfg(skill_id: String) -> Dictionary:
	return DataDB.get_tuning()["skills"].get(skill_id, {})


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


static func cast(m: Player, row: Dictionary) -> float:
	var stage: FloorStage = m.stage
	var id: String = row["id"]
	var c: Dictionary = cfg(id)
	var ph: Dictionary = per_hit(row, c)
	ph["coef"] = float(ph["coef"]) * m.skill_coef_mult(row.get("slot", ""))   # 하위 캐릭터 70%, 등급 보너스
	var element: String = row.get("element", "physical")
	if element == "lightning|ice":
		m.elemental_toggle = not m.elemental_toggle
		element = "ice" if m.elemental_toggle else "lightning"
	var base: Dictionary = {
		"coef": ph["coef"], "element": element, "stagger": 50,
		"knockback": 50.0 * m.facing, "hitstop": 0.05, "shake": 1.5, "skill": id,
	}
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
			fx(m, {"kind": "bolt", "pos": Vector2.ZERO, "points": pts, "color": color, "life": 0.3})
			return 0.35
		"screen":
			for i: int in hits:
				stage.schedule(0.15 + i * interval, func() -> void:
					for t: Node2D in stage.enemies_on_screen():
						stage.deal_hit(m, t, base)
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
				fx(m, {"kind": "ring", "pos": a.position, "radius": 24.0, "color": color, "life": 0.5})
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
					a.heal(roundi(a.max_hp * float(c["ratio"])))
					fx(m, {"kind": "ring", "pos": a.position, "radius": 20.0, "color": color, "life": 0.5})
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
	for i: int in hits:
		stage.schedule(i * interval if c.has("interval") else 0.0, func() -> void:
			if m.is_dead:
				return
			var vel: Vector2 = Vector2(speed * m.facing, 0)
			if c.has("spread_deg") and hits > 1:
				var ang: float = deg_to_rad(float(c["spread_deg"])) * (float(i) / float(hits - 1) - 0.5)
				vel = Vector2(cos(ang) * speed * m.facing, sin(ang) * speed * 0.5)
			if c.get("lob", false):
				var land: Vector2 = m.position + Vector2((40.0 + randf() * float(c.get("spread", 60))) * m.facing, randf_range(-20, 20))
				vel = (land - m.position) / life
			stage.spawn_projectile({"shooter": m, "hit": base, "pos": m.position + Vector2(10 * m.facing, 0),
					"velocity": vel, "radius": float(c.get("radius", 10)), "life": life,
					"pierce": c.get("pierce", false), "explode": float(c.get("explode", 0)),
					"lob": c.get("lob", false), "shape": c.get("shape", "orb"), "color": color}))
