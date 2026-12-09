extends Control
## 로비 (기획서 2장, 3장). 탭: 출진 / 캐릭터 / 합성 / 상점 / 시스템
## - 출진: 층 고르기, 출진 배치 3×3 칸(세로줄 = 1·2·3열, 최대 5명)·명단 프리셋 3개·층 정보(기획서 2-7), 전투 속도·자동 전투·반복 횟수·자동 카드 선택(3-5)
## - 캐릭터: 보유 캐릭터, 능력치, 장비 3칸(무기·방어구·반지), 명단 넣기·빼기, 분해
## - 합성: 대상 + 재료(합성치 %·금화), 경험치팩 (2-3, 2-4, 2-6)
## - 상점: 진열 6칸, 랜덤 1회·10연 (3-3), 금화만
## 저장: 합성·구매 직후, 명단을 바꾼 뒤, 로비로 돌아올 때 자동 (9-6)

const FLOOR_SCENE: String = "res://scenes/stages/floor.tscn"
const TABS: Array[String] = ["sortie", "chars", "fusion", "items", "shop", "system"]

var _tab: String = "sortie"
var _floor: int = 1
var _char_uid: int = 0
var _fusion_items: bool = false
var _fusion_mythic: bool = false   # 합성 탭: 신화 세트 만들기 화면
var _mythic_class: String = ""     # 신화 세트를 만들 직업
var _fusion_target: int = 0
var _picker: String = ""          # equip_slot
var _sel_uid: int = 0              # 출진 배치 칸: 고른 캐릭터 (0 = 없음)
var _picker_arg: Variant = null
var _confirm_dismantle: int = 0
var _advance_pick: String = ""     # 전직 화면: 한 번 누른 갈래 (한 번 더 누르면 전직)
var _confirm_auto: bool = false     # 자동 합성 버튼도 두 번 눌러야
var _confirm_recommend: bool = false   # 추천 명단 버튼도 두 번 눌러야 (명단·장비를 바꿈)
var _confirm_fusion: int = 0      # 아끼는 재료(출진·장착·신화·더 높은 등급)는 두 번 눌러야 합성
var _mid_view: String = "roster"   # 출진 탭 가운데 칸: roster(명단) / info(층 정보)
var _preset_save: bool = false     # 프리셋 칸을 누르면 저장 (아니면 불러오기)
var _last_draw: Array = []
var _items_mode: String = "use"      # 가방 탭: use(아이템) / enhance(무기 강화)
var _item_sel: String = ""           # 가방 탭: 고른 소모품 id
var _enh_uid: int = 0                # 무기 강화: 고른 무기
var _enh_blessed: bool = false
var _enh_protect: bool = false
var _enh_last: String = ""           # 무기 강화: 마지막 결과 글
var _content: Control
var _gold_label: Label
var _msg: Label
var _tab_buttons: Dictionary = {}
var _backdrop: MenuBackdrop   # 뒤 배경: 고른 층의 챕터 그림이 천천히 흐름 (2026-12-06)


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not GameState.has_profile():
		get_tree().change_scene_to_file.call_deferred("res://scenes/ui/title.tscn")
		return
	GameState.in_battle = false
	Engine.time_scale = 1.0
	AudioBus.music("lobby")
	# 출진할 때 1초쯤 멈추지 않게 전투 화면과 명단 캐릭터 그림을 뒤에서 미리 불러 둠
	if ResourceLoader.load_threaded_get_status(FLOOR_SCENE) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(FLOOR_SCENE)
	Player.warm_frames(GameState.profile["roster"].map(func(uid: Variant) -> String:
		return Collection.art_id(Collection.char_by_uid(int(uid)))))
	_backdrop = MenuBackdrop.new()
	add_child(_backdrop)
	_backdrop.setup(String(FloorPlan.build(clampi(GameState.current_floor, 1, _max_floor()))["background"]), [],
			float(DataDB.get_tuning().get("menu", {}).get("lobby_dim", 0.6)))
	# 위: 나무 띠 (전투 화면 위 띠와 같은 그림) 위에 제목·난이도·최고 층·금화
	var band: NinePatchRect = NinePatchRect.new()
	if ResourceLoader.exists(UiKit.FRAME_DIR + "bar.png"):
		band.texture = load(UiKit.FRAME_DIR + "bar.png")
	band.patch_margin_left = UiKit.FRAME_MARGIN
	band.patch_margin_right = UiKit.FRAME_MARGIN
	band.patch_margin_top = UiKit.FRAME_MARGIN
	band.patch_margin_bottom = UiKit.FRAME_MARGIN
	band.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	band.position = Vector2(2, 2)
	band.size = Vector2(636, 20)
	add_child(band)
	var top: HBoxContainer = UiKit.hbox(8)
	top.position = Vector2(12, 3)
	top.size = Vector2(616, 18)
	add_child(top)
	var tl: Label = UiKit.label(tr("LOBBY_TITLE"), 10, UiKit.FOCUS)
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tl)
	var diff_col: Color = [Color(0.55, 0.95, 0.6), Color(1.0, 0.85, 0.35), Color(1.0, 0.45, 0.4)][clampi(int(GameState.difficulty), 0, 2)]
	var dl: Label = UiKit.label(tr("DIFF_%d" % int(GameState.difficulty)), 8, diff_col)
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(dl)
	var tower: TextureRect = UiKit.icon(UiKit.FRAME_DIR + "icon_floor.png", 14.0)
	tower.modulate = Color(1.7, 1.7, 1.8)   # 어두운 돌탑이 남색 띠에 묻혀서 밝게 (전투 화면과 같게)
	top.add_child(tower)
	var hl: Label = UiKit.label(tr("LOBBY_HIGHEST") % int(GameState.profile.get("highest", 0)), 8, UiKit.TEXT)
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(hl)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	top.add_child(UiKit.icon("res://assets/ui/gold.png", 14.0))
	_gold_label = UiKit.label("", 10, Color(1, 0.85, 0.3))
	_gold_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_gold_label)
	# 탭
	var tabs: HBoxContainer = UiKit.hbox(4)
	tabs.position = Vector2(10, 24)
	add_child(tabs)
	for t: String in TABS:
		var b: Button = UiKit.button(tr("TAB_" + t.to_upper()), _set_tab.bind(t), Vector2(70, 16))
		tabs.add_child(b)
		_tab_buttons[t] = b
	_content = Control.new()
	_content.position = Vector2(10, 46)
	_content.size = Vector2(620, 290)
	add_child(_content)
	_msg = UiKit.label("", 8, Color(0.6, 1, 0.7))
	_msg.position = Vector2(10, 342)
	_msg.label_settings.outline_size = 3
	add_child(_msg)
	_floor = clampi(GameState.current_floor, 1, _max_floor())
	# 자동 반복이 끝나고 돌아왔으면 결과 요약 (기획서 3-5)
	if not GameState.run.get("results", []).is_empty():
		_msg.text = _result_summary()
		GameState.run["results"] = []
		GameState.run.erase("stop_reason")
	# 체험판 마지막 층까지 깼으면 본편 안내
	if Demo.is_demo() and int(GameState.profile.get("highest", 0)) >= int(DataDB.get_tuning()["floors"]["max_floor"]) and _msg.text == "":
		_msg.text = tr("DEMO_END")
	# 로비에서 새로 달성한 업적 (합성·용병 등)
	var got: Array[String] = Achievements.take_pending()
	if not got.is_empty():
		_msg.text = tr("ACH_UNLOCKED") % Achievements.title(got[-1])
	# 3층 대장장이를 구한 뒤 처음 돌아오면 합성 안내 (기획서 5-2: 시작 때 받은 하위 캐릭터로)
	if GameState.get_flag("tutorial_fusion") == "pending":
		GameState.set_flag("tutorial_fusion", "done")
		var main: Array = _sorted_chars().filter(func(c: Dictionary) -> bool: return not Collection.is_sub(c["id"]))
		if not main.is_empty():
			_fusion_target = int(main[0]["uid"])
		_msg.text = tr("TUTORIAL_FUSION")
		_set_tab("fusion")   # 화면은 한 번만 그림
	else:
		_set_tab("sortie")
	# 새 게임 튜토리얼 영상 뒤 첫 로비: 초보팩 (직업 캐릭터 1 + 그 직업 무기·방어구 1)
	if CardRewards.starter_pack_pending():
		_open_starter_pack()


func _open_starter_pack() -> void:
	var cards: Array = CardRewards.open_starter_pack()
	if cards.is_empty():
		return
	SaveManager.save_current()
	var cs: CardScreen = CardScreen.new()
	add_child(cs)
	cs.show_pack(cards, tr("STARTER_TITLE"), tr("STARTER_SUB"))
	cs.finished.connect(func(_picked: Array) -> void:
		cs.queue_free()
		_msg.text = tr("STARTER_DONE") % Collection.char_name(String(cards[0]["id"]))
		_set_tab("sortie"))


func _max_floor() -> int:
	return mini(int(GameState.profile.get("highest", 0)) + 1, int(DataDB.get_tuning()["floors"].get("max_floor", 20)))


func _set_tab(t: String) -> void:
	_tab = t
	_picker = ""
	_advance_pick = ""
	_confirm_dismantle = 0
	_confirm_fusion = 0
	_confirm_recommend = false
	_confirm_auto = false
	_refresh()
	if _tab_buttons.has(t):
		(_tab_buttons[t] as Button).grab_focus()


func _refresh() -> void:
	_gold_label.text = UiKit.num(int(GameState.profile["gold"]))
	for t: String in _tab_buttons:
		var tb: Button = _tab_buttons[t]
		tb.add_theme_color_override("font_color", UiKit.FOCUS if t == _tab else UiKit.TEXT)
		if t == _tab:   # 지금 탭은 금빛 테두리
			tb.add_theme_stylebox_override("normal", UiKit.frame_box(Color(1.5, 1.3, 0.75)))
		else:
			tb.remove_theme_stylebox_override("normal")
	# 안 쓴 경험치팩이 있으면 합성 탭에 개수 표시 (보고서 4장 8번)
	var packs: int = 0
	for k: Variant in GameState.profile.get("packs", {}):
		packs += int(GameState.profile["packs"][k])
	if _tab_buttons.has("fusion"):
		(_tab_buttons["fusion"] as Button).text = tr("TAB_FUSION") if packs <= 0 else tr("TAB_FUSION_PACKS") % [tr("TAB_FUSION"), packs]
	UiKit.clear(_content)
	match _tab:
		"sortie":
			_build_sortie()
		"chars":
			_build_chars()
		"fusion":
			_build_fusion()
		"items":
			_build_items()
		"shop":
			_build_shop()
		"system":
			_build_system()


func _process(_delta: float) -> void:
	# 로비에서 합성 등으로 새로 달성한 업적 알림
	var got: Array[String] = Achievements.take_pending()
	if not got.is_empty():
		_say(tr("ACH_UNLOCKED") % Achievements.title(got[-1]))
		AudioBus.sfx("level_up")


func _say(text: String) -> void:
	_msg.text = text


func _save() -> void:
	SaveManager.save_current()


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.accept_with_attack(event, get_viewport()):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("dodge"):
		if _picker != "":
			_picker = ""
			_refresh()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 출진

func _build_sortie() -> void:
	var h: HBoxContainer = UiKit.hbox(8)
	_content.add_child(h)
	# 층 목록
	var fl: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(160, 280))
	sc.add_child(fl)
	h.add_child(sc)
	var first_btn: Button = null
	for f: int in range(1, _max_floor() + 1):
		var mark: String = " ✓" if GameState.is_cleared(f) else ""
		var b: Button = UiKit.button("%s%s%s" % ["▶ " if f == _floor else "", tr("UI_FLOOR_TITLE") % [f, tr("SCENE_F%d" % f)], mark],
				_select_floor.bind(f), Vector2(150, 16))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiKit.row_style(b, f == _floor)
		fl.add_child(b)
		if f == _floor:
			first_btn = b
	# 출진 명단 또는 캐릭터 고르기
	var mid: VBoxContainer = UiKit.vbox(3)
	mid.custom_minimum_size = Vector2(240, 0)
	h.add_child(mid)
	var views: HBoxContainer = UiKit.hbox(3)
	mid.add_child(views)
	for v: String in ["roster", "info"]:
		var vb: Button = UiKit.button(tr("SORTIE_VIEW_" + v.to_upper()), _set_mid_view.bind(v), Vector2(118, 16))
		if v == _mid_view:
			vb.add_theme_stylebox_override("normal", UiKit.frame_box(Color(1.5, 1.3, 0.75)))
		vb.add_theme_color_override("font_color", UiKit.FOCUS if v == _mid_view else UiKit.TEXT)
		views.add_child(vb)
	var syn_lines: Array = []
	if _mid_view == "info":
		_build_floor_info(mid)
	else:
		var roster: Array = GameState.profile["roster"]
		_build_formation(mid)
		_add_presets(mid)
		# 직업 시너지 (기획서 2-7)
		var classes: Array = []
		for uid: Variant in roster:
			classes.append(Collection.class_of(Collection.char_by_uid(int(uid))["id"]))
		syn_lines = Synergy.compute(classes)["lines"]
	# 층 정보·설정·출진
	var right: VBoxContainer = UiKit.vbox(3)
	right.custom_minimum_size = Vector2(190, 0)
	h.add_child(right)
	var plan: Dictionary = FloorPlan.build(_floor)
	_backdrop.set_chapter(String(plan["background"]))
	right.add_child(UiKit.label(tr("UI_FLOOR_TITLE") % [_floor, tr("SCENE_F%d" % _floor)], 9, UiKit.FOCUS))
	right.add_child(UiKit.label(tr("FLOORTYPE_" + String(plan["type"]).to_upper()), 8, UiKit.DIM))
	# 스테이지 유리한 직업 (2026-12-06): 그 직업을 Tab으로 골라 조작하면 보너스
	var fav: String = Synergy.favored_class(_floor)
	if fav != "":
		var ac: Dictionary = Synergy.affinity_cfg()
		var fav_row: HBoxContainer = UiKit.hbox(3)
		fav_row.add_child(UiKit.portrait_slot(fav, 18, true))
		var fl_l: Label = UiKit.label(tr("AFFINITY_INFO") % [tr("CLASS_" + fav.to_upper()),
				roundi((float(ac.get("leader_damage_mult", 1.0)) - 1.0) * 100.0), roundi((1.0 - float(ac.get("leader_cooldown_mult", 1.0))) * 100.0)],
				7, Color(1, 0.85, 0.35))
		fl_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fl_l.custom_minimum_size = Vector2(160, 0)
		fl_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fav_row.add_child(fl_l)
		right.add_child(fav_row)
	if plan["boss_id"] != "":
		right.add_child(UiKit.label(tr("BOSS_" + String(plan["boss_id"]).to_upper()), 8, Color(1, 0.5, 0.45)))
		var bw: Dictionary = FloorInfo.boss_element(String(plan["boss_id"]))   # 보스 속성·약점 (기획서 2-7 층 정보)
		right.add_child(UiKit.label(tr("INFO_BOSS_LINE") % [FloorInfo.elem_text(bw["element"]), FloorInfo.elem_text(bw["weakness"])], 7, UiKit.DIM))
	if plan["type"] == "dragon":
		_add_challenge(right)
	var cleared: bool = GameState.is_cleared(_floor)
	var run: Dictionary = GameState.run
	var speed_fast: bool = float(GameState.profile["settings"].get("speed", 1.0)) > 1.0
	right.add_child(UiKit.button(tr("OPT_SPEED") % tr("UI_SPEED_FAST" if speed_fast else "UI_SPEED_NORMAL"), _toggle_speed, Vector2(185, 16)))
	var auto_b: Button = UiKit.button(tr("OPT_AUTO") % tr("UI_ON" if run.get("auto", false) and cleared else "UI_OFF"), _toggle_auto, Vector2(185, 16))
	auto_b.disabled = not cleared
	right.add_child(auto_b)
	if not cleared:
		right.add_child(UiKit.label(tr("UI_AUTO_LOCKED"), 7, UiKit.DIM))
	if run.get("auto", false) and cleared:
		var rep: int = int(run.get("repeat", 1))
		right.add_child(UiKit.button(tr("OPT_REPEAT") % (tr("UI_REPEAT_FOREVER") if rep == 0 else str(rep)), _cycle_repeat, Vector2(185, 16)))
		right.add_child(UiKit.button(tr("OPT_PICK") % tr("PICK_" + String(GameState.profile["settings"].get("pick", "character")).to_upper()),
				_cycle_pick, Vector2(185, 16)))
	# 추천 명단 (플레이 테스트 보고서 4장 6번): 드래곤 조건 직업 먼저 + 강한 순, 장비도 좋은 것으로. 두 번 눌러야
	var rb: Button = UiKit.button(tr("RECOMMEND_CONFIRM") if _confirm_recommend else tr("RECOMMEND"), _recommend, Vector2(185, 16))
	rb.tooltip_text = tr("RECOMMEND_HINT")
	rb.disabled = GameState.profile["chars"].is_empty()
	if _confirm_recommend:
		rb.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	right.add_child(rb)
	var go: Button = UiKit.button(tr("SORTIE_GO"), _start, Vector2(185, 28))
	go.disabled = GameState.profile["roster"].is_empty()
	# 출진 버튼은 붉은 금테로 눈에 띄게
	go.add_theme_stylebox_override("normal", UiKit.frame_box(Color(1.7, 0.75, 0.55)))
	go.add_theme_stylebox_override("hover", UiKit.frame_box(Color(2.0, 1.1, 0.7)))
	go.add_theme_font_size_override("font_size", GameFonts.px(12))
	go.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	right.add_child(go)
	# 직업 시너지 (기획서 2-7): 출진 버튼 아래 남은 높이 안에서 보여 주고, 넘치면 스크롤
	if not syn_lines.is_empty():
		right.add_child(UiKit.label(tr("SYNERGY_TITLE"), 8, UiKit.FOCUS))
		var syn_box: VBoxContainer = UiKit.vbox(0)
		var syn_sc: ScrollContainer = UiKit.scroll(Vector2(185, 0))
		syn_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		syn_sc.add_child(syn_box)
		right.add_child(syn_sc)
		for line: Variant in syn_lines:
			var sl: Label = UiKit.label("· " + String(line), 7, Color(0.6, 1, 0.7))
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.custom_minimum_size = Vector2(178, 0)
			syn_box.add_child(sl)
	# 긴 번역(영어 등)이 옆 칸을 밀어내지 않게 글줄을 칸 너비에서 줄바꿈
	UiKit.wrap_labels(mid, 235.0)
	UiKit.wrap_labels(right, 185.0)
	if first_btn != null and _picker == "":
		first_btn.grab_focus.call_deferred()


## 드래곤 도전 조건 (기획서 3-6 출진 화면): 조건마다 충족 여부 체크, 미달이면 패널티 안내
func _add_challenge(box: VBoxContainer) -> void:
	var pen: Dictionary = DifficultyRules.penalty(_floor, DifficultyRules.roster_members())
	var c: Dictionary = pen["check"]
	if not c["has_req"]:
		return
	box.add_child(UiKit.label(tr("REQ_TITLE"), 8, UiKit.FOCUS))
	for s: Dictionary in c["slots"]:
		var ok: bool = bool(s["met"])
		box.add_child(UiKit.label(("✓ " if ok else "✗ ") + DifficultyRules.slot_label(s), 7,
				Color(0.55, 1, 0.55) if ok else Color(1, 0.5, 0.45)))
	if not c["all_ok"]:
		var text: String = tr("REQ_UNMET_DAMAGE") % roundi(float(pen["damage_taken"]) * 100.0)
		if pen["shield"]:
			text = tr("REQ_UNMET_SHIELD") + " / " + text
		var l: Label = UiKit.label(text, 7, UiKit.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(185, 0)
		box.add_child(l)
		if pen["shield"]:
			# 보호막을 깨는 길 안내 (2026-11-27 플레이 테스트 2-3: 신화 세트 우회로는 두되, 정상 길이 더 빠르다고 알려 줌)
			var help: String = tr("REQ_SHIELD_HELP_FUSION")
			if _has_mythic_source():
				help += " " + tr("REQ_SHIELD_HELP_MYTHIC")
			var hl: Label = UiKit.label(help, 7, UiKit.FOCUS)
			hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hl.custom_minimum_size = Vector2(185, 0)
			box.add_child(hl)


## 이미 깬 드래곤이 있어 신화 세트 조각을 모을 수 있는지
func _has_mythic_source() -> bool:
	for set_id: String in Mythic.available_sets():
		if GameState.is_cleared(Mythic.set_floor(set_id)):
			return true
	return false


## 명단 프리셋 (기획서 2-7): 칸 3개. 평소엔 눌러서 불러오고, '저장'을 켜면 지금 명단을 그 칸에 저장
func _add_presets(box: VBoxContainer) -> void:
	var row: HBoxContainer = UiKit.hbox(3)
	box.add_child(row)
	row.add_child(UiKit.label(tr("PRESET_TITLE"), 7, UiKit.FOCUS))
	var list: Array = Collection.presets()
	for i: int in list.size():
		var empty: bool = (list[i] as Array).is_empty()
		var text: String = tr("PRESET_SLOT") % (i + 1)
		if not empty:
			text += " (%d)" % (list[i] as Array).size()
		var b: Button = UiKit.button(text, _press_preset.bind(i), Vector2(44, 16))
		b.disabled = empty and not _preset_save
		if _preset_save:
			b.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
		row.add_child(b)
	var sb: Button = UiKit.button(tr("PRESET_SAVE_CANCEL" if _preset_save else "PRESET_SAVE"), _toggle_preset_save, Vector2(36, 16))
	sb.disabled = GameState.profile["roster"].is_empty() and not _preset_save
	row.add_child(sb)


func _recommend() -> void:
	if GameState.profile["chars"].is_empty():
		return
	if not _confirm_recommend:
		_confirm_recommend = true
		_refresh()
		return
	_confirm_recommend = false
	var r: Dictionary = Recommend.apply(_floor)
	_sel_uid = 0
	_save()
	_say(tr("RECOMMEND_DONE") % [int(r["roster"]), int(r["equip"])])
	AudioBus.sfx("ui_select")
	_refresh()


func _toggle_preset_save() -> void:
	_preset_save = not _preset_save
	_refresh()


func _press_preset(slot: int) -> void:
	if _preset_save:
		Collection.preset_save(slot)
		_preset_save = false
		_save()
		_say(tr("PRESET_SAVED") % (slot + 1))
		AudioBus.sfx("ui_select")
	else:
		var missing: int = Collection.preset_load(slot)
		if missing < 0:
			_say(tr("PRESET_EMPTY"))
			return
		_save()
		_say(tr("PRESET_LOADED") % (slot + 1) + ("" if missing == 0 else "  " + tr("PRESET_MISSING") % missing))
		AudioBus.sfx("ui_select")
	_refresh()


func _set_mid_view(v: String) -> void:
	_mid_view = v
	_preset_save = false
	_refresh()


## 층 정보 (기획서 2-7): 주력 몬스터 속성·약점, 잘 듣는 속성, 보스, 추천 직업 아이콘
func _build_floor_info(box: VBoxContainer) -> void:
	var info: Dictionary = FloorInfo.compute(_floor)
	box.add_child(UiKit.label(tr("INFO_MONSTERS"), 8, UiKit.FOCUS))
	for m: Dictionary in info["monsters"]:
		var text: String = tr("INFO_MONSTER_LINE") % [tr("MON_" + String(m["id"])), FloorInfo.elem_text(m["element"]), FloorInfo.elem_text(m["weakness"])]
		box.add_child(UiKit.label(("★ " if m["new"] else "· ") + text, 7, Color(1, 0.85, 0.3) if m["new"] else UiKit.TEXT))
	if not info["weak"].is_empty():
		var weak: PackedStringArray = []
		for w: Array in info["weak"].slice(0, 2):
			weak.append(FloorInfo.elem_text(w[0]))
		box.add_child(UiKit.label(tr("INFO_WEAK") % " · ".join(weak), 7, Color(0.6, 1, 0.7)))
	# 추천 직업: 아이콘 + 이름, 명단 중 몇 명이 맞는지
	var classes: Array = []
	for uid: Variant in GameState.profile["roster"]:
		classes.append(Collection.class_of(Collection.char_by_uid(int(uid))["id"]))
	box.add_child(UiKit.label(tr("INFO_RECOMMEND") % [FloorInfo.matched(info, classes), classes.size()], 8, UiKit.FOCUS))
	var icons: HBoxContainer = UiKit.hbox(2)
	box.add_child(icons)
	var names: PackedStringArray = []
	for cid: String in info["recommend"]:
		icons.add_child(UiKit.char_icon(cid, 20))
		names.append(tr("CLASS_" + cid.to_upper()))
	var nl: Label = UiKit.label(" · ".join(names), 7)
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icons.add_child(nl)
	box.add_child(UiKit.label(tr(info["reason_key"]), 7, UiKit.DIM))


func _cycle_stance(uid: int) -> void:
	var c: Dictionary = Collection.char_by_uid(uid)
	if c.is_empty():
		return
	Collection.cycle_stance(c)
	_save()
	_refresh()


func _select_floor(f: int) -> void:
	_floor = f
	_preset_save = false
	_confirm_recommend = false
	if not GameState.is_cleared(f):
		GameState.run["auto"] = false
	_refresh()


func _toggle_speed() -> void:
	var s: Dictionary = GameState.profile["settings"]
	s["speed"] = 1.0 if float(s.get("speed", 1.0)) > 1.0 else float(DataDB.get_tuning()["speed"]["fast"])
	_refresh()


func _toggle_auto() -> void:
	GameState.run["auto"] = not GameState.run.get("auto", false)
	_refresh()


func _cycle_repeat() -> void:
	var opts: Array = DataDB.get_tuning()["auto"]["repeat_options"].map(func(v: Variant) -> int: return int(v))
	var i: int = opts.find(int(GameState.run.get("repeat", 1)))
	GameState.run["repeat"] = int(opts[(i + 1) % opts.size()])
	_refresh()


func _cycle_pick() -> void:
	var opts: Array = DataDB.get_tuning()["auto"]["pick_orders"]
	var s: Dictionary = GameState.profile["settings"]
	s["pick"] = opts[(opts.find(s.get("pick", "character")) + 1) % opts.size()]
	_refresh()


func _start() -> void:
	if GameState.profile["roster"].is_empty():
		_say(tr("SORTIE_NEED_MEMBER"))
		return
	if Collection.inventory_full():
		_say(tr("SHOP_BAG_FULL"))
		return
	# 드래곤 도전 조건이 모자라면 한 번 묻기 (2026-11-27 플레이 테스트 4장 1번)
	var pen: Dictionary = DifficultyRules.penalty(_floor, DifficultyRules.roster_members())
	if pen["check"]["has_req"] and not pen["check"]["all_ok"]:
		var w: DragonWarning = DragonWarning.new().setup(_floor, pen, _has_mythic_source())
		w.chosen.connect(_on_dragon_warning)
		add_child(w)
		return
	_go_sortie()


func _on_dragon_warning(action: String) -> void:
	match action:
		"go":
			_go_sortie()
		"fusion":
			_fusion_items = false
			_fusion_mythic = false
			_fusion_target = 0
			_set_tab("fusion")
			_say(tr("DRAGON_WARN_FUSION_MSG"))
		_:
			if _tab_buttons.has("sortie"):
				(_tab_buttons["sortie"] as Button).grab_focus.call_deferred()


func _go_sortie() -> void:
	var auto: bool = GameState.run.get("auto", false) and GameState.is_cleared(_floor)
	GameState.run = {"speed": float(GameState.profile["settings"].get("speed", 1.0)), "auto": auto,
			"repeat": int(GameState.run.get("repeat", 1)), "repeat_left": int(GameState.run.get("repeat", 1)) if auto else 1,
			"pick": GameState.profile["settings"].get("pick", "character"), "results": []}
	GameState.current_floor = _floor
	_save()
	# 드래곤 층에 처음 들어갈 때 입장 영상 (config/intro_dragon_<층>.json이 있는 층만)
	var intro: String = "res://config/intro_dragon_%d.json" % _floor
	if FileAccess.file_exists(intro) and GameState.get_flag("intro_seen_%d" % _floor) == "":
		GameState.set_flag("intro_seen_%d" % _floor, "1")
		_save()
		TutorialVideo.play_then(get_tree(), FLOOR_SCENE, intro)
		return
	if ResourceLoader.load_threaded_get_status(FLOOR_SCENE) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(FLOOR_SCENE) as PackedScene)
	else:
		get_tree().change_scene_to_file(FLOOR_SCENE)


# ---------------------------------------------------------------- 출진 배치 칸 (3×3, 2026-11-27)
# 대기 캐릭터(또는 칸의 캐릭터)를 눌러 고른 뒤 원하는 칸을 누르면 그 자리에 들어감. 세로줄 = 1·2·3열.

const CELL_SIZE: Vector2 = Vector2(78, 32)   # 이름·등급 두 줄이 들어가는 높이 (빈 칸도 같은 높이)


func _build_formation(box: VBoxContainer) -> void:
	var roster: Array = GameState.profile["roster"]
	var grid: Array = Collection.formation_grid()
	box.add_child(UiKit.label(tr("SORTIE_ROSTER") % [roster.size(), int(DataDB.get_tuning()["party"]["max_members"])], 9, UiKit.FOCUS))
	var cols: HBoxContainer = UiKit.hbox(3)
	box.add_child(cols)
	var first: Button = null
	for r: int in Collection.GRID_CELLS:
		var col: VBoxContainer = UiKit.vbox(2)
		cols.add_child(col)
		var head: Label = UiKit.label(tr("ROW_ROLE_%d" % (r + 1)), 7, UiKit.DIM)
		head.custom_minimum_size = Vector2(CELL_SIZE.x, 0)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(head)
		for k: int in Collection.GRID_CELLS:
			var uid: int = int(grid[r][k])
			var b: Button
			if uid == 0:
				b = UiKit.button(tr("SORTIE_EMPTY"), _press_cell.bind(r + 1, k), CELL_SIZE)
				b.add_theme_color_override("font_color", UiKit.DIM)
				b.add_theme_stylebox_override("normal", UiKit.frame_box(Color(0.7, 0.7, 0.75, 0.75)))
			else:
				var c: Dictionary = Collection.char_by_uid(uid)
				var leader: bool = not roster.is_empty() and int(roster[0]) == uid
				b = _cell_button(c, leader, _press_cell.bind(r + 1, k))
				if uid == _sel_uid:
					b.add_theme_stylebox_override("normal", UiKit.frame_box(Color(1.5, 1.3, 0.75)))
			col.add_child(b)
			if first == null:
				first = b
	# 고른 캐릭터: 리더로 · 빼기 · 성향
	var act: HBoxContainer = UiKit.hbox(3)
	box.add_child(act)
	var sel: Dictionary = Collection.char_by_uid(_sel_uid) if _sel_uid != 0 else {}
	if sel.is_empty():
		act.add_child(UiKit.label(tr("SORTIE_GRID_HINT"), 7, UiKit.DIM))
	else:
		act.add_child(UiKit.label(tr("SORTIE_SELECTED") % Collection.char_name(sel["id"]), 7, UiKit.FOCUS))
		if roster.has(_sel_uid):
			act.add_child(UiKit.button(tr("SORTIE_LEADER"), _make_leader, Vector2(36, 16)))
			act.add_child(UiKit.button(tr("SORTIE_REMOVE"), _remove_selected, Vector2(30, 16)))
			# AI 성향 (기획서 2-7): 눌러서 공격형 → 방어형 → 지원형
			var sb: Button = UiKit.button(tr("STANCE_" + Collection.stance_of(sel).to_upper()), _cycle_stance.bind(_sel_uid), Vector2(48, 16))
			sb.tooltip_text = tr("STANCE_HINT")
			act.add_child(sb)
	# 대기 캐릭터 (명단에 없는 캐릭터)
	var bench: VBoxContainer = UiKit.vbox(1)
	var sc: ScrollContainer = UiKit.scroll(Vector2(240, 52))
	sc.add_child(bench)
	box.add_child(sc)
	for c: Dictionary in _sorted_chars():
		if roster.has(int(c["uid"])):
			continue
		var bb: Button = UiKit.button("%s  %s  Lv%d" % [Collection.char_name(c["id"]), Grades.label_of(c, false), int(c["level"])],
				_pick_bench.bind(int(c["uid"])), Vector2(230, 14))
		bb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiKit.row_style(bb, int(c["uid"]) == _sel_uid)
		if int(c["uid"]) == _sel_uid:
			bb.add_theme_color_override("font_color", UiKit.FOCUS)
		bench.add_child(bb)


## 출진 칸 (2026-12-06): 금테·청동테 얼굴 + 이름 + 등급(색)·레벨, 리더는 왕관
func _cell_button(c: Dictionary, leader: bool, on_press: Callable) -> Button:
	var b: Button = UiKit.button("", on_press, CELL_SIZE)
	b.tooltip_text = Collection.char_name(c["id"])
	var face: Control = UiKit.portrait_slot(Collection.art_id(c), 26, leader)
	face.position = Vector2(3, 3)
	b.add_child(face)
	var n: Label = UiKit.label(Collection.char_name(c["id"]), 7, UiKit.TEXT)
	n.position = Vector2(30, 3)
	n.size = Vector2(CELL_SIZE.x - 33, 12)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(n)
	var g: Label = UiKit.label("%s Lv%d" % [Grades.label_of(c, false), int(c["level"])], 7, Grades.color(String(c["grade"])))
	g.position = Vector2(30, 15)
	g.size = Vector2(CELL_SIZE.x - 33, 12)
	g.clip_text = true
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(g)
	if Advance.is_advanced(c):   # 전직 갈래 문장 (얼굴 오른쪽 아래)
		var em: BranchEmblem = BranchEmblem.make(Advance.of(c), 9.0)
		em.position = Vector2(22, 20)
		b.add_child(em)
	if leader:
		var crown: TextureRect = UiKit.icon(UiKit.FRAME_DIR + "icon_crown.png", 11.0)
		crown.position = Vector2(-2, -4)
		b.add_child(crown)
	return b


func _pick_bench(uid: int) -> void:
	_sel_uid = 0 if _sel_uid == uid else uid
	_refresh()


## 칸 누르기: 고른 캐릭터가 있으면 그 칸에 넣고, 없으면 칸의 캐릭터를 고름 (같은 칸을 다시 누르면 고르기 취소)
func _press_cell(row: int, cell: int) -> void:
	var occ: int = int(Collection.formation_grid()[row - 1][cell])
	if _sel_uid == 0 or _sel_uid == occ:
		_sel_uid = 0 if _sel_uid == occ else occ
		_refresh()
		return
	var err: String = Collection.place_in_grid(_sel_uid, row, cell)
	if err != "":
		_say(tr(err))
		return
	_sel_uid = 0
	AudioBus.sfx("ui_select")
	_save()   # 출진 명단을 바꾼 뒤 자동 저장
	_refresh()


func _make_leader() -> void:
	Collection.make_leader(_sel_uid)
	_save()
	_refresh()


func _remove_selected() -> void:
	GameState.profile["roster"].erase(_sel_uid)
	_sel_uid = 0
	_save()
	_refresh()


func _sorted_chars() -> Array:
	var list: Array = GameState.profile["chars"].duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if Grades.rank(a) != Grades.rank(b):
			return Grades.rank(a) > Grades.rank(b)
		if Collection.is_sub(a["id"]) != Collection.is_sub(b["id"]):
			return not Collection.is_sub(a["id"])
		if int(a["level"]) != int(b["level"]):
			return int(a["level"]) > int(b["level"])
		return String(a["id"]) < String(b["id"]))
	return list


func _result_summary() -> String:
	var counts: Dictionary = {}
	for c: Dictionary in GameState.run["results"]:
		if c["type"] == "shards":
			var sk: String = tr("MYTHIC_SHARDS_SUM") % tr("SET_" + String(c["set"]).to_upper())
			counts[sk] = int(counts.get(sk, 0)) + int(c["amount"])
			continue
		if c["type"] == "material":
			var mk: String = tr("ITEM_" + String(c["id"]).to_upper())
			counts[mk] = int(counts.get(mk, 0)) + int(c["amount"])
			continue
		var key: String = c["type"] if not c["type"] in ["character", "equip"] else "%s_%s" % [c["type"], c["grade"]]
		counts[key] = int(counts.get(key, 0)) + 1
	var parts: Array[String] = []
	for k: String in counts:
		parts.append("%s ×%d" % [k, counts[k]])
	var reason: String = GameState.run.get("stop_reason", "RESULT_DONE")
	return tr(reason) + " — " + ", ".join(parts)


# ---------------------------------------------------------------- 캐릭터

func _build_chars() -> void:
	var h: HBoxContainer = UiKit.hbox(10)
	_content.add_child(h)
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(230, 280))
	sc.add_child(list)
	h.add_child(sc)
	var chars: Array = _sorted_chars()
	if _char_uid == 0 and not chars.is_empty():
		_char_uid = int(chars[0]["uid"])
	var focus: Button = null
	for c: Dictionary in chars:
		var in_roster: bool = GameState.profile["roster"].has(int(c["uid"]))
		var b: Button = _char_row(c, _select_char.bind(int(c["uid"])), in_roster)
		list.add_child(b)
		if int(c["uid"]) == _char_uid:
			focus = b
	list.add_child(UiKit.label(tr("CHARS_COUNT") % [Collection.inventory_count(), int(DataDB.get_tuning()["progression"]["inventory_cap"])], 7, UiKit.DIM))
	var detail: VBoxContainer = UiKit.vbox(3)
	detail.custom_minimum_size = Vector2(370, 0)
	h.add_child(detail)
	var c2: Dictionary = Collection.char_by_uid(_char_uid)
	if c2.is_empty():
		return
	if _picker == "equip_slot":
		_build_equip_picker(detail, c2, String(_picker_arg))
		return
	if _picker == "advance":
		_build_advance_picker(detail, c2)
		return
	_char_detail(detail, c2)
	if focus != null and _picker == "":
		focus.grab_focus.call_deferred()


func _char_row(c: Dictionary, on_press: Callable, in_roster: bool) -> Button:
	var b: Button = UiKit.button("", on_press, Vector2(222, 26))
	var row: HBoxContainer = UiKit.hbox(4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.position = Vector2(3, 1)
	var icon: TextureRect = UiKit.char_icon(Collection.art_id(c), 24)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var name: Label = UiKit.label(("★ " if in_roster else "") + Collection.char_name(c["id"]), 8)
	name.custom_minimum_size = Vector2(100, 0)
	row.add_child(name)
	row.add_child(UiKit.grade_badge(c["grade"], false, int(c.get("stars", 0))))
	row.add_child(UiKit.label("Lv%d" % int(c["level"]), 8, UiKit.DIM))
	if Advance.is_advanced(c):   # 전직 갈래 문장
		row.add_child(BranchEmblem.make(Advance.of(c), 10.0))
	b.add_child(row)
	return b


func _select_char(uid: int) -> void:
	_char_uid = uid
	_picker = ""
	_confirm_dismantle = 0
	_refresh()


func _char_detail(box: VBoxContainer, c: Dictionary) -> void:
	var top: HBoxContainer = UiKit.hbox(8)
	box.add_child(top)
	top.add_child(UiKit.char_icon(Collection.art_id(c), 64))
	var info: VBoxContainer = UiKit.vbox(2)
	top.add_child(info)
	info.add_child(UiKit.label(Collection.char_name(c["id"]) + ("  " + tr("CHAR_SUB_TAG") if Collection.is_sub(c["id"]) else ""), 11))
	info.add_child(UiKit.grade_badge(c["grade"], false, int(c.get("stars", 0))))
	if Advance.is_advanced(c):   # 전직 갈래 이름 + 문장
		var adv_row: HBoxContainer = UiKit.hbox(3)
		adv_row.add_child(BranchEmblem.make(Advance.of(c), 10.0))
		adv_row.add_child(UiKit.label(tr("ADV_" + Advance.of(c).to_upper()), 8, Color(0.75, 0.9, 1.0)))
		info.add_child(adv_row)
	info.add_child(UiKit.label(tr("CHAR_LEVEL") % [int(c["level"]), Grades.level_cap(c["grade"])], 8))
	info.add_child(UiKit.bar(float(c["exp"]) / float(Collection.level_need(int(c["level"]))), 120, Color(0.4, 0.8, 1)))
	info.add_child(UiKit.label(tr("CHAR_FUSION"), 8, UiKit.DIM))   # 합성치는 숫자 없이 막대로만
	info.add_child(UiKit.bar(float(c["fusion"]), 120, Grades.color(Grades.from_step(Grades.step(c["grade"]) + 1))))
	# 패시브 (기획서 1-6): 직업 캐릭터만, 해금 레벨 전엔 잠김 표시
	if not Collection.is_sub(c["id"]):
		for row: Dictionary in DataDB.get_table("skills"):
			if row["class"] == c["id"] and row["slot"] == "passive":
				var pid: String = String(row["id"]).to_upper()
				var text: String = tr("CHAR_PASSIVE") % [tr("SKILL_" + pid), tr("PASSIVE_DESC_" + pid)]
				var open: bool = int(c["level"]) >= int(row["unlock_level"])
				if not open:
					text += " " + tr("CHAR_PASSIVE_LOCKED") % int(row["unlock_level"])
				var pl: Label = UiKit.label(text, 7, Color(0.6, 1, 0.7) if open else UiKit.DIM)
				pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				pl.custom_minimum_size.x = 230
				info.add_child(pl)
				if Advance.is_advanced(c):   # 전직 패시브 (기본 패시브와 같이 열림)
					var aid: String = Advance.of(c).to_upper()
					var al: Label = UiKit.label(tr("CHAR_PASSIVE") % [tr("SKILL_" + _adv_passive_id(Advance.of(c)).to_upper()), tr("ADV_PASSIVE_DESC_" + aid)]
							+ ("" if open else " " + tr("CHAR_PASSIVE_LOCKED") % int(row["unlock_level"])), 7, Color(0.75, 0.9, 1.0) if open else UiKit.DIM)
					al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					al.custom_minimum_size.x = 230
					info.add_child(al)
	var build: Dictionary = Collection.member_build(c)
	var s: Dictionary = Combat.member_stats(DataDB.get_row("class_base_stats", "class", build["class"]), build)
	box.add_child(UiKit.label(tr("CHAR_STATS") % [int(s["max_hp"]), int(s["max_mp"]), roundi(s["phys_attack"]),
			roundi(s["magic_attack"]), roundi(s["defense"]), s["crit_rate"] * 100.0], 8))
	var counts: Dictionary = Mythic.set_counts(build)
	for set_id: String in counts:
		var wl: String = tr("MYTHIC_WORN") % [tr("SET_" + set_id.to_upper()), int(counts[set_id]), Mythic.SLOTS.size()]
		if int(counts[set_id]) < Mythic.min_pieces():
			wl += "  " + tr("MYTHIC_NO_EFFECT")   # 1부위는 효과 없음 (보고서 4장 7번)
		box.add_child(UiKit.label(wl, 8, Grades.color("SSS")))
	if counts.size() >= 2:
		var ml: Label = UiKit.label(tr("MYTHIC_MIXED"), 7, Color(1, 0.6, 0.4))
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.custom_minimum_size = Vector2(360, 0)
		box.add_child(ml)
	for slot: String in Collection.SLOTS:
		var it: Dictionary = Collection.equipped(int(c["uid"]), slot)
		var text: String = tr("SLOT_" + slot.to_upper()) + ": " + (tr("SLOT_EMPTY") if it.is_empty() else
				"%s  %s  +%d" % [Collection.item_name(it), Grades.label_of(it, true), int(it["enh"])])
		var b: Button = UiKit.button(text, _open_equip_picker.bind(slot), Vector2(360, 18))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(b)
		if not it.is_empty() and EquipOptions.line(it) != "":
			var ol: Label = UiKit.label(EquipOptions.line(it), 7, UiKit.DIM)
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 신화는 옵션 4개 + 고유 효과라 길어짐
			ol.custom_minimum_size = Vector2(360, 0)
			box.add_child(ol)
	var row: HBoxContainer = UiKit.hbox(6)
	box.add_child(row)
	var in_roster: bool = GameState.profile["roster"].has(int(c["uid"]))
	row.add_child(UiKit.button(tr("CHAR_ROSTER_OUT" if in_roster else "CHAR_ROSTER_IN"), _toggle_roster.bind(int(c["uid"])), Vector2(120, 18)))
	if not Collection.is_sub(String(c["id"])):   # 전직 (S등급부터, 전직기획 1장)
		row.add_child(UiKit.button(tr("ADV_RE_BUTTON" if Advance.is_advanced(c) else "ADV_BUTTON"), _open_advance_picker, Vector2(60, 18)))
	var dis_text: String = tr("CHAR_DISMANTLE_CONFIRM") % Grades.dismantle_gold(c["grade"]) if _confirm_dismantle == int(c["uid"]) else tr("CHAR_DISMANTLE")
	row.add_child(UiKit.button(dis_text, _dismantle_char.bind(int(c["uid"])), Vector2(170, 18)))


# ---------------------------------------------------------------- 전직 (전직기획 v1)

func _open_advance_picker() -> void:
	_picker = "advance"
	_advance_pick = ""
	_refresh()


func _adv_passive_id(adv_id: String) -> String:
	for s: Dictionary in DataDB.get_advance_skills(adv_id):
		if s["slot"] == "passive_adv":
			return String(s["id"])
	return ""


## 두 갈래 비교 카드: 이름·역할·거리, 주 능력치·보정, 바뀌는 스킬, 전직 패시브, 전직(재전직) 버튼
func _build_advance_picker(box: VBoxContainer, c: Dictionary) -> void:
	var readv: bool = Advance.is_advanced(c)
	box.add_child(UiKit.label(tr("ADV_RE_TITLE" if readv else "ADV_TITLE") % Collection.char_name(c["id"]), 10, UiKit.FOCUS))
	var cost: String = tr("ADV_RE_COST") % [UiKit.num(Advance.readvance_gold()), tr("ITEM_" + Advance.readvance_item().to_upper()),
			Advance.readvance_item_count(), Advance.material_count(Advance.readvance_item())] if readv else tr("ADV_COST") % [UiKit.num(Advance.gold_cost()), Advance.required_grade(), Advance.required_level()]
	box.add_child(UiKit.label(cost, 7, UiKit.DIM))
	if readv:
		box.add_child(UiKit.label(tr("ADV_RE_WARN"), 7, Color(1, 0.55, 0.4)))
	var cards: HBoxContainer = UiKit.hbox(6)
	box.add_child(cards)
	var focus: Button = null
	for row: Dictionary in Advance.branches(c):
		var b: Button = _advance_card(cards, c, row, readv)
		if focus == null and not b.disabled:
			focus = b
	box.add_child(UiKit.button(tr("ADV_BACK"), _close_picker, Vector2(80, 16)))
	if focus != null:
		focus.grab_focus.call_deferred()


func _advance_card(parent: HBoxContainer, c: Dictionary, row: Dictionary, readv: bool) -> Button:
	var adv_id: String = String(row["id"])
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.frame_box(Color(0.9, 0.95, 1.2) if Advance.of(c) == adv_id else Color.WHITE, 2))
	panel.custom_minimum_size = Vector2(176, 0)
	parent.add_child(panel)
	var v: VBoxContainer = UiKit.vbox(1)
	panel.add_child(v)
	var head: HBoxContainer = UiKit.hbox(3)
	head.add_child(BranchEmblem.make(adv_id, 12.0))
	head.add_child(UiKit.label(tr("ADV_" + adv_id.to_upper()), 10, Color(0.75, 0.9, 1.0)))
	v.add_child(head)
	var range_txt: String = tr("BAND_" + String(row["band"]).to_upper())
	if String(row.get("range", "")) != "":
		range_txt += " %s" % String(row["range"])
	v.add_child(UiKit.label(tr("CLASS_ROLE_LINE") % [range_txt, tr("ADV_ROLE_" + adv_id.to_upper())], 7))
	var mains: PackedStringArray = []
	for s: String in String(row["main_stats"]).split("|"):
		mains.append(tr("STAT_" + s.to_upper()))
	v.add_child(UiKit.label(tr("ADV_MAIN_STATS") % " · ".join(mains), 7, UiKit.FOCUS))
	var bonuses: PackedStringArray = []
	for k: String in Combat.advance_bonus(row):
		var val: float = float(Combat.advance_bonus(row)[k])
		var vs: String = "×%.1f" % val if k == "part_break_mult" else ("%+d%%" % roundi(val * 100.0))
		bonuses.append(tr("ADV_BONUS_" + k.to_upper()) % vs)
	v.add_child(UiKit.label(", ".join(bonuses), 7, Color(0.6, 1, 0.7)))
	v.add_child(UiKit.label(tr("ADV_SKILLS"), 7, UiKit.DIM))
	for s: Dictionary in DataDB.get_advance_skills(adv_id):
		var slot: String = String(s["slot"])
		var line: String = tr("SKILL_" + String(s["id"]).to_upper())
		if slot == "passive_adv":
			line = tr("ADV_SLOT_PASSIVE") % [line, tr("ADV_PASSIVE_DESC_" + adv_id.to_upper())]
		else:
			if String(s.get("coef", "")) != "":
				var hits: int = int(s["hits"]) if String(s.get("hits", "")) != "" else 1
				line += "  %s%%" % String(s["coef"]) + (" ×%d" % hits if hits > 1 else "")
			line = tr("ADV_SLOT_" + slot.to_upper()) + " " + line
		v.add_child(UiKit.label(line, 7))
	UiKit.wrap_labels(v, 156)
	var reason: String = Advance.can_readvance(c, adv_id) if readv else Advance.can_advance(c, adv_id)
	var text: String
	if readv and Advance.of(c) == adv_id:
		text = tr("ADV_CURRENT")
	elif _advance_pick == adv_id:
		text = tr("ADV_RE_CONFIRM" if readv else "ADV_CONFIRM")
	else:
		text = tr("ADV_RE_DO" if readv else "ADV_DO")
	var b: Button = UiKit.button(text, _press_advance.bind(int(c["uid"]), adv_id), Vector2(156, 18))
	b.disabled = reason != ""
	v.add_child(b)
	if reason != "" and not (readv and Advance.of(c) == adv_id):
		v.add_child(UiKit.label(Advance.reason_text(reason), 7, Color(1, 0.6, 0.4)))
	return b


func _close_picker() -> void:
	_picker = ""
	_advance_pick = ""
	_refresh()


## 한 번 누르면 확인, 한 번 더 누르면 전직 (재전직은 레벨 1 경고가 버튼에 뜸)
func _press_advance(uid: int, adv_id: String) -> void:
	var c: Dictionary = Collection.char_by_uid(uid)
	if c.is_empty():
		return
	if _advance_pick != adv_id:
		_advance_pick = adv_id
		_refresh()
		return
	var readv: bool = Advance.is_advanced(c)
	var reason: String = Advance.readvance(c, adv_id) if readv else Advance.advance(c, adv_id)
	_advance_pick = ""
	if reason != "":
		_say(Advance.reason_text(reason))
		_refresh()
		return
	_say(tr("ADV_RE_DONE" if readv else "ADV_DONE") % [Collection.char_name(c["id"]), tr("ADV_" + adv_id.to_upper())])
	AudioBus.sfx("level_up")
	_picker = ""
	_save()
	_refresh()
	_advance_fx(adv_id)


## 전직 연출: 화면 가운데 빛기둥 + 갈래 문장이 커졌다 사라짐 (그림 없이 코드로)
func _advance_fx(adv_id: String) -> void:
	var col: Color = Color.html(String(DataDB.get_tuning().get("advance", {}).get("emblem_colors", {}).get(adv_id, "ffffff")))
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	var vp: Vector2 = get_viewport_rect().size
	var pillar: ColorRect = ColorRect.new()
	pillar.color = Color(col.r, col.g, col.b, 0.0)
	pillar.size = Vector2(60, vp.y)
	pillar.position = Vector2(vp.x * 0.5 - 30, 0)
	pillar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(pillar)
	var em: BranchEmblem = BranchEmblem.make(adv_id, 48.0)
	em.position = vp * 0.5 - Vector2(24, 24)
	em.pivot_offset = Vector2(24, 24)
	em.scale = Vector2(0.2, 0.2)
	layer.add_child(em)
	var name_l: Label = UiKit.label(tr("ADV_" + adv_id.to_upper()), 14, UiKit.FOCUS)
	name_l.position = vp * 0.5 + Vector2(-80, 30)
	name_l.size = Vector2(160, 20)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(name_l)
	var tw: Tween = create_tween()
	tw.tween_property(pillar, "color:a", 0.55, 0.25)
	tw.parallel().tween_property(em, "scale", Vector2(1.2, 1.2), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(em, "scale", Vector2.ONE, 0.15)
	tw.tween_interval(0.7)
	tw.tween_property(layer, "modulate:a", 0.0, 0.5)
	tw.tween_callback(layer.queue_free)


func _toggle_roster(uid: int) -> void:
	var roster: Array = GameState.profile["roster"]
	if roster.has(uid):
		roster.erase(uid)
	elif Collection.roster_same_char(uid, roster) != 0:
		_say(tr("SORTIE_SAME_CHAR"))
		return
	elif roster.size() < int(DataDB.get_tuning()["party"]["max_members"]):
		roster.append(uid)
	else:
		_say(tr("SORTIE_FULL"))
		return
	_save()
	_refresh()


func _dismantle_char(uid: int) -> void:
	# 실수로 지우지 않게 두 번 눌러야 분해
	if _confirm_dismantle != uid:
		_confirm_dismantle = uid
		_refresh()
		return
	if GameState.profile["chars"].size() <= 1:
		_say(tr("CHAR_LAST"))
		return
	var gold: int = Fusion.dismantle(Collection.char_by_uid(uid), true)
	_say(tr("DISMANTLED") % gold)
	_char_uid = 0
	_confirm_dismantle = 0
	_save()
	_refresh()


func _open_equip_picker(slot: String) -> void:
	_picker = "equip_slot"
	_picker_arg = slot
	_refresh()


func _build_equip_picker(box: VBoxContainer, c: Dictionary, slot: String) -> void:
	box.add_child(UiKit.label(tr("EQUIP_PICK") % tr("SLOT_" + slot.to_upper()), 9, UiKit.FOCUS))
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(370, 250))
	sc.add_child(list)
	box.add_child(sc)
	var cur: Dictionary = Collection.equipped(int(c["uid"]), slot)
	var first: Button = UiKit.button(tr("EQUIP_REMOVE"), _equip.bind(int(c["uid"]), -int(cur.get("uid", 0)) if not cur.is_empty() else 0), Vector2(360, 16))
	list.add_child(first)
	for it: Dictionary in GameState.profile["items"]:
		if Collection.item_slot(it["kind"]) != slot or not Collection.can_equip(c, it):
			continue
		var owner_text: String = ""
		if int(it.get("owner", 0)) != 0:
			var o: Dictionary = Collection.char_by_uid(int(it["owner"]))
			owner_text = "  (" + Collection.char_name(o.get("id", "?")) + ")"
		var b: Button = UiKit.button("%s  %s  +%d%s%s" % [Collection.item_name(it), Grades.label_of(it, true), int(it["enh"]), owner_text,
				_set_tag(int(c["uid"]), slot, it)], _equip.bind(int(c["uid"]), int(it["uid"])), Vector2(360, 18))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = load(Collection.item_icon(it)) if ResourceLoader.exists(Collection.item_icon(it)) else null
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 14)
		list.add_child(b)
	first.grab_focus.call_deferred()


## 장비 고르기 목록: 이걸 끼면 신화 세트가 섞이거나 세트 효과가 줄어드는지 (보고서 4장 7번)
func _set_tag(char_uid: int, slot: String, it: Dictionary) -> String:
	var before: Dictionary = Mythic.worn_counts(char_uid)
	var after: Dictionary = Mythic.worn_counts(char_uid, slot, it)
	if before.is_empty() and after.is_empty():
		return ""
	if after.size() >= 2:
		return "  " + tr("EQUIP_SET_MIX")
	if Mythic.set_power(after) < Mythic.set_power(before):
		return "  " + tr("EQUIP_SET_WEAKER")
	return ""


## item_uid > 0: 장착, < 0: 그 장비 빼기, 0: 아무것도
func _equip(char_uid: int, item_uid: int) -> void:
	if item_uid > 0:
		Collection.equip(char_uid, item_uid)
	elif item_uid < 0:
		Collection.unequip(-item_uid)
	_picker = ""
	_save()
	_refresh()


# ---------------------------------------------------------------- 합성

func _build_fusion() -> void:
	var v: VBoxContainer = UiKit.vbox(4)
	_content.add_child(v)
	var modes: HBoxContainer = UiKit.hbox(4)
	v.add_child(modes)
	var b1: Button = UiKit.button(tr("FUSION_CHARS"), _fusion_mode.bind(false), Vector2(80, 16))
	var b2: Button = UiKit.button(tr("FUSION_ITEMS"), _fusion_mode.bind(true), Vector2(80, 16))
	var b3: Button = UiKit.button(tr("FUSION_MYTHIC"), _fusion_mythic_mode, Vector2(80, 16))
	modes.add_child(b1)
	modes.add_child(b2)
	modes.add_child(b3)
	for mb: Button in [b1, b2, b3]:
		mb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # 도움말이 두 줄이어도 버튼은 그대로
	(b3 if _fusion_mythic else (b2 if _fusion_items else b1)).add_theme_color_override("font_color", UiKit.FOCUS)
	if _fusion_mythic:
		_build_mythic(v, b3)
		return
	var help: Label = UiKit.label(tr("FUSION_HELP"), 7, UiKit.DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(330, 0)
	modes.add_child(help)
	var h: HBoxContainer = UiKit.hbox(10)
	v.add_child(h)
	# 대상 목록
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(230, 260))
	sc.add_child(list)
	h.add_child(sc)
	var targets: Array = GameState.profile["items"] if _fusion_items else _sorted_chars()
	var focus: Button = null
	for e: Dictionary in targets:
		var b: Button
		if _fusion_items:
			b = UiKit.button("%s  %s  +%d" % [Collection.item_name(e), Grades.label_of(e, true), int(e["enh"])],
					_fusion_select.bind(int(e["uid"])), Vector2(222, 18))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		else:
			b = _char_row(e, _fusion_select.bind(int(e["uid"])), GameState.profile["roster"].has(int(e["uid"])))
		list.add_child(b)
		if int(e["uid"]) == _fusion_target:
			focus = b
	# 오른쪽: 대상 정보 + 재료
	var right: VBoxContainer = UiKit.vbox(3)
	right.custom_minimum_size = Vector2(370, 0)
	h.add_child(right)
	var target: Dictionary = Collection.item_by_uid(_fusion_target) if _fusion_items else Collection.char_by_uid(_fusion_target)
	if target.is_empty():
		right.add_child(UiKit.label(tr("FUSION_PICK_TARGET"), 9, UiKit.DIM))
		if focus == null and list.get_child_count() > 0:
			(list.get_child(0) as Button).grab_focus.call_deferred()
		return
	var name: String = Collection.item_name(target) if _fusion_items else Collection.char_name(target["id"])
	var head: HBoxContainer = UiKit.hbox(6)
	right.add_child(head)
	head.add_child(UiKit.label(name, 10))
	head.add_child(UiKit.grade_badge(target["grade"], _fusion_items, int(target.get("stars", 0))))
	if _fusion_items:
		head.add_child(UiKit.label(tr("ITEM_ENH") % [int(target["enh"]), Grades.enhance_cap(target["grade"])], 8, UiKit.DIM))
		if EquipOptions.line(target) != "":
			var ol: Label = UiKit.label(EquipOptions.line(target), 7, UiKit.DIM)
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ol.custom_minimum_size = Vector2(360, 0)
			right.add_child(ol)
	else:
		head.add_child(UiKit.label(tr("CHAR_LEVEL") % [int(target["level"]), Grades.level_cap(target["grade"])], 8, UiKit.DIM))
	right.add_child(UiKit.label(tr("CHAR_FUSION"), 8))
	right.add_child(UiKit.bar(float(target["fusion"]), 200, Grades.color(Grades.from_step(Grades.step(target["grade"]) + 1))))
	# 남은 장수 힌트 + 같은 것 자동 합성 (2026-11-27 플레이 테스트 4장 5·6번)
	var need: int = Fusion.same_needed(target, not _fusion_items)
	if need > 0:
		var auto_row: HBoxContainer = UiKit.hbox(6)
		right.add_child(auto_row)
		auto_row.add_child(UiKit.label(tr("FUSION_HINT_ITEM" if _fusion_items else "FUSION_HINT_CHAR") % need, 7, UiKit.DIM))
		var plan: Dictionary = Fusion.auto_plan(target, not _fusion_items)
		var n: int = (plan["uids"] as Array).size()
		var at: String = tr("FUSION_AUTO_CONFIRM") % [n, UiKit.num(int(plan["cost"]))] if _confirm_auto 				else tr("FUSION_AUTO") % n
		var ab: Button = UiKit.button(at, _auto_fusion, Vector2(150, 16))
		ab.disabled = n == 0
		if n == 0:
			ab.tooltip_text = tr("FUSION_AUTO_NONE")
		auto_row.add_child(ab)
	# 경험치팩
	var packs: HBoxContainer = UiKit.hbox(4)
	right.add_child(packs)
	packs.add_child(UiKit.label(tr("FUSION_PACKS"), 8, UiKit.DIM))
	for size: String in ["S", "M", "L"]:
		var key: String = ("equip_" if _fusion_items else "char_") + size
		var n: int = int(GameState.profile["packs"].get(key, 0))
		var pb: Button = UiKit.button(tr("PACK_SIZE_" + size) + " ×%d" % n, _use_pack.bind(key), Vector2(70, 16))
		var useful: bool = Fusion.can_use_pack(target, not _fusion_items)
		pb.tooltip_text = tr("PACK_EXP_TIP") % [tr("PACK_" + key.to_upper()), UiKit.num(Fusion.pack_exp(key))] if useful else tr("PACK_AT_CAP_ITEM" if _fusion_items else "PACK_AT_CAP_CHAR")
		pb.disabled = n <= 0 or not useful
		packs.add_child(pb)
	right.add_child(UiKit.label(tr("FUSION_MATERIALS"), 8, UiKit.FOCUS))
	var mats: VBoxContainer = UiKit.vbox(2)
	var msc: ScrollContainer = UiKit.scroll(Vector2(370, 150))
	msc.add_child(mats)
	right.add_child(msc)
	var any: bool = false
	var pool: Array = GameState.profile["items"] if _fusion_items else GameState.profile["chars"]
	for m: Dictionary in pool:
		if int(m["uid"]) == _fusion_target:
			continue
		var pv: Dictionary = Fusion.preview(target, m, not _fusion_items)
		if not pv["ok"]:
			continue
		var mname: String = Collection.item_name(m) if _fusion_items else Collection.char_name(m["id"])
		var used: String = ""
		if not _fusion_items and GameState.profile["roster"].has(int(m["uid"])):
			used = " ★"
		elif _fusion_items and int(m.get("owner", 0)) != 0:
			used = " ⚔"
		var row_text: String = tr("FUSION_ROW") % [mname + used, Grades.label_of(m, _fusion_items), UiKit.num(int(pv["cost"]))]
		if _confirm_fusion == int(m["uid"]):
			row_text = tr("FUSION_ROW_CONFIRM") % (mname + used)
		var b: Button = UiKit.button(row_text, _do_fusion.bind(int(m["uid"])), Vector2(360, 16))
		if _precious_material(target, m):
			b.add_theme_color_override("font_color", UiKit.FOCUS)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		mats.add_child(b)
		any = true
	if not any:
		var cap: String = Fusion.cap_reason(target)
		mats.add_child(UiKit.label(tr(cap) if cap != "" else tr("FUSION_NONE"), 8, UiKit.DIM))
	if focus != null:
		focus.grab_focus.call_deferred()


func _fusion_mode(items: bool) -> void:
	_fusion_items = items
	_fusion_mythic = false
	_fusion_target = 0
	_confirm_fusion = 0
	_confirm_auto = false
	_refresh()


# ---------------------------------------------------------------- 신화 세트 만들기 (기획서 6-2)

func _fusion_mythic_mode() -> void:
	_fusion_mythic = true
	_fusion_target = 0
	_refresh()


func _build_mythic(v: VBoxContainer, focus: Button) -> void:
	if _mythic_class == "":
		_mythic_class = Collection.class_ids()[0]
	var top: HBoxContainer = UiKit.hbox(6)
	v.add_child(top)
	top.add_child(UiKit.button(tr("MYTHIC_CLASS") % Collection.char_name(_mythic_class), _cycle_mythic_class, Vector2(150, 16)))
	top.add_child(UiKit.label(tr("MYTHIC_HELP"), 7, UiKit.DIM))
	for set_id: String in Mythic.available_sets():
		var box: VBoxContainer = UiKit.vbox(2)
		v.add_child(box)
		var head: HBoxContainer = UiKit.hbox(6)
		box.add_child(head)
		head.add_child(UiKit.label(tr("SET_" + set_id.to_upper()), 10, Grades.color("SSS")))
		head.add_child(UiKit.label(tr("MYTHIC_SHARDS") % [Mythic.shards(set_id), Mythic.craft_cost(set_id)], 8))
		head.add_child(UiKit.label(tr("MYTHIC_SOURCE") % Mythic.set_floor(set_id), 7, UiKit.DIM))
		box.add_child(UiKit.label(tr("MYTHIC_SET2") % [FloorInfo.elem_text(Mythic.set_element(set_id)),
				roundi(float(Mythic.cfg()["resist_2set"]) * 100.0)], 8, UiKit.DIM))
		box.add_child(UiKit.label(tr("MYTHIC_SET3") % tr("SET_%s_EFFECT" % set_id.to_upper()), 8, UiKit.DIM))
		var row: HBoxContainer = UiKit.hbox(4)
		box.add_child(row)
		var block: String = Mythic.craft_block(set_id)
		var ring_elem: String = String(Mythic.cfg()["sets"][set_id].get("ring_element", ""))
		for slot: String in Mythic.SLOTS:
			var kind: String = Mythic.kind_for(_mythic_class, slot)
			var b: Button = UiKit.button(tr("MYTHIC_CRAFT") % Collection.item_name({"kind": kind, "element": ring_elem}),
					_craft_mythic.bind(set_id, slot), Vector2(140, 16))
			b.disabled = block != ""
			row.add_child(b)
	focus.grab_focus.call_deferred()


func _cycle_mythic_class() -> void:
	var ids: Array[String] = Collection.class_ids()
	_mythic_class = ids[(ids.find(_mythic_class) + 1) % ids.size()]
	AudioBus.sfx("ui_select")
	_refresh()


func _craft_mythic(set_id: String, slot: String) -> void:
	var block: String = Mythic.craft_block(set_id)
	if block != "":
		_say(tr(block))
		return
	var it: Dictionary = Mythic.craft(set_id, _mythic_class, slot)
	if it.is_empty():
		return
	AudioBus.sfx("ui_select")
	_say(tr("MYTHIC_CRAFTED") % Collection.item_name(it))
	_save()
	_refresh()


func _fusion_select(uid: int) -> void:
	_fusion_target = uid
	_confirm_fusion = 0
	_confirm_auto = false
	_refresh()


func _precious_material(target: Dictionary, mat: Dictionary) -> bool:
	return Fusion.is_precious(target, mat, not _fusion_items)


## 같은 것 자동 합성: 첫 번째는 장수·금화를 보여 주고, 두 번째에 실행
func _auto_fusion() -> void:
	var target: Dictionary = Collection.item_by_uid(_fusion_target) if _fusion_items else Collection.char_by_uid(_fusion_target)
	if target.is_empty():
		return
	if not _confirm_auto:
		_confirm_auto = true
		_refresh()
		return
	_confirm_auto = false
	var r: Dictionary = Fusion.auto_apply(target, not _fusion_items)
	if int(r["count"]) == 0:
		_say(tr("FUSION_AUTO_NONE"))
	elif r["star_up"]:
		_say(tr("FUSION_STAR_UP") % Grades.label_of(target, _fusion_items))
	elif r["grade_up"]:
		_say(tr("FUSION_GRADE_UP") % Grades.label_of(target, _fusion_items))
	else:
		_say(tr("FUSION_AUTO_DONE") % int(r["count"]))
	_save()
	_refresh()


func _do_fusion(material_uid: int) -> void:
	var target: Dictionary = Collection.item_by_uid(_fusion_target) if _fusion_items else Collection.char_by_uid(_fusion_target)
	var mat: Dictionary = Collection.item_by_uid(material_uid) if _fusion_items else Collection.char_by_uid(material_uid)
	if target.is_empty() or mat.is_empty():
		return
	if _precious_material(target, mat) and _confirm_fusion != material_uid:
		_confirm_fusion = material_uid
		_refresh()
		return
	_confirm_fusion = 0
	var r: Dictionary = Fusion.apply(target, mat, not _fusion_items)
	if not r["ok"]:
		_say(tr(r["reason"]))
		return
	if r["star_up"]:
		_say(tr("FUSION_STAR_UP") % Grades.label_of(target, _fusion_items))
	else:
		_say(tr("FUSION_GRADE_UP") % Grades.label_of(target, _fusion_items) if r["grade_up"] else tr("FUSION_DONE"))
	_save()   # 합성 직후 자동 저장
	_refresh()


func _use_pack(key: String) -> void:
	var target: Dictionary = Collection.item_by_uid(_fusion_target) if _fusion_items else Collection.char_by_uid(_fusion_target)
	var up: int = Fusion.use_pack(target, not _fusion_items, key)
	if up < 0:
		return
	_say(tr("PACK_USED") % up)
	_save()
	_refresh()


# ---------------------------------------------------------------- 상점

func _build_shop() -> void:
	var v: VBoxContainer = UiKit.vbox(5)
	_content.add_child(v)
	if not Shop.is_open():
		v.add_child(UiKit.label(tr("SHOP_LOCKED"), 10, UiKit.DIM))
		return
	v.add_child(UiKit.label(tr("SHOP_TIER") % Shop.tier(), 9, UiKit.FOCUS))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	v.add_child(grid)
	var first: Button = null
	var stock: Array = Shop.stock()
	for i: int in stock.size():
		var e: Dictionary = stock[i]
		var col: VBoxContainer = UiKit.vbox(2)
		var b: Button = UiKit.card_button(e, _buy.bind(i), Vector2(96, 104))
		b.disabled = e["sold"]
		col.add_child(b)
		col.add_child(UiKit.label(tr("SHOP_SOLD") if e["sold"] else tr("UI_GOLD_AMOUNT") % int(e["price"]), 8,
				UiKit.DIM if e["sold"] else Color(1, 0.85, 0.3)))
		grid.add_child(col)
		if first == null and not e["sold"]:
			first = b
	# 소모품 칸 (강화석 + 무작위, 층을 깰 때마다 바뀜)
	if Consumables.stock().is_empty():
		Consumables.refresh_stock()
	v.add_child(UiKit.label(tr("SHOP_ITEMS"), 8, UiKit.FOCUS))
	var irow: HBoxContainer = UiKit.hbox(4)
	v.add_child(irow)
	var istock: Array = Consumables.stock()
	for i: int in istock.size():
		var e: Dictionary = istock[i]
		var id: String = String(e["id"])
		var ib: Button = UiKit.button("%s\n%s" % [Consumables.item_name(id), tr("SHOP_ITEM_LEFT") % [UiKit.num(Consumables.price(id)), int(e["left"])]],
				_buy_item.bind(i), Vector2(118, 30))
		UiKit.set_consumable_icon(ib, id, 16)
		ib.tooltip_text = Consumables.item_desc(id)
		ib.disabled = int(e["left"]) <= 0
		ib.add_theme_font_size_override("font_size", 8)
		irow.add_child(ib)
	var row: HBoxContainer = UiKit.hbox(8)
	v.add_child(row)
	var r1: Button = UiKit.button(tr("SHOP_RANDOM1") % UiKit.num(Shop.random1_price()), _shop_draw.bind(1), Vector2(180, 20))
	row.add_child(r1)
	row.add_child(UiKit.button(tr("SHOP_RANDOM10") % UiKit.num(Shop.random10_price()), _shop_draw.bind(10), Vector2(180, 20)))
	if not _last_draw.is_empty():
		var parts: Array[String] = []
		for c: Dictionary in _last_draw:
			parts.append("%s(%s)" % [CardRewards.describe(c), c["grade"]])
		var l: Label = UiKit.label(tr("SHOP_GOT") + " " + ", ".join(parts), 7)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(600, 0)
		v.add_child(l)
	(first if first != null else r1).grab_focus.call_deferred()


func _buy(i: int) -> void:
	var err: String = Shop.buy(i)
	_say(tr(err) if err != "" else tr("SHOP_BOUGHT"))
	if err == "":
		_save()   # 구매 직후 자동 저장
	_refresh()


func _buy_item(i: int) -> void:
	var err: String = Consumables.buy(i)
	_say(tr(err) if err != "" else tr("SHOP_BOUGHT"))
	if err == "":
		_save()
	_refresh()


func _shop_draw(times: int) -> void:
	var r: Dictionary = Shop.draw(times)
	if r["error"] != "":
		_say(tr(r["error"]))
		return
	_last_draw = r["cards"]
	_say(tr("SHOP_BOUGHT"))
	_save()
	_refresh()


# ---------------------------------------------------------------- 가방 (소모품·무기 강화)

func _build_items() -> void:
	var v: VBoxContainer = UiKit.vbox(4)
	_content.add_child(v)
	var modes: HBoxContainer = UiKit.hbox(4)
	v.add_child(modes)
	var bu: Button = UiKit.button(tr("ITEMS_MODE_USE"), _items_set_mode.bind("use"), Vector2(80, 16))
	var be: Button = UiKit.button(tr("ITEMS_MODE_ENHANCE"), _items_set_mode.bind("enhance"), Vector2(80, 16))
	modes.add_child(bu)
	modes.add_child(be)
	(be if _items_mode == "enhance" else bu).add_theme_color_override("font_color", UiKit.FOCUS)
	var ready: Array = Consumables.pending_buffs()
	var ready_text: String = tr("ITEM_READY_NONE") % int(Consumables.rule("hunt_per_floor", 3)) if ready.is_empty() 			else tr("ITEM_READY_LIST") % ", ".join(ready.map(func(i: Variant) -> String: return Consumables.item_name(String(i))))
	modes.add_child(UiKit.label(ready_text, 7, UiKit.FOCUS if not ready.is_empty() else UiKit.DIM))
	if _items_mode == "enhance":
		_build_enhance(v)
	else:
		_build_item_use(v)


func _items_set_mode(m: String) -> void:
	_items_mode = m
	_enh_last = ""
	_refresh()


func _build_item_use(v: VBoxContainer) -> void:
	var help: Label = UiKit.label(tr("ITEMS_HELP"), 7, UiKit.DIM)
	v.add_child(help)
	var h: HBoxContainer = UiKit.hbox(10)
	v.add_child(h)
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(220, 240))
	sc.add_child(list)
	h.add_child(sc)
	var owned: Array = Consumables.owned()
	if owned.is_empty() and Consumables.pending_buffs().is_empty():
		list.add_child(UiKit.label(tr("ITEMS_EMPTY"), 8, UiKit.DIM))
	var focus: Button = null
	for e: Dictionary in owned:
		var id: String = String(e["id"])
		var b: Button = UiKit.button("%s  %s  [%s]" % [Consumables.item_name(id), tr("ITEM_COUNT") % int(e["count"]),
				tr("ITEM_CAT_" + Consumables.category(id).to_upper())], _item_select.bind(id), Vector2(212, 18))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiKit.set_consumable_icon(b, id)
		b.tooltip_text = Consumables.item_desc(id)
		list.add_child(b)
		if id == _item_sel:
			focus = b
	# 쓰기로 한 사냥 아이템도 목록에 (0개여도 취소할 수 있게)
	for id: Variant in Consumables.pending_buffs():
		if Consumables.count(String(id)) <= 0:
			var b: Button = UiKit.button("%s  ✓" % Consumables.item_name(String(id)), _item_select.bind(String(id)), Vector2(212, 18))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			UiKit.set_consumable_icon(b, String(id))
			list.add_child(b)
			if String(id) == _item_sel:
				focus = b
	var right: VBoxContainer = UiKit.vbox(3)
	right.custom_minimum_size = Vector2(380, 0)
	h.add_child(right)
	if _item_sel == "" or (Consumables.count(_item_sel) <= 0 and not Consumables.is_pending(_item_sel)):
		_item_sel = ""
		if list.get_child_count() > 0 and list.get_child(0) is Button:
			(list.get_child(0) as Button).grab_focus.call_deferred()
		return
	var id: String = _item_sel
	var head: HBoxContainer = UiKit.hbox(6)
	right.add_child(head)
	head.add_child(UiKit.consumable_icon(id, 32))
	var title: Label = UiKit.label("%s  %s" % [Consumables.item_name(id), tr("ITEM_COUNT") % Consumables.count(id)], 10, UiKit.FOCUS)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var d: Label = UiKit.label(Consumables.item_desc(id), 8)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(370, 0)
	right.add_child(d)
	match Consumables.category(id):
		"hunt":
			if Consumables.is_pending(id):
				right.add_child(UiKit.button(tr("ITEM_CANCEL"), _item_cancel.bind(id), Vector2(140, 18)))
			else:
				var rb: Button = UiKit.button(tr("ITEM_READY"), _item_ready.bind(id), Vector2(140, 18))
				right.add_child(rb)
		"enhance":
			if id == Consumables.HAMMER:
				_item_targets(right, id, true)
			else:
				right.add_child(UiKit.button(tr("ITEMS_MODE_ENHANCE"), _items_set_mode.bind("enhance"), Vector2(140, 18)))
		"growth":
			_item_targets(right, id, false)
	if focus != null:
		focus.grab_focus.call_deferred()


## 성장 아이템·장인의 망치: 쓸 대상 목록 (캐릭터 또는 장비)
func _item_targets(box: VBoxContainer, id: String, equip: bool) -> void:
	box.add_child(UiKit.label(tr("ITEM_USE_ON") % Consumables.item_name(id), 8, UiKit.DIM))
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(380, 170))
	sc.add_child(list)
	box.add_child(sc)
	if equip:
		for it: Dictionary in GameState.profile["items"]:
			var b: Button = UiKit.button("%s  %s  +%d/+%d" % [Collection.item_name(it), Grades.label_of(it, true), int(it["enh"]),
					Grades.enhance_cap(it["grade"])], _item_use.bind(id, int(it["uid"])), Vector2(370, 16))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.disabled = int(it["enh"]) >= Grades.enhance_cap(it["grade"])
			list.add_child(b)
	else:
		for c: Dictionary in _sorted_chars():
			var b: Button = _char_row(c, _item_use.bind(id, int(c["uid"])), GameState.profile["roster"].has(int(c["uid"])))
			list.add_child(b)


func _item_select(id: String) -> void:
	_item_sel = id
	_refresh()


func _item_ready(id: String) -> void:
	var err: String = Consumables.activate(id)
	_say(tr(err) if err != "" else tr("ITEM_READY_DONE") % Consumables.item_name(id))
	if err == "":
		_save()
	_refresh()


func _item_cancel(id: String) -> void:
	if Consumables.deactivate(id):
		_say(tr("ITEM_CANCEL_DONE") % Consumables.item_name(id))
		_save()
	_refresh()


func _item_use(id: String, uid: int) -> void:
	var err: String = ""
	match id:
		Consumables.HAMMER:
			var it: Dictionary = Collection.item_by_uid(uid)
			err = Consumables.use_hammer(it)
			if err == "":
				_say(tr("ITEM_HAMMER_DONE") % [Collection.item_name(it), int(it["enh"])])
		Consumables.EXP_SCROLL:
			var c: Dictionary = Collection.char_by_uid(uid)
			err = Consumables.use_exp_scroll(c)
			if err == "":
				_say(tr("ITEM_LEVEL_UP") % [Collection.char_name(c["id"]), int(c["level"])])
		Consumables.FUSION_CRYSTAL:
			var c2: Dictionary = Collection.char_by_uid(uid)
			var r: Dictionary = Consumables.use_fusion_crystal(c2)
			err = String(r["reason"])
			if err == "":
				_say(tr("ITEM_FUSION_UP" if bool(r["grade_up"]) or bool(r["star_up"]) else "ITEM_FUSION_GAIN") % Collection.char_name(c2["id"]))
	if err != "":
		_say(tr(err))
		return
	AudioBus.sfx("level_up")
	_save()
	_refresh()


## 무기 강화 (강화석 확률 강화, 등급 상한 안에서)
func _build_enhance(v: VBoxContainer) -> void:
	var h: HBoxContainer = UiKit.hbox(10)
	v.add_child(h)
	var list: VBoxContainer = UiKit.vbox(2)
	var sc: ScrollContainer = UiKit.scroll(Vector2(240, 250))
	sc.add_child(list)
	h.add_child(sc)
	var weapons: Array = GameState.profile["items"].filter(func(it: Dictionary) -> bool:
		return Collection.item_slot(String(it["kind"])) == "weapon")
	weapons.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Recommend.item_score(a) > Recommend.item_score(b))
	var focus: Button = null
	for it: Dictionary in weapons:
		var owner: String = ""
		if int(it.get("owner", 0)) != 0:
			owner = " ⚔"
		var b: Button = UiKit.button("%s  %s  +%d/+%d%s" % [Collection.item_name(it), Grades.label_of(it, true), int(it["enh"]),
				Grades.enhance_cap(it["grade"]), owner], _enh_select.bind(int(it["uid"])), Vector2(232, 18))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(b)
		if int(it["uid"]) == _enh_uid:
			focus = b
	var right: VBoxContainer = UiKit.vbox(4)
	right.custom_minimum_size = Vector2(360, 0)
	h.add_child(right)
	right.add_child(UiKit.label(tr("ENH_STONES") % [Consumables.count(Consumables.STONE), Consumables.count(Consumables.BLESSED),
			Consumables.count(Consumables.PROTECT)], 8, UiKit.FOCUS))
	var it: Dictionary = Collection.item_by_uid(_enh_uid)
	if it.is_empty() or Collection.item_slot(String(it["kind"])) != "weapon":
		_enh_uid = 0
		right.add_child(UiKit.label(tr("ENH_PICK_WEAPON"), 9, UiKit.DIM))
		if list.get_child_count() > 0:
			(list.get_child(0) as Button).grab_focus.call_deferred()
		return
	var head: HBoxContainer = UiKit.hbox(6)
	right.add_child(head)
	head.add_child(UiKit.label(Collection.item_name(it), 10))
	head.add_child(UiKit.grade_badge(it["grade"], true, int(it.get("stars", 0))))
	head.add_child(UiKit.label(tr("ITEM_ENH") % [int(it["enh"]), Grades.enhance_cap(it["grade"])], 9, UiKit.FOCUS))
	var enh: int = int(it["enh"])
	if enh < Grades.enhance_cap(it["grade"]):
		right.add_child(UiKit.label(tr("ENH_RATE") % [roundi(Consumables.success_rate(enh, _enh_blessed) * 100.0),
				roundi(Consumables.drop_rate(enh) * 100.0)], 9))
	var tg: HBoxContainer = UiKit.hbox(4)
	right.add_child(tg)
	var bb: Button = UiKit.button(("☑ " if _enh_blessed else "☐ ") + tr("ENH_BLESSED_TOGGLE") % Consumables.count(Consumables.BLESSED),
			_enh_toggle.bind("blessed"), Vector2(170, 16))
	UiKit.set_consumable_icon(bb, Consumables.BLESSED, 14)
	bb.disabled = Consumables.count(Consumables.BLESSED) <= 0 and not _enh_blessed
	tg.add_child(bb)
	var pb: Button = UiKit.button(("☑ " if _enh_protect else "☐ ") + tr("ENH_PROTECT_TOGGLE") % Consumables.count(Consumables.PROTECT),
			_enh_toggle.bind("protect"), Vector2(170, 16))
	UiKit.set_consumable_icon(pb, Consumables.PROTECT, 14)
	pb.disabled = Consumables.count(Consumables.PROTECT) <= 0 and not _enh_protect
	tg.add_child(pb)
	var reason: String = Consumables.enhance_reason(it, _enh_blessed, _enh_protect)
	var go: Button = UiKit.button(tr("ENH_DO"), _enh_do, Vector2(170, 22))
	go.disabled = reason != ""
	right.add_child(go)
	if reason != "":
		right.add_child(UiKit.label(tr(reason), 8, Color(1, 0.6, 0.5)))
	if _enh_last != "":
		right.add_child(UiKit.label(_enh_last, 10, UiKit.FOCUS))
	# 단계별 확률 표 (이 무기의 상한까지)
	var parts: Array[String] = []
	for lv: int in Grades.enhance_cap(it["grade"]):
		parts.append("+%d→%d%%" % [lv + 1, roundi(Consumables.success_rate(lv) * 100.0)])
	var t: Label = UiKit.label(tr("ENH_TABLE") % "  ".join(parts), 7, UiKit.DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(350, 0)
	right.add_child(t)
	(go if not go.disabled else (focus if focus != null else bb)).grab_focus.call_deferred()


func _enh_select(uid: int) -> void:
	_enh_uid = uid
	_enh_last = ""
	_refresh()


func _enh_toggle(which: String) -> void:
	if which == "blessed":
		_enh_blessed = not _enh_blessed
	else:
		_enh_protect = not _enh_protect
	_refresh()


func _enh_do() -> void:
	var it: Dictionary = Collection.item_by_uid(_enh_uid)
	var r: Dictionary = Consumables.try_enhance(it, _enh_blessed, _enh_protect)
	if not bool(r["ok"]):
		_say(tr(String(r["reason"])))
		return
	var key: String = {"success": "ENH_SUCCESS", "fail": "ENH_FAIL", "drop": "ENH_DROP", "protected": "ENH_PROTECTED"}[String(r["result"])]
	_enh_last = tr(key) % int(r["enh"])
	AudioBus.sfx("level_up" if r["result"] == "success" else "player_hurt")
	if Consumables.count(Consumables.BLESSED) <= 0:
		_enh_blessed = false
	if Consumables.count(Consumables.PROTECT) <= 0:
		_enh_protect = false
	_save()
	_refresh()


# ---------------------------------------------------------------- 시스템

func _build_system() -> void:
	var v: VBoxContainer = UiKit.vbox(6)
	_content.add_child(v)
	var b: Button = UiKit.button(tr("SYS_SAVE"), func() -> void:
		_say(tr("SYS_SAVED") if SaveManager.save_current() else tr("SYS_SAVE_FAIL")), Vector2(200, 20))
	v.add_child(b)
	v.add_child(UiKit.button(tr("SET_TITLE"), func() -> void:
		var s: SettingsMenu = SettingsMenu.new()
		add_child(s)
		s.closed.connect(func() -> void:
			SaveManager.save_current()
			get_tree().reload_current_scene()), Vector2(200, 20)))
	v.add_child(UiKit.button(tr("SYS_TITLE"), func() -> void:
		SaveManager.save_current()
		get_tree().change_scene_to_file("res://scenes/ui/title.tscn"), Vector2(200, 20)))
	v.add_child(UiKit.label(tr("SYS_SAVE_PATH") % ProjectSettings.globalize_path(SaveManager.save_dir), 7, UiKit.DIM))
	# 업적 (기획서 9-8, 계정 데이터)
	v.add_child(UiKit.label(tr("ACH_TITLE") % [Achievements.unlocked_count(), Achievements.list().size()], 9, UiKit.FOCUS))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 1)
	v.add_child(grid)
	for a: Dictionary in Achievements.list():
		var id: String = String(a["id"])
		var done: bool = Achievements.is_unlocked(id)
		var row: VBoxContainer = UiKit.vbox(0)
		row.custom_minimum_size = Vector2(300, 0)
		row.add_child(UiKit.label(("✓ " if done else "· ") + Achievements.title(id), 8, UiKit.FOCUS if done else UiKit.TEXT))
		row.add_child(UiKit.label("   " + Achievements.desc(id), 7, UiKit.DIM))
		grid.add_child(row)
	b.grab_focus.call_deferred()
