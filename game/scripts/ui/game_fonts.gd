class_name GameFonts
extends RefCounted
## 화면 글꼴 (CLAUDE.md 텍스트·현지화, 2026-12-30 부드러운 글꼴로 바꿈): 본문 Noto Sans, 제목 Noto Serif (SIL OFL 1.1, assets/fonts/LICENSES).
## tools/subset_fonts.py가 게임에 쓰는 글자만 남긴 파일. 번역에 새 글자가 들어가면 다시 실행 (loc_check가 빠진 글자를 알려 줌).
## 언어마다 주 글꼴이 다르고(한국어 KR, 중국어 SC) 나머지는 대체 글꼴로 붙임 → 한자 모양이 언어에 맞음. 없는 기호는 예전 도트 글꼴에서.
## 언어를 바꾸면 GameSettings.apply("language")가 use_locale()을 부름.

static var _fonts: Dictionary = {}   # "종류/언어" -> Font
static var current: Font
static var _head: Font


static func cfg() -> Dictionary:
	return DataDB.get_tuning()["fonts"]


## 요청 크기 → 실제 크기 (너무 작은 글씨만 최소 크기로)
static func px(size: int) -> int:
	return maxi(size, int(cfg().get("min_size", 7)))


## kind: primary(본문) / heading(제목)
static func font_for(locale: String, kind: String = "primary") -> Font:
	var table: Dictionary = cfg()[kind]
	var key: String = locale if table.has(locale) else "default"
	var id: String = "%s/%s" % [kind, key]
	if _fonts.has(id):
		return _fonts[id]
	var main: FontFile = load(String(table[key])) as FontFile
	var fallbacks: Array[Font] = []
	for path: String in cfg()["all"]:
		if path != String(table[key]):
			fallbacks.append(_weighted(load(path) as FontFile, kind, []) if path.ends_with(".ttf") else load(path) as Font)
	var v: FontVariation = _weighted(main, kind, fallbacks)
	_fonts[id] = v
	return v


## 가변 글꼴의 굵기를 정해 감쌈 (tuning fonts.weight)
static func _weighted(file: FontFile, kind: String, fallbacks: Array[Font]) -> FontVariation:
	var v: FontVariation = FontVariation.new()
	v.base_font = file
	v.fallbacks = fallbacks
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): int(cfg()["weight"][kind])}
	return v


## 제목 글꼴 (화면 제목·큰 버튼·층 이름)
static func heading() -> Font:
	return _head if _head != null else current


## 이 언어의 글꼴을 게임 전체 기본 글꼴로 (테마가 없는 화면·HUD·피해 숫자 포함)
static func use_locale(locale: String) -> void:
	current = font_for(locale)
	_head = font_for(locale, "heading")
	ThemeDB.fallback_font = current
	ThemeDB.fallback_font_size = int(cfg()["base_size"])
	var t: Theme = UiKit.theme()
	t.default_font = current
	t.default_font_size = int(cfg()["base_size"])
