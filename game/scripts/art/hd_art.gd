class_name HdArt
extends RefCounted
## 새 고해상도 그림(애니풍, 2026-12-28) 고르기. assets/hd/ 아래 같은 이름이 있으면 그것, 없으면 옛 도트 그림.
## 게임 좌표는 그대로(640×360)이고 그림만 촘촘함: px = 게임 1칸에 들어가는 그림 픽셀 수 (tools/prepare_hd.py)

const ROOT: String = "res://assets/"
const HD_ROOT: String = "res://assets/hd/"
const META_PATH: String = "res://assets/hd/hd_meta.json"

static var _meta: Dictionary = {}
static var _loaded: bool = false


## key: "monsters/mob_001"처럼 assets/ 아래 경로에서 확장자를 뺀 것. 새 그림이 없으면 빈 칸
static func info(key: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(META_PATH):
			_meta = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	return _meta.get(key, {})


static func has(key: String) -> bool:
	return not info(key).is_empty()


static func px(key: String) -> float:
	return float(info(key).get("px", 1.0))


## "res://assets/…" 경로를 새 그림 경로로 (없으면 그대로)
static func path(old_path: String) -> String:
	var hd: String = old_path.replace(ROOT, HD_ROOT)
	return hd if ResourceLoader.exists(hd) else old_path


## 불러온 그림의 키 ("objects/barrel"). 옛 그림·새 그림 모두 같은 키
static func key_of(tex: Texture2D) -> String:
	return tex.resource_path.trim_prefix(HD_ROOT).trim_prefix(ROOT).get_basename()


## 게임 칸으로 잰 그림 크기 (새 그림은 촘촘한 만큼 나눔)
static func size_of(tex: Texture2D) -> Vector2:
	return tex.get_size() / (px(key_of(tex)) if tex.resource_path.begins_with(HD_ROOT) else 1.0)


## 게임 칸 크기로 그림 한 장 그리기 (at = 왼쪽 위). 새 그림이면 그 노드의 필터도 부드럽게 바꿈
static func draw(on: CanvasItem, tex: Texture2D, at: Vector2, tint: Color = Color.WHITE) -> void:
	if tex.resource_path.begins_with(HD_ROOT) and on.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		on.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	on.draw_texture_rect(tex, Rect2(at, size_of(tex)), false, tint)


static func filter_for(key: String) -> CanvasItem.TextureFilter:
	return CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if has(key) else CanvasItem.TEXTURE_FILTER_NEAREST
