class_name GameFonts
extends RefCounted
## 화면 글꼴 (CLAUDE.md 텍스트·현지화): Fusion Pixel Font 10px (SIL OFL 1.1, assets/fonts/LICENSES).
## 언어마다 주 글꼴이 다르고(한국어 ko, 중국어 zh_hans) 나머지는 대체 글꼴로 붙임 → 한자 모양이 언어에 맞음.
## 픽셀 글꼴은 10의 배수 크기에서만 또렷해서, 코드가 요청한 크기(7~28)를 tuning fonts.size_steps로 10/20/30에 맞춤.
## 언어를 바꾸면 GameSettings.apply("language")가 use_locale()을 부름.

static var _fonts: Dictionary = {}   # 언어 -> Font
static var current: Font


static func cfg() -> Dictionary:
	return DataDB.get_tuning()["fonts"]


## 요청 크기 → 실제 픽셀 크기 (10의 배수)
static func px(size: int) -> int:
	for step: Array in cfg()["size_steps"]:
		if size <= int(step[0]):
			return int(step[1])
	return int(cfg()["size_steps"][-1][1])


static func font_for(locale: String) -> Font:
	var key: String = locale if cfg()["primary"].has(locale) else "default"
	if _fonts.has(key):
		return _fonts[key]
	var main: FontFile = load(String(cfg()["primary"][key])) as FontFile
	var fallbacks: Array[Font] = []
	for path: String in cfg()["all"]:
		if path != String(cfg()["primary"][key]):
			fallbacks.append(load(path) as FontFile)
	# 같은 파일을 언어마다 다른 대체 순서로 쓰도록 FontVariation으로 감쌈
	var v: FontVariation = FontVariation.new()
	v.base_font = main
	v.fallbacks = fallbacks
	_fonts[key] = v
	return v


## 이 언어의 글꼴을 게임 전체 기본 글꼴로 (테마가 없는 화면·HUD·피해 숫자 포함)
static func use_locale(locale: String) -> void:
	current = font_for(locale)
	ThemeDB.fallback_font = current
	ThemeDB.fallback_font_size = int(cfg()["base_size"])
	var t: Theme = UiKit.theme()
	t.default_font = current
	t.default_font_size = int(cfg()["base_size"])
