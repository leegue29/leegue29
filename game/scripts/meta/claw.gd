class_name Claw
extends RefCounted
## 인형뽑기 (2026-12-28 사용자 요청): 층 카드·10층 캐릭터 카드·상점 랜덤 뽑기를 대신하는 뽑기 기계 규칙.
## 뽑기코인 1개 = 1번. 꽝은 없음 — 빗나가거나 놓치면 옆 캡슐이 대신 나옴.
## 기계 2종: normal(하위 캐릭터·장비·아이템·금화·경험치팩) / star(직업 캐릭터만, 10층 단위 첫 클리어 코인).
## 캡슐 겉에는 무엇인지만 그려져 있고 등급은 열 때 보임 (감정 돋보기를 쓰면 미리 보임).
## 코인 = profile.materials, 기계 안 캡슐 = profile.claw[기계] (껐다 켜도 그대로라 다시 뽑기 꼼수가 없음).
## 수치: tuning claw, 코인 값은 data/shop.csv, 도움 아이템은 data/consumables.csv (분류 claw)
##
## 캡슐 = {card: CardRewards 카드, x, y: 칸 안 위치(왼쪽 뒤가 0,0), z: 0 아래층·1 위층, seen: 등급이 보이는지}
## 두 층으로 쌓여 있어 위 캡슐에 눌린 것은 못 집음 — 코인으로 위를 걷어내야 함

const NORMAL: String = "normal"
const STAR: String = "star"
const COINS: Dictionary = {NORMAL: "claw_coin", STAR: "claw_coin_star"}
const GRIP: String = "claw_grip"
const MAGNET: String = "claw_magnet"
const HOURGLASS: String = "claw_hourglass"
const LENS: String = "claw_lens"
const STARDUST: String = "claw_stardust"
const TWIN: String = "claw_twin"
const SHAKE: String = "claw_shake"
const INSTANT: Array[String] = [LENS, SHAKE]   # 뽑기 전에 누르면 바로 쓰는 것 (나머지는 이번 뽑기에 같이 씀)


static func cfg() -> Dictionary:
	return DataDB.get_tuning()["claw"]


# ---------------------------------------------------------------- 코인

static func coins(kind: String) -> int:
	return Consumables.count(COINS[kind])


static func add_coins(kind: String, amount: int) -> void:
	Consumables.add(COINS[kind], amount)


static func total_coins() -> int:
	return coins(NORMAL) + coins(STAR)


## 층을 깬 보상 코인. 돌려줌: 결과 목록 [{type: coin, kind, amount}] (이미 더함)
static func grant_floor_coins(floor_num: int, plan_type: String, first: bool) -> Array:
	var n: int = int(cfg()["coins_first"]) if first else int(cfg()["coins_repeat"])
	if first and plan_type == "dragon":
		n = int(cfg()["coins_dragon_first"])
	var out: Array = []
	if n > 0:
		add_coins(NORMAL, n)
		out.append({"type": "coin", "kind": NORMAL, "amount": n})
	if CardRewards.has_char_draw(floor_num, first):
		add_coins(STAR, 1)
		out.append({"type": "coin", "kind": STAR, "amount": 1})
	return out


static func coin_text(e: Dictionary) -> String:
	return "%s ×%d" % [TranslationServer.translate("CLAW_COIN_" + String(e["kind"]).to_upper()), int(e["amount"])]


# ---------------------------------------------------------------- 기계 안 캡슐

static func _floor() -> int:
	return maxi(1, int(GameState.profile.get("highest", 1)))


static func capsules(kind: String) -> Array:
	if not GameState.profile.has("claw"):
		GameState.profile["claw"] = {}
	var m: Dictionary = GameState.profile["claw"]
	if not m.has(kind) or (m[kind] as Array).size() <= int(cfg()["refill_at"][kind]):
		fill(kind)
	return m[kind]


## 새 기계 (캡슐을 모두 새로 넣음)
static func fill(kind: String) -> void:
	if not GameState.profile.has("claw"):
		GameState.profile["claw"] = {}
	var cards: Array = _star_cards() if kind == STAR else _normal_cards()
	cards.shuffle()
	var low: int = ceili(float(cards.size()) * float(cfg()["bottom_share"]))
	var spots: Array[Vector2] = _spots(low)
	spots.append_array(_top_spots(spots, cards.size() - low))
	var out: Array = []
	for i: int in cards.size():
		out.append({"card": cards[i], "x": spots[i].x, "y": spots[i].y, "z": 0 if i < low else 1, "seen": false})
	GameState.profile["claw"][kind] = out
	if not GameState.profile.has("claw_odds"):
		GameState.profile["claw_odds"] = {}
	GameState.profile["claw_odds"][kind] = str(grade_odds(kind))   # 채울 때의 등급 확률 (바뀌면 새로 채움)


static func _normal_cards() -> Array:
	var f: int = _floor()
	var out: Array = []
	var counts: Dictionary = cfg()["capsules"]
	for type: String in counts:
		for i: int in int(counts[type]):
			if type == "item":
				out.append({"type": "item", "id": Consumables.pick_weighted("drop_weight"), "grade": "C", "count": 1})
			else:
				out.append(CardRewards._make(type, f, CardRewards.roll_grade("normal", CardRewards.sector_grade(f), CardRewards.card_max(f))))
	return out


## 직업 캐릭터 기계: 6직업이 star_each개씩 + 무작위 star_extra개. 등급은 마지막으로 깬 10층 단위 층의 캐릭터 뽑기 확률
static func _star_cards() -> Array:
	var f: int = star_floor()
	var ids: Array = []
	for i: int in int(cfg()["star_each"]):
		ids.append_array(Collection.class_ids())
	for i: int in int(cfg()["star_extra"]):
		ids.append(Collection.class_ids().pick_random())
	var out: Array = []
	for id: String in ids:
		out.append({"type": "character", "id": id, "grade": CardRewards.draw_grade(f), "count": 1, "draw": true})
	return out


static func star_floor() -> int:
	var every: int = maxi(1, int(DataDB.get_tuning()["char_draw"]["every"]))
	return maxi(1, _floor() / every) * every


static func field() -> Vector2:
	return Vector2(float(cfg()["field"][0]), float(cfg()["field"][1]))


static func radius() -> float:
	return float(cfg()["radius"])


## 서로 겹치지 않는 자리 n곳 (못 찾으면 가장 덜 겹치는 곳)
static func _spots(n: int) -> Array[Vector2]:
	var r: float = radius()
	var size: Vector2 = field()
	var out: Array[Vector2] = []
	for i: int in n:
		var best: Vector2 = size / 2.0
		var best_gap: float = -1.0
		for t: int in 60:
			var p: Vector2 = Vector2(randf_range(r, size.x - r), randf_range(r, size.y - r))
			var gap: float = INF
			for o: Vector2 in out:
				gap = minf(gap, p.distance_to(o))
			if gap > best_gap:
				best_gap = gap
				best = p
			if gap >= r * 2.0:
				break
		out.append(best)
	return out


## 위층 자리: 아래 캡슐 하나에 살짝 비껴 얹음 (위층끼리는 되도록 안 겹침)
static func _top_spots(low: Array[Vector2], n: int) -> Array[Vector2]:
	var r: float = radius()
	var out: Array[Vector2] = []
	for i: int in n:
		var best: Vector2 = field() / 2.0
		var best_gap: float = -1.0
		for t: int in 60:
			var p: Vector2 = low.pick_random() + Vector2.from_angle(randf() * TAU) * randf_range(0.7, 1.15) * r
			p = p.clamp(Vector2(r, r), field() - Vector2(r, r))
			var gap: float = INF
			for o: Vector2 in out:
				gap = minf(gap, p.distance_to(o))
			if gap > best_gap:
				best_gap = gap
				best = p
			if gap >= r * 2.0:
				break
		out.append(best)
	return out


## 이 캡슐을 누르고 있는 위 캡슐 번호들 (ignore = 이미 꺼낸 것으로 치는 번호)
static func covers(caps: Array, i: int, ignore: Array = []) -> Array:
	var out: Array = []
	var p: Vector2 = Vector2(float(caps[i]["x"]), float(caps[i]["y"]))
	for k: int in caps.size():
		if int(caps[k]["z"]) > int(caps[i]["z"]) and not ignore.has(k) \
				and p.distance_to(Vector2(float(caps[k]["x"]), float(caps[k]["y"]))) < radius() * float(cfg()["cover"]):
			out.append(k)
	return out


## 지금 집을 수 있는 캡슐들
static func exposed(kind: String) -> Array:
	var caps: Array = capsules(kind)
	return range(caps.size()).filter(func(i: int) -> bool: return covers(caps, i).is_empty()).map(func(i: int) -> Dictionary: return caps[i])


# ---------------------------------------------------------------- 뽑기

## 못 뽑는 이유 키 ("" = 뽑을 수 있음)
static func reason(kind: String) -> String:
	if coins(kind) <= 0:
		return "CLAW_NO_COIN"
	if Collection.inventory_full():
		return "SHOP_BAG_FULL"
	return ""


## 집게가 pos에 내려가면 잡을 캡슐 번호 (눌리지 않은 것 중 가장 가까운 것 — 꽝이 없음)
static func target_at(kind: String, pos: Vector2) -> int:
	return _nearest(capsules(kind), pos, [])


## gone: skip한 것을 이미 꺼낸 것으로 치고 그 밑도 봄 (쌍둥이 집게)
static func _nearest(caps: Array, pos: Vector2, skip: Array, gone: bool = false) -> int:
	var best: int = -1
	var best_d: float = INF
	for i: int in caps.size():
		var d: float = pos.distance_to(Vector2(float(caps[i]["x"]), float(caps[i]["y"])))
		if d < best_d and not skip.has(i) and covers(caps, i, skip if gone else []).is_empty():
			best_d = d
			best = i
	return best


## 겨눈 캡슐이 그대로 나올 확률 (0~1): 가운데에 가까울수록 높음. 빗나간 만큼은 옆 캡슐이 나올 확률
static func hold_chance(kind: String, pos: Vector2, helpers: Array) -> float:
	if helpers.has(GRIP):
		return 1.0
	var i: int = target_at(kind, pos)
	if i < 0:
		return 0.0
	var c: Dictionary = capsules(kind)[i]
	var d: float = pos.distance_to(Vector2(float(c["x"]), float(c["y"])))
	if helpers.has(MAGNET):
		d *= 1.0 - Consumables.value(MAGNET) / 100.0
	return clampf(1.0 - float(cfg()["slip_base"]) - float(cfg()["slip_edge"]) * clampf(d / radius(), 0.0, 1.0), 0.0, 1.0)


## 뽑기 1번: 코인·고른 도움 아이템을 쓰고, 캡슐을 꺼내 바로 받음 (화면은 뒤에 보여 주기만 함).
## 돌려줌: {error, target: 겨눈 캡슐, slipped, got: [캡슐...], star_up: [bool...], gold: 가방이 차서 바꾼 금화}
## roll은 시험용 (음수면 무작위)
static func pull(kind: String, pos: Vector2, helpers: Array, roll: float = -1.0) -> Dictionary:
	var err: String = reason(kind)
	if err != "":
		return {"error": err, "got": []}
	var used: Array = helpers.filter(func(h: String) -> bool: return not INSTANT.has(h) and Consumables.count(h) > 0)
	var caps: Array = capsules(kind)
	var chance: float = hold_chance(kind, pos, used)
	var target: int = target_at(kind, pos)
	add_coins(kind, -1)
	for h: String in used:
		Consumables.add(h, -1)
	var slipped: bool = (randf() if roll < 0.0 else roll) >= chance
	var picks: Array = [target]
	if slipped:   # 놓침: 가까운 캡슐 몇 개 중 하나가 대신
		var near: Array = [target]
		var others: Array = []
		for i: int in int(cfg()["slip_neighbors"]):
			var k: int = _nearest(caps, pos, near)
			if k >= 0:
				near.append(k)
				others.append(k)
		if not others.is_empty():
			picks = [others.pick_random()]
		else:
			slipped = false
	if used.has(TWIN):
		for i: int in int(Consumables.value(TWIN)):
			var first: Dictionary = caps[picks[0]]
			var k: int = _nearest(caps, Vector2(float(first["x"]), float(first["y"])), picks, true)
			if k >= 0:
				picks.append(k)
	var got: Array = []
	var star_up: Array = []
	var gold: int = 0
	var aimed: Dictionary = caps[target]
	for k: int in picks:
		var cap: Dictionary = caps[k]
		var up: bool = used.has(STARDUST) and _raise_grade(cap["card"], kind)
		got.append(cap)
		star_up.append(up)
		gold += CardRewards.grant(cap["card"])
	for cap: Dictionary in got:
		caps.erase(cap)
	return {"error": "", "target": aimed, "slipped": slipped, "got": got, "star_up": star_up, "gold": gold}


## 별가루: 확률로 등급 +1 (드래곤 카드 최고 등급까지)
static func _raise_grade(card: Dictionary, kind: String) -> bool:
	if not String(card["type"]) in ["character", "equip"]:
		return false
	var cap: String = CardRewards.dragon_max(star_floor() if kind == STAR else _floor())
	if Grades.step(card["grade"]) >= Grades.step(cap) or randf() * 100.0 >= Consumables.value(STARDUST):
		return false
	card["grade"] = Grades.from_step(Grades.step(card["grade"]) + 1)
	return true


## 바로 쓰는 도움 아이템 (감정 돋보기·캡슐 섞기). 돌려줌: 이유 키
static func use_instant(id: String, kind: String) -> String:
	if Consumables.count(id) <= 0:
		return "ITEM_NONE_LEFT"
	match id:
		LENS:
			var hidden: Array = capsules(kind).filter(func(c: Dictionary) -> bool: return not c["seen"])
			if hidden.is_empty():
				return "CLAW_ALREADY_SEEN"
			for c: Dictionary in hidden:
				c["seen"] = true
		SHAKE:
			fill(kind)
		_:
			return "ITEM_NOT_HUNT"
	Consumables.add(id, -1)
	return ""


## 자동 뽑기: 원하는 종류(character·equip·item·gold)를 겨누되 손으로 할 때보다 덜 정확함 (tuning auto_error)
static func auto_pull(kind: String, prefer: String) -> Dictionary:
	if reason(kind) != "":
		return {"error": reason(kind), "got": []}
	var caps: Array = capsules(kind)
	var open: Array = exposed(kind)
	var wanted: Array = open.filter(func(c: Dictionary) -> bool: return String(c["card"]["type"]) == prefer)
	if wanted.is_empty():   # 밑에 깔려 있으면 그 위를 걷어냄
		for i: int in caps.size():
			if String(caps[i]["card"]["type"]) == prefer:
				for k: int in covers(caps, i):
					wanted.append(caps[k])
	var c: Dictionary = (wanted if not wanted.is_empty() else open).pick_random()
	return pull(kind, blur(Vector2(float(c["x"]), float(c["y"]))), [])


static func blur(p: Vector2) -> Vector2:
	var e: float = float(cfg()["auto_error"])
	return (p + Vector2(randfn(0.0, e), randfn(0.0, e))).clamp(Vector2.ZERO, field())


## 지금 기계의 등급 확률 [{grade, rate}] (확률 보기 — 기획서 3-2)
static func grade_odds(kind: String) -> Array:
	var by: Dictionary = {}
	if kind == STAR:
		by = CardRewards.draw_grade_odds(star_floor())
	else:
		by = CardRewards.grade_odds("normal", CardRewards.sector_grade(_floor()), CardRewards.card_max(_floor()))
	var out: Array = []
	for g: String in Grades.ORDER:
		if float(by.get(g, 0.0)) > 0.0:
			out.append({"grade": g, "rate": float(by[g])})
	return out


## 새 층을 처음 깸: 등급 확률이 달라진 기계만 새로 채움 — 나머지는 걷어낸 자리가 그대로 남음 (금화·경험치팩 양은 지금 층에 맞춤)
static func on_floor_first_clear() -> void:
	var m: Dictionary = GameState.profile.get("claw", {})
	for kind: Variant in m.keys():
		var now: String = str(grade_odds(kind))
		if GameState.profile.get("claw_odds", {}).get(kind, now) != now:
			m.erase(kind)
			continue
		for c: Dictionary in m[kind]:
			if String(c["card"]["type"]) in ["gold", "char_pack", "equip_pack"]:
				c["card"] = CardRewards._make(String(c["card"]["type"]), _floor(), "C")


# ---------------------------------------------------------------- 저장 검사

## 모르는 캡슐이 하나라도 있으면 그 기계는 비워서 새로 채우게 함. 고친 곳 수
static func sanitize(data: Dictionary) -> int:
	var fixes: int = 0
	var m: Variant = data.get("claw", {})
	if not (m is Dictionary):
		data["claw"] = {}
		return 1
	for kind: Variant in (m as Dictionary).keys():
		var ok: bool = COINS.has(kind) and m[kind] is Array
		if ok:
			for c: Variant in m[kind]:
				ok = ok and c is Dictionary and c.get("card") is Dictionary and c.has("x") and c.has("y") and c.has("z") and c.has("seen") \
						and _card_ok(c["card"])
		if not ok:
			m.erase(kind)
			fixes += 1
	return fixes


static func _card_ok(card: Dictionary) -> bool:
	if not Grades.ORDER.has(String(card.get("grade", ""))) or not card.has("count"):
		return false
	match String(card.get("type", "")):
		"character":
			var id: String = String(card.get("id", ""))
			return Collection.class_ids().any(func(c: String) -> bool: return c == id or Collection.sub_of(c) == id)
		"equip":
			return Collection.item_kinds().has(String(card.get("kind", "")))
		"item":
			return Consumables.exists(String(card.get("id", "")))
		"gold":
			return card.has("amount")
		"char_pack", "equip_pack":
			return card.get("size", "") in ["S", "M", "L"]
	return false
