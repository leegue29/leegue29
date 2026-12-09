extends Node
## 로비 도움 기능 점검 (2026-11-28 플레이 테스트 보고서 4장 6·7·8번):
## 추천 명단·장비(Recommend), 신화 세트 섞임 경고(Mythic.worn_counts·set_power, 로비 장비 고르기 표시),
## 경험치팩 카드 쓰임 글, 합성 탭의 안 쓴 팩 개수.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/lobby_help_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[LobbyHelpCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_recommend()
	_mythic_mix()
	_pack_card()
	await _bonus_pack()
	_equip_kind()
	await _lobby()
	GameState.profile = {}
	print("[LobbyHelpCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _recommend() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var starter: int = int(p["roster"][0])
	var mage: Dictionary = Collection.add_char("mage", "B")
	var mage_c: Dictionary = Collection.add_char("mage", "C")
	var thief: Dictionary = Collection.add_char("thief", "A")
	Collection.add_char("elf", "C")
	Collection.add_char("dwarf", "C")
	var extra: Dictionary = Collection.add_char("paladin", "C")
	var r: Array = Recommend.roster(15)   # 20층 조건: 화염 직업 B + 1명
	var cap: int = int(DataDB.get_tuning()["party"]["max_members"])
	_ok(r.size() == cap, "추천 명단 %d명 (상한 %d)" % [r.size(), cap])
	_ok(int(r[0]) == int(mage["uid"]), "드래곤 조건 직업(화염 B)인 매직 유저 B가 맨 먼저")
	_ok(r.has(int(thief["uid"])), "등급 높은 씨프 A가 들어감")
	_ok(not r.has(int(mage_c["uid"])), "다른 캐릭터로 채울 수 있으면 같은 캐릭터(매직 유저 C)는 뺌")
	# 장비: 빈 장비 중 좋은 것을 낌, 다른 명단 캐릭터 것은 안 뺏음
	var sword_b: Dictionary = Collection.add_item("longsword", "B")
	var res: Dictionary = Recommend.apply(15)
	_ok(int(p["roster"][0]) == starter or not r.has(starter), "지금 리더가 새 명단에 있으면 리더 그대로")
	var fighter_in: bool = p["roster"].has(starter)
	if fighter_in:
		_ok(int(sword_b.get("owner", 0)) == starter, "파이터가 롱소드 B를 낌 (장비 %d개 바꿈)" % int(res["equip"]))
	var before: int = Recommend.equip_best()
	_ok(before == 0, "한 번 더 해도 바뀌는 장비 없음")
	_ok(not p["roster"].has(int(extra["uid"])) or p["roster"].size() <= cap, "명단은 상한을 넘지 않음")


func _mythic_mix() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var uid: int = int(GameState.profile["roster"][0])
	Mythic.add_shards("jade", Mythic.craft_cost("jade") * 3)
	Mythic.add_shards("silver", Mythic.craft_cost("silver"))
	var w: Dictionary = Mythic.craft("jade", "fighter", "weapon")
	var a: Dictionary = Mythic.craft("jade", "fighter", "armor")
	var ring_j: Dictionary = Mythic.craft("jade", "fighter", "ring")
	var ring_s: Dictionary = Mythic.craft("silver", "fighter", "ring")
	Collection.equip(uid, int(w["uid"]))
	Collection.equip(uid, int(a["uid"]))
	_ok(Mythic.set_power(Mythic.worn_counts(uid)) == 1, "비취 2부위 = 세트 효과 1개 (저항)")
	_ok(Mythic.set_power(Mythic.worn_counts(uid, "ring", ring_j)) == 2, "비취 반지를 더 끼면 효과 2개 (미리 보기)")
	var mixed: Dictionary = Mythic.worn_counts(uid, "ring", ring_s)
	_ok(mixed.size() == 2 and Mythic.set_power(mixed) == 1, "은빛 반지를 끼면 세트 2개가 섞임 (효과는 1개 그대로)")
	var broke: Dictionary = Mythic.worn_counts(uid, "armor", Collection.add_item(String(DataDB.get_tuning()["class_armor"]["fighter"]), "C"))
	_ok(Mythic.set_power(broke) == 0, "방어구를 일반으로 바꾸면 비취 1부위라 효과 0")


func _pack_card() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	GameState.profile["highest"] = 20
	var w: VBoxContainer = UiKit.card_widget({"type": "char_pack", "size": "S"})
	_ok(_has_text(w, tr("CARD_PACK_USE_CHAR") % UiKit.num(Fusion.pack_exp("char_S"))), "캐릭터 경험치팩 카드에 경험치 %s · 합성 화면 안내" % UiKit.num(Fusion.pack_exp("char_S")))
	w.free()
	w = UiKit.card_widget({"type": "equip_pack", "size": "M"})
	_ok(_has_text(w, tr("CARD_PACK_USE_EQUIP") % UiKit.num(Fusion.pack_exp("equip_M"))), "장비 경험치팩 카드에 강화 경험치 안내")
	w.free()


## 처음 깬 층의 덤 경험치팩 (2026-11-28 1~40층 테스트 뒤)
func _bonus_pack() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var b1: Dictionary = CardRewards.first_clear_bonus(1)
	var b2: Dictionary = CardRewards.first_clear_bonus(2)
	var b41: Dictionary = CardRewards.first_clear_bonus(41)
	_ok(String(b1.get("type", "")) == "char_pack" and String(b2.get("type", "")) == "equip_pack", "덤 팩: 홀수 층 캐릭터, 짝수 층 장비")
	_ok(String(b1.get("size", "")) == "S" and String(b41.get("size", "")) == "M", "덤 팩 크기는 층별 팩 크기 (1층 소, 41층 중)")
	var before: int = int(GameState.profile["packs"].get("char_S", 0))
	CardRewards.grant(b1)
	_ok(int(GameState.profile["packs"].get("char_S", 0)) == before + 1, "덤 팩을 받으면 캐릭터 팩 소 +1")
	var cs: CardScreen = CardScreen.new()
	add_child(cs)
	await get_tree().process_frame
	cs.show_cards([{"type": "gold", "amount": 10, "grade": "C"}], 1, {"first": true, "exp": 100, "bonus": b2})
	_ok(_has_text(cs, tr("CARD_BONUS_PACK") % CardRewards.describe(b2)), "카드 화면에 '덤: 장비 경험치팩 (소)' 표시")
	cs.show_cards([{"type": "gold", "amount": 10, "grade": "C"}], 1, {"first": false, "exp": 50})
	await get_tree().process_frame
	_ok(not _has_text(cs, tr("CARD_BONUS_PACK") % CardRewards.describe(b2)), "다시 깬 층은 덤 표시 없음")
	cs.queue_free()
	await get_tree().process_frame


## 장비 카드 종류: 명단 직업·빈 칸 먼저 (2026-11-28 1~40층 테스트 뒤)
func _equip_kind() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var cards: Dictionary = DataDB.get_tuning()["cards"]
	var old: float = float(cards["equip_roster_chance"])
	cards["equip_roster_chance"] = 1.0
	var kinds: Dictionary = {}
	for i: int in 200:
		kinds[Collection.reward_item_kind()] = true
	_ok(kinds.keys() == ["ring"], "확률 100%%: 시작 파이터 둘 다 반지 칸만 비어서 반지만 나옴 (%s)" % str(kinds.keys()))
	var mage: Dictionary = Collection.add_char("mage", "B")
	GameState.profile["roster"].append(int(mage["uid"]))
	kinds = {}
	for i: int in 300:
		kinds[Collection.reward_item_kind()] = true
	var ok: bool = kinds.has("arcane_staff") and kinds.has("silk_robe") and kinds.has("ring")
	for k: Variant in kinds:
		ok = ok and String(k) in ["arcane_staff", "silk_robe", "ring"]
	_ok(ok, "빈 칸 먼저: 장비 없는 매직 유저를 넣으면 지팡이·로브·반지만 나옴 (%s)" % str(kinds.keys()))
	cards["equip_roster_chance"] = 0.0
	kinds = {}
	for i: int in 600:
		kinds[Collection.reward_item_kind()] = true
	_ok(kinds.size() == Collection.item_kinds().size(), "확률 0%%: 13종 모두 나옴 (%d종)" % kinds.size())
	cards["equip_roster_chance"] = old
	var n: int = 0
	for i: int in 2000:
		if Collection.reward_item_kind() in ["arcane_staff", "silk_robe", "ring"]:
			n += 1
	_ok(n > 1400, "기본 %.0f%%: 2000번 중 명단 빈 칸 장비 %d번" % [old * 100.0, n])


func _lobby() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	for k: Variant in p["packs"]:
		p["packs"][k] = 0
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	var tab: Button = (lobby.get("_tab_buttons") as Dictionary)["fusion"]
	_ok(tab.text == tr("TAB_FUSION"), "팩이 없으면 합성 탭 이름 그대로 (%s)" % tab.text)
	p["packs"]["equip_S"] = 2
	p["packs"]["char_S"] = 1
	lobby.call("_refresh")
	_ok(tab.text == tr("TAB_FUSION_PACKS") % [tr("TAB_FUSION"), 3], "안 쓴 팩 3개면 합성 탭에 표시 (%s)" % tab.text)
	# 추천 명단 버튼: 두 번 눌러야
	Collection.add_char("mage", "B")
	var roster0: Array = p["roster"].duplicate()
	lobby.call("_set_tab", "sortie")
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("RECOMMEND")), "출진 화면에 추천 명단 버튼")
	lobby.call("_recommend")
	await get_tree().process_frame
	_ok(p["roster"] == roster0 and _has_text(lobby, tr("RECOMMEND_CONFIRM")), "첫 번째는 확인만 (명단 그대로)")
	lobby.call("_recommend")
	await get_tree().process_frame
	var ids: Dictionary = {}   # 기획서 5장: 같은 캐릭터는 한 번만 → 서로 다른 캐릭터 수까지
	for c: Dictionary in p["chars"]:
		ids[c["id"]] = true
	var want: int = mini(ids.size(), int(DataDB.get_tuning()["party"]["max_members"]))
	_ok(p["roster"].size() == want, "두 번째에 추천 명단으로 바뀜 (%d명 → %d명, 서로 다른 캐릭터 %d)" % [roster0.size(), p["roster"].size(), ids.size()])
	# 장비 고르기 목록의 세트 표시
	var uid: int = int(p["roster"].filter(func(u: Variant) -> bool: return Collection.char_by_uid(int(u))["id"] == "fighter")[0])
	Mythic.add_shards("jade", Mythic.craft_cost("jade") * 2)
	Mythic.add_shards("silver", Mythic.craft_cost("silver"))
	Collection.equip(uid, int(Mythic.craft("jade", "fighter", "weapon")["uid"]))
	Collection.equip(uid, int(Mythic.craft("jade", "fighter", "armor")["uid"]))
	Mythic.craft("silver", "fighter", "ring")
	Collection.add_item(String(DataDB.get_tuning()["class_armor"]["fighter"]), "C")
	lobby.set("_char_uid", uid)
	lobby.call("_set_tab", "chars")
	lobby.call("_open_equip_picker", "ring")
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("EQUIP_SET_MIX")), "장비 고르기: 은빛 반지에 '세트 섞임' 표시")
	lobby.call("_open_equip_picker", "armor")
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("EQUIP_SET_WEAKER")), "장비 고르기: 비취 방어구 대신 다른 것엔 '세트 효과 줄어듦' 표시")
	lobby.free()


func _has_text(n: Node, t: String) -> bool:
	if n is Label and (n as Label).text.contains(t):
		return true
	if n is Button and (n as Button).text.contains(t):
		return true
	for c: Node in n.get_children():
		if _has_text(c, t):
			return true
	return false
