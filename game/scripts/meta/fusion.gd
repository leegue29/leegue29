class_name Fusion
extends RefCounted
## 합성 (기획서 2-3, 2-4, 2-6).
## 합성치 증가 = 대상 등급별 비율(tuning fusion_rate: C 10% … SSS 1%) × 0.5^(등급 차이) × 대상 관계 배율.
## 100%가 되면 다음 등급 (넘친 만큼은 버려짐). 합성치는 화면에 숫자로 안 보이고 막대로만 (2026-11-27).
## 관계 배율: 캐릭터는 data/sub_character_fusion.csv, 장비는 같은 종류 1 / 같은 칸 다른 종류 0.5.
## 비용: 대상의 지금 등급의 합성 1회 금화 (하위 캐릭터를 재료로 쓰면 절반).
## SSS·신화 다음은 각성 ★1~★5 (기획서 8-4, 어려움만): 별도 한 단계로 쳐서 같은 계산, 100%가 되면 별 +1.
## 경험치팩: 등급은 그대로, 레벨·강화만 올림.


## 캐릭터 재료 관계 → data/sub_character_fusion.csv의 material 값
static func _char_relation(target: Dictionary, material: Dictionary) -> String:
	var t_sub: bool = Collection.is_sub(target["id"])
	var m_sub: bool = Collection.is_sub(material["id"])
	if t_sub:
		if not m_sub:
			return "class_to_sub"
		return "same_sub" if target["id"] == material["id"] else "other_sub"
	if m_sub:
		return "same_class_sub" if Collection.class_of(material["id"]) == target["id"] else "other_class_sub"
	return "same_class" if target["id"] == material["id"] else "other_class"


static func _rate(relation: String) -> float:
	var text: String = DataDB.get_row("sub_character_fusion", "material", relation).get("rate", "")
	return DataDB.parse_amount(text, 0.0) / 100.0 if text.contains("%") else 0.0


## 더 못 올리는 이유 ("" = 더 올릴 수 있음): SSS인데 각성이 닫혔거나 별이 최대
static func cap_reason(target: Dictionary) -> String:
	if not Grades.is_max(target["grade"]):
		return ""
	if not Grades.awakening_open():
		return "FUSION_MAX"
	return "FUSION_MAX_STARS" if int(target.get("stars", 0)) >= Grades.max_stars() else ""


## 재료 1개가 채우는 기본 비율: 대상의 지금 등급 (SSS면 각성 별 올리기)
static func grade_rate(target: Dictionary) -> float:
	return float(DataDB.get_tuning()["fusion_rate"].get(String(target["grade"]), 0.01))


## 미리 보기: {ok, gain(0~1), cost, reason}
static func preview(target: Dictionary, material: Dictionary, is_char: bool) -> Dictionary:
	if int(target["uid"]) == int(material["uid"]):
		return {"ok": false, "gain": 0.0, "cost": 0, "reason": "FUSION_SAME"}
	var awaken: bool = Grades.is_max(target["grade"])
	if cap_reason(target) != "":
		return {"ok": false, "gain": 0.0, "cost": 0, "reason": cap_reason(target)}
	var relation_mult: float = 1.0
	var half_cost: bool = false
	if is_char:
		var rel: String = _char_relation(target, material)
		relation_mult = _rate(rel)
		half_cost = Collection.is_sub(material["id"])
		if relation_mult <= 0.0:
			return {"ok": false, "gain": 0.0, "cost": 0, "reason": "FUSION_NOT_ALLOWED"}
	else:
		if Collection.item_slot(target["kind"]) != Collection.item_slot(material["kind"]):
			return {"ok": false, "gain": 0.0, "cost": 0, "reason": "FUSION_SLOT"}
		var same: bool = target["kind"] == material["kind"] and target.get("element", "") == material.get("element", "") 				and target.get("set", "") == material.get("set", "")
		relation_mult = 1.0 if same else 0.5
	# 대상보다 높은 등급 재료는 같은 등급으로 계산 (각성 별도 한 단계)
	var diff: int = maxi(0, Grades.rank(target) - Grades.rank(material))
	var gain: float = grade_rate(target) * pow(0.5, diff) * relation_mult
	var cost: int = Grades.awaken_cost(int(target.get("stars", 0))) if awaken else Grades.fusion_cost(target["grade"])
	if half_cost:
		cost = cost / 2
	return {"ok": true, "gain": gain, "cost": cost, "reason": ""}


## 합성 실행. 돌려줌: {ok, grade_up, star_up, reason}
static func apply(target: Dictionary, material: Dictionary, is_char: bool) -> Dictionary:
	var pv: Dictionary = preview(target, material, is_char)
	if not pv["ok"]:
		return {"ok": false, "grade_up": false, "star_up": false, "reason": pv["reason"]}
	var p: Dictionary = GameState.profile
	if int(p["gold"]) < int(pv["cost"]):
		return {"ok": false, "grade_up": false, "star_up": false, "reason": "FUSION_NO_GOLD"}
	p["gold"] = int(p["gold"]) - int(pv["cost"])
	if is_char:
		var adv: String = Advance.after_fusion(target, material)   # 전직은 합성해도 남음 (재료 갈래가 넘어올 수 있음)
		if adv != "":
			target["advance"] = adv
		Collection.remove_char(int(material["uid"]))
	else:
		Collection.remove_item(int(material["uid"]))
	target["fusion"] = float(target["fusion"]) + float(pv["gain"])
	var up: bool = false
	var star_up: bool = false
	if float(target["fusion"]) >= 0.999:
		if Grades.is_max(target["grade"]):
			target["stars"] = int(target.get("stars", 0)) + 1
			star_up = true
		else:
			target["grade"] = Grades.from_step(Grades.step(target["grade"]) + 1)
			if not is_char:
				EquipOptions.fill(target)   # 등급이 오르면 모자란 추가 옵션·고유 효과를 붙임
		target["fusion"] = 0.0
		up = true
	Achievements.on_fusion(target, is_char, star_up)
	return {"ok": true, "grade_up": up, "star_up": star_up, "reason": ""}


## 잘못 넣으면 아까운 재료: 출진 명단에 있음 · 누가 끼고 있음 · 신화 세트 · 강화한 장비(강화는 넘어가지 않음) · 대상보다 높은 등급
## (로비에서 두 번 눌러야 씀, 자동 합성은 안 씀)
static func is_precious(target: Dictionary, mat: Dictionary, is_char: bool) -> bool:
	if not is_char:
		if int(mat.get("owner", 0)) != 0 or String(mat.get("set", "")) != "" or int(mat.get("enh", 0)) > 0:
			return true
	elif GameState.profile["roster"].has(int(mat["uid"])) or Advance.is_advanced(mat):
		return true   # 출진 중 · 전직한 캐릭터 (금화를 낸 갈래)
	return Grades.rank(mat) > Grades.rank(target)


## 같은 종류 재료인지 (캐릭터: 같은 id, 장비: 같은 종류·속성·세트) — 자동 합성·남은 장수 힌트의 기준
static func is_same_kind(target: Dictionary, mat: Dictionary, is_char: bool) -> bool:
	if is_char:
		return target["id"] == mat["id"]
	return target["kind"] == mat["kind"] and target.get("element", "") == mat.get("element", "") 			and target.get("set", "") == mat.get("set", "")


## 다음 단계(등급 또는 각성 별)까지 같은 종류·같은 등급 재료가 몇 장 더 필요한지 (0 = 더 못 올림)
static func same_needed(target: Dictionary, is_char: bool) -> int:
	if cap_reason(target) != "":
		return 0
	var rel: float = 1.0
	if is_char:
		rel = _rate("same_sub" if Collection.is_sub(target["id"]) else "same_class")
	var gain: float = grade_rate(target) * rel
	if gain <= 0.0:
		return 0
	return maxi(1, ceili((0.999 - float(target["fusion"])) / gain - 0.0001))


## 자동 합성 계획: 같은 종류이고 대상 이하 등급인, 아끼지 않는 재료를 효율 좋은 순으로
## 다음 단계에 닿거나 금화가 모자랄 때까지. 돌려줌: {uids: [재료 uid], cost: 금화 합}
static func auto_plan(target: Dictionary, is_char: bool) -> Dictionary:
	var pool: Array = GameState.profile["chars"] if is_char else GameState.profile["items"]
	var cands: Array = []
	for m: Dictionary in pool:
		if int(m["uid"]) == int(target["uid"]) or not is_same_kind(target, m, is_char) or is_precious(target, m, is_char):
			continue
		var pv: Dictionary = preview(target, m, is_char)
		if pv["ok"]:
			cands.append({"uid": int(m["uid"]), "gain": float(pv["gain"]), "cost": int(pv["cost"])})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["gain"] > b["gain"] if not is_equal_approx(a["gain"], b["gain"]) else a["cost"] < b["cost"])
	var bar: float = float(target["fusion"])
	var gold: int = int(GameState.profile["gold"])
	var uids: Array[int] = []
	var cost: int = 0
	for c: Dictionary in cands:
		if bar >= 0.999 or cost + int(c["cost"]) > gold:
			break
		uids.append(int(c["uid"]))
		cost += int(c["cost"])
		bar += float(c["gain"])
	return {"uids": uids, "cost": cost}


## 자동 합성 실행. 돌려줌: {count, grade_up, star_up}
static func auto_apply(target: Dictionary, is_char: bool) -> Dictionary:
	var plan: Dictionary = auto_plan(target, is_char)
	var out: Dictionary = {"count": 0, "grade_up": false, "star_up": false}
	for uid: int in plan["uids"]:
		var mat: Dictionary = Collection.char_by_uid(uid) if is_char else Collection.item_by_uid(uid)
		var r: Dictionary = apply(target, mat, is_char)
		if not r["ok"]:
			break
		out["count"] = int(out["count"]) + 1
		if r["grade_up"]:
			out["grade_up"] = true
			out["star_up"] = bool(r["star_up"])
			break
	return out


## 경험치팩이 쓸모 있는지: 레벨·강화 상한이면 false (팩이 그냥 사라지지 않게, 2026-11-28 강화 점검)
static func can_use_pack(target: Dictionary, is_char: bool) -> bool:
	if is_char:
		return int(target["level"]) < Grades.level_cap(target["grade"])
	return int(target["enh"]) < Grades.enhance_cap(target["grade"])


## 경험치팩 쓰기: pack = "char_S" … "equip_L". 돌려줌: 오른 레벨·강화 단계 (-1이면 못 씀)
static func use_pack(target: Dictionary, is_char: bool, pack: String) -> int:
	var p: Dictionary = GameState.profile
	if int(p["packs"].get(pack, 0)) <= 0 or pack.begins_with("char") != is_char or not can_use_pack(target, is_char):
		return -1
	var size: String = pack.split("_")[1]
	var prog: Dictionary = DataDB.get_tuning()["progression"]
	p["packs"][pack] = int(p["packs"][pack]) - 1
	if is_char:
		return Collection.add_char_exp(target, pack_exp(pack))
	return Collection.add_item_exp(target, int(prog["equip_packs"][size]))


## 경험치팩 1개가 주는 경험치. 캐릭터 팩은 지금까지 깬 가장 높은 층의 첫 클리어 경험치에 비례
## (tuning progression.char_pack_floor_mult, 기획서 값 char_packs가 최소)
static func pack_exp(pack: String) -> int:
	var prog: Dictionary = DataDB.get_tuning()["progression"]
	var size: String = pack.split("_")[1]
	if not pack.begins_with("char"):
		return int(prog["equip_packs"][size])
	var top: int = maxi(1, int(GameState.profile.get("highest", 0)))
	var by_floor: int = roundi(float(prog["floor_exp"]) * top * GameState.exp_mult(top) * float(prog.get("char_pack_floor_mult", {}).get(size, 0)))
	return maxi(int(prog["char_packs"][size]), by_floor)


## 분해: 금화로 바꿈 (기획서 2-4)
static func dismantle(entry: Dictionary, is_char: bool) -> int:
	var gold: int = Grades.dismantle_gold(entry["grade"])
	GameState.profile["gold"] = int(GameState.profile["gold"]) + gold
	if is_char:
		Collection.remove_char(int(entry["uid"]))
	else:
		Collection.remove_item(int(entry["uid"]))
	return gold
