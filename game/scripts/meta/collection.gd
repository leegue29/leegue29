class_name Collection
extends RefCounted
## 보유 캐릭터·장비·경험치팩 다루기 (기획서 2장). 데이터는 GameState.profile 안에 있음.
##
## 캐릭터: {uid, id, grade, stars, level, exp, fusion}   id = fighter… 또는 하위 캐릭터 squire…
## 장비:   {uid, kind, grade, stars, enh, enh_exp, fusion, element, set, owner}   kind = longsword… / plate_armor… / ring
## stars = 각성 ★ (SSS 다음, 기획서 8-4), set = 신화 세트 id (jade…, 기획서 6-2). 옛 저장에는 없을 수 있어 .get으로 읽음
## opts = 추가 옵션 [{id, value}], unique = 고유 효과 id (EquipOptions, 기획서 2-1)
## 신화 세트 조각: profile.shards = {jade: n, …}
## 경험치팩: profile.packs = {char_S, char_M, char_L, equip_S, equip_M, equip_L}

const SLOTS: Array[String] = ["weapon", "armor", "ring"]


static func profile() -> Dictionary:
	return GameState.profile


static func tuning() -> Dictionary:
	return DataDB.get_tuning()


# ---------------------------------------------------------------- 캐릭터 종류

static func is_sub(id: String) -> bool:
	return tuning()["sub_characters"].has(id)


## 하위 캐릭터가 쓰는 스킬 칸 (기획서 2-5: 앞쪽 2개, 난이도별 덮어쓰기 tuning difficulty.sub_skills)
static func sub_skill_slots() -> Array:
	return tuning().get("difficulty", {}).get("sub_skills", {}).get(str(int(GameState.difficulty)), ["skill_1", "skill_2"])


## 그림 id: 전직했고 전직 그림이 있으면 전직 id(blademaster 등), 아니면 캐릭터 id (전직기획 5단계)
static func art_id(c: Dictionary) -> String:
	return art_for(String(c.get("id", "")), Advance.of(c))


static func art_for(char_id: String, advance_id: String) -> String:
	if advance_id != "" and ResourceLoader.exists("res://assets/characters/%s/base.png" % advance_id):
		return advance_id
	return char_id


static func class_of(id: String) -> String:
	return tuning()["sub_characters"].get(id, id)


static func sub_of(class_id: String) -> String:
	for sub: String in tuning()["sub_characters"]:
		if sub.begins_with("_"):
			continue
		if tuning()["sub_characters"][sub] == class_id:
			return sub
	return ""


static func class_ids() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in DataDB.get_table("class_base_stats"):
		out.append(row["class"])
	return out


## 하위 캐릭터 스탯·스킬 계수 비율 (data/character_types.csv '기본 스탯'·'스킬' 행의 % 숫자, 기본 70%)
static func sub_ratio(item: String) -> float:
	var text: String = DataDB.get_row("character_types", "item", item).get("sub_char", "")
	var re: RegEx = RegEx.create_from_string("([0-9]+)%")
	var m: RegExMatch = re.search(text)
	return float(m.get_string(1)) / 100.0 if m != null else 0.7


# ---------------------------------------------------------------- 장비 종류

static func item_slot(kind: String) -> String:
	if kind == "ring":
		return "ring"
	if tuning()["weapons"].has(kind):
		return "weapon"
	return "armor"


## 이 장비를 쓸 수 있는 직업 ("" = 모두)
static func item_class(kind: String) -> String:
	for key: String in ["class_weapon", "class_armor"]:
		for c: String in tuning()[key]:
			if tuning()[key][c] == kind:
				return c
	return ""


## 보상·상점 장비 종류: equip_roster_chance 확률로 출진 명단 직업 장비 (명단 캐릭터 빈 칸 먼저), 아니면 전체 무작위
static func reward_item_kind() -> String:
	var p: Dictionary = GameState.profile
	var roster: Array = p.get("roster", []) if not p.is_empty() else []
	if roster.is_empty() or randf() >= float(tuning()["cards"].get("equip_roster_chance", 0.0)):
		return item_kinds().pick_random()
	var empty: Array[String] = []
	var mine: Array[String] = ["ring"]
	for uid: Variant in roster:
		var c: Dictionary = char_by_uid(int(uid))
		if c.is_empty():
			continue
		var cls: String = class_of(c["id"])
		var kinds: Dictionary = {"weapon": String(tuning()["class_weapon"][cls]), "armor": String(tuning()["class_armor"][cls]), "ring": "ring"}
		for slot: String in SLOTS:
			if not mine.has(kinds[slot]):
				mine.append(kinds[slot])
			if equipped(int(uid), slot).is_empty():
				empty.append(kinds[slot])
	return empty.pick_random() if not empty.is_empty() else mine.pick_random()


static func item_kinds() -> Array[String]:
	var out: Array[String] = []
	for c: String in class_ids():
		out.append(tuning()["class_weapon"][c])
		out.append(tuning()["class_armor"][c])
	out.append("ring")
	return out


static func item_icon(item: Dictionary) -> String:
	var kind: String = item["kind"]
	if kind == "ring":
		return "res://assets/items/icon_ring_%s.png" % item.get("element", "fire")
	var file_kind: String = kind
	# 등급마다 장식이 늘어나는 v2 아이콘 (2026-11-30, tools/prepare_equip_icons.py)이 있으면 그것
	var v2: String = "res://assets/items_v2/icon_%s_%s.png" % [file_kind, item["grade"]]
	if ResourceLoader.exists(v2):
		return v2
	return "res://assets/items/icon_%s_%s.png" % [file_kind, item["grade"]]


# ---------------------------------------------------------------- 만들기·찾기

static func _uid() -> int:
	var p: Dictionary = profile()
	p["uid_next"] = int(p.get("uid_next", 1)) + 1
	return int(p["uid_next"]) - 1


static func add_char(id: String, grade: String) -> Dictionary:
	var c: Dictionary = {"uid": _uid(), "id": id, "grade": grade, "stars": 0, "level": 1, "exp": 0, "fusion": 0.0}
	profile()["chars"].append(c)
	Achievements.check_collection()   # 12명 모으기·SSS (카드·용병으로 얻었을 때)
	return c


static func add_item(kind: String, grade: String, element: String = "", set_id: String = "") -> Dictionary:
	if kind == "ring" and element == "":
		element = tuning()["ring"]["elements"].pick_random()
	var it: Dictionary = {"uid": _uid(), "kind": kind, "grade": grade, "stars": 0, "enh": 0, "enh_exp": 0, "fusion": 0.0,
			"element": element, "set": set_id, "owner": 0, "opts": []}
	EquipOptions.fill(it)
	profile()["items"].append(it)
	return it


static func char_by_uid(uid: int) -> Dictionary:
	for c: Dictionary in profile()["chars"]:
		if int(c["uid"]) == uid:
			return c
	return {}


static func item_by_uid(uid: int) -> Dictionary:
	for it: Dictionary in profile()["items"]:
		if int(it["uid"]) == uid:
			return it
	return {}


static func inventory_count() -> int:
	return profile()["chars"].size() + profile()["items"].size()


static func inventory_full() -> bool:
	return inventory_count() >= int(tuning()["progression"]["inventory_cap"])


static func remove_char(uid: int) -> void:
	for it: Dictionary in profile()["items"]:
		if int(it.get("owner", 0)) == uid:
			it["owner"] = 0
	profile()["roster"].erase(uid)
	for pr: Variant in profile().get("presets", []):
		(pr as Array).erase(uid)
	var chars: Array = profile()["chars"]
	for i: int in chars.size():
		if int(chars[i]["uid"]) == uid:
			chars.remove_at(i)
			return


static func remove_item(uid: int) -> void:
	var items: Array = profile()["items"]
	for i: int in items.size():
		if int(items[i]["uid"]) == uid:
			items.remove_at(i)
			return


# ---------------------------------------------------------------- 장착

static func equipped(char_uid: int, slot: String) -> Dictionary:
	for it: Dictionary in profile()["items"]:
		if int(it.get("owner", 0)) == char_uid and item_slot(it["kind"]) == slot:
			return it
	return {}


static func can_equip(c: Dictionary, it: Dictionary) -> bool:
	var need: String = item_class(it["kind"])
	return need == "" or need == class_of(c["id"])


static func equip(char_uid: int, item_uid: int) -> bool:
	var c: Dictionary = char_by_uid(char_uid)
	var it: Dictionary = item_by_uid(item_uid)
	if c.is_empty() or it.is_empty() or not can_equip(c, it):
		return false
	var old: Dictionary = equipped(char_uid, item_slot(it["kind"]))
	if not old.is_empty():
		old["owner"] = 0
	it["owner"] = char_uid
	return true


static func unequip(item_uid: int) -> void:
	var it: Dictionary = item_by_uid(item_uid)
	if not it.is_empty():
		it["owner"] = 0


# ---------------------------------------------------------------- 레벨·강화

## 레벨업 필요 경험치 = 100 × 레벨^1.5 (기획서 2-4)
static func level_need(level: int) -> int:
	return roundi(100.0 * pow(float(level), 1.5))


## 경험치를 더하고 오른 레벨 수를 돌려줌 (등급별 레벨 상한까지)
static func add_char_exp(c: Dictionary, amount: int) -> int:
	var cap: int = Grades.level_cap(c["grade"])
	var gained: int = 0
	c["exp"] = int(c["exp"]) + amount
	while int(c["level"]) < cap and int(c["exp"]) >= level_need(int(c["level"])):
		c["exp"] = int(c["exp"]) - level_need(int(c["level"]))
		c["level"] = int(c["level"]) + 1
		gained += 1
	if int(c["level"]) >= cap:
		c["exp"] = mini(int(c["exp"]), level_need(int(c["level"])))
	return gained


static func enhance_need(item: Dictionary) -> int:
	return int(tuning()["progression"]["enhance_need"]) * (int(item["enh"]) + 1)


## 강화 경험치를 더하고 오른 단계 수를 돌려줌 (등급별 강화 상한까지, 실패 없음)
static func add_item_exp(item: Dictionary, amount: int) -> int:
	var cap: int = Grades.enhance_cap(item["grade"])
	var gained: int = 0
	item["enh_exp"] = int(item["enh_exp"]) + amount
	while int(item["enh"]) < cap and int(item["enh_exp"]) >= enhance_need(item):
		item["enh_exp"] = int(item["enh_exp"]) - enhance_need(item)
		item["enh"] = int(item["enh"]) + 1
		gained += 1
	if int(item["enh"]) >= cap:
		item["enh_exp"] = 0
	return gained


# ---------------------------------------------------------------- 파티

## 파티 평균 등급: 보유한 직업 캐릭터 중 등급이 높은 5명의 평균(내림) (기획서 3-2)
static func party_avg_grade() -> String:
	var steps: Array[int] = []
	for c: Dictionary in profile()["chars"]:
		if not is_sub(c["id"]):
			steps.append(Grades.step(c["grade"]))
	if steps.is_empty():
		return "C"
	steps.sort()
	steps.reverse()
	var top: Array[int] = steps.slice(0, 5)
	var total: int = 0
	for s: int in top:
		total += s
	return Grades.from_step(int(floor(float(total) / float(top.size()))))


## Player.setup에 넘길 출진 정보
static func member_build(c: Dictionary) -> Dictionary:
	var b: Dictionary = {"uid": c["uid"], "id": c["id"], "class": class_of(c["id"]), "sub": is_sub(c["id"]),
			"level": int(c["level"]), "grade": c["grade"], "stars": int(c.get("stars", 0)), "stance": String(c.get("stance", stance_default())), "row": row_of(c),
			"advance": Advance.of(c)}
	for slot: String in SLOTS:
		var it: Dictionary = equipped(int(c["uid"]), slot)
		if not it.is_empty():
			b[slot] = {"kind": it["kind"], "grade": it["grade"], "stars": int(it.get("stars", 0)), "enh": int(it["enh"]),
					"element": it.get("element", ""), "set": String(it.get("set", "")),
					"opts": it.get("opts", []), "unique": String(it.get("unique", ""))}
	return b


## AI 성향 (기획서 2-7): 캐릭터마다 저장 (char.stance), 없으면 기본(공격형)
static func stance_default() -> String:
	return String(tuning()["ai_stances"]["default"])


static func stance_of(c: Dictionary) -> String:
	return String(c.get("stance", stance_default()))


## 다음 성향으로 (공격형 → 방어형 → 지원형 → …)
static func cycle_stance(c: Dictionary) -> String:
	var order: Array = tuning()["ai_stances"]["order"]
	var i: int = order.find(stance_of(c))
	c["stance"] = String(order[(i + 1) % order.size()])
	return c["stance"]


## 출진 줄 (1 근접 · 2 보조 · 3 후방): 캐릭터마다 저장 (char.row), 없으면 직업 기본 (tuning formation.class_default_row)
static func row_default(id: String) -> int:
	return int(tuning()["formation"]["class_default_row"].get(class_of(id), 1))


static func row_of(c: Dictionary) -> int:
	if not c.has("row") and Advance.is_advanced(c):   # 전직하면 갈래 거리 띠의 줄 (봄바디어 드워프 → 3열)
		var band: String = String(DataDB.get_advance(Advance.of(c)).get("band", ""))
		var by_band: Dictionary = tuning()["formation"].get("band_default_row", {})
		if by_band.has(band):
			return int(by_band[band])
	return int(c.get("row", row_default(String(c["id"]))))


## 출진 배치 칸 (2026-11-27): 3×3, 세로줄 = 1·2·3열, 줄마다 칸 3개 (char.row, char.cell). 출진은 그대로 최대 5명.
const GRID_CELLS: int = 3


## grid[줄-1][칸] = 캐릭터 uid (빈 칸 0). 칸이 없거나 겹친 캐릭터(예전 저장·프리셋)는 자기 줄의 빈 칸, 없으면 다른 줄로 옮겨 char.row·cell을 맞춤
static func formation_grid() -> Array:
	var grid: Array = []
	for r: int in GRID_CELLS:
		grid.append([0, 0, 0])
	var later: Array = []
	for uid: Variant in GameState.profile["roster"]:
		var c: Dictionary = char_by_uid(int(uid))
		if c.is_empty():
			continue
		var r: int = clampi(row_of(c), 1, GRID_CELLS) - 1
		var k: int = int(c.get("cell", -1))
		if k >= 0 and k < GRID_CELLS and int(grid[r][k]) == 0:
			grid[r][k] = int(uid)
		else:
			later.append(c)
	for c: Dictionary in later:
		var rows: Array = [clampi(row_of(c), 1, GRID_CELLS) - 1]
		for r: int in GRID_CELLS:
			if not rows.has(r):
				rows.append(r)
		var done: bool = false
		for r: int in rows:
			for k: int in GRID_CELLS:
				if int(grid[r][k]) == 0:
					grid[r][k] = int(c["uid"])
					c["row"] = r + 1
					c["cell"] = k
					done = true
					break
			if done:
				break
	return grid


## 캐릭터를 칸(줄 row 1~3, 칸 cell 0~2)에 놓음. 명단에 있던 캐릭터면 옮기고(그 칸 캐릭터와 자리 바꿈),
## 없던 캐릭터면 그 칸 캐릭터와 바꿔 넣거나 빈 칸이면 추가. 돌려줌: "" 또는 못 넣은 이유 번역 키
static func place_in_grid(uid: int, row: int, cell: int) -> String:
	var roster: Array = GameState.profile["roster"]
	var c: Dictionary = char_by_uid(uid)
	if c.is_empty():
		return "SORTIE_PICK"
	var grid: Array = formation_grid()
	var occ: int = int(grid[row - 1][cell])
	if occ == uid:
		return ""
	if roster.has(uid):
		if occ != 0:
			var o: Dictionary = char_by_uid(occ)
			o["row"] = row_of(c)
			o["cell"] = int(c.get("cell", 0))
	elif roster_same_char(uid, roster) not in [0, occ]:
		return "SORTIE_SAME_CHAR"
	elif occ != 0:
		roster[roster.find(occ)] = uid   # 리더 자리였으면 새 캐릭터가 리더
	elif roster.size() >= int(tuning()["party"]["max_members"]):
		return "SORTIE_FULL"
	else:
		roster.append(uid)
	c["row"] = row
	c["cell"] = cell
	return ""


## 명단(roster)에 uid와 같은 캐릭터(id가 같은 다른 카드)가 있으면 그 uid, 없으면 0 (기획서 5장: 같은 캐릭터는 한 번만)
static func roster_same_char(uid: int, roster: Array) -> int:
	var c: Dictionary = char_by_uid(uid)
	if c.is_empty():
		return 0
	for other: Variant in roster:
		if int(other) != uid and String(char_by_uid(int(other)).get("id", "")) == String(c["id"]):
			return int(other)
	return 0


## 명단 맨 앞 = 리더
static func make_leader(uid: int) -> void:
	var roster: Array = GameState.profile["roster"]
	if roster.has(uid):
		roster.erase(uid)
		roster.insert(0, uid)


## 다음 줄로 (1 → 2 → 3 → 1)
static func cycle_row(c: Dictionary) -> int:
	var count: int = (tuning()["formation"]["rows"] as Dictionary).size()
	c["row"] = row_of(c) % count + 1
	return c["row"]


## 장비 수치 = 기본 × 등급 배율(각성 별 포함) × (1 + 강화 × 4%) (기획서 2-1, 8-4)
static func item_value(base: float, grade: String, enh: int, stars: int = 0) -> float:
	return base * Grades.stat_mult_of(grade, stars) * (1.0 + float(enh) * 0.04)


static func char_name(id: String) -> String:
	return TranslationServer.translate("CHAR_" + id.to_upper())


static func item_name(it: Dictionary) -> String:
	var name: String = TranslationServer.translate("ITEM_" + String(it["kind"]).to_upper())
	if it["kind"] == "ring":
		name = TranslationServer.translate("ITEM_RING_" + String(it.get("element", "fire")).to_upper())
	if String(it.get("set", "")) != "":
		name = TranslationServer.translate("SET_" + String(it["set"]).to_upper()) + " " + name
	return name


# ---------------------------------------------------------------- 명단 프리셋 (기획서 2-7)
## profile.presets = [[uid, ...], ...] (칸 수 tuning party.preset_slots). 성향은 캐릭터마다 저장돼 있어 uid만 둠

static func presets() -> Array:
	var n: int = int(tuning()["party"].get("preset_slots", 3))
	if not profile().has("presets"):
		profile()["presets"] = []
	var list: Array = profile()["presets"]
	while list.size() < n:
		list.append([])
	return list


static func preset_save(slot: int) -> void:
	presets()[slot] = profile()["roster"].duplicate()


## 프리셋을 지금 명단으로. 없어진(분해·합성된) 캐릭터는 빼고, 빠진 수를 돌려줌. 빈 프리셋이면 -1
static func preset_load(slot: int) -> int:
	var src: Array = presets()[slot]
	if src.is_empty():
		return -1
	var roster: Array = []
	var missing: int = 0
	var cap: int = int(tuning()["party"]["max_members"])
	for uid: Variant in src:
		if not char_by_uid(int(uid)).is_empty() and roster.size() < cap and not roster.has(int(uid)) and roster_same_char(int(uid), roster) == 0:
			roster.append(int(uid))
		else:
			missing += 1
	if roster.is_empty():
		return -1
	profile()["roster"] = roster
	return missing
