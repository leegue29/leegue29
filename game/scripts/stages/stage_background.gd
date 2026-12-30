class_name StageBackground
extends Node2D
## 챕터 배경 4장 패럴랙스 (assets/backgrounds/chNN/1sky~4ground.png)
## 16:10(스팀 덱 640×400)처럼 화면이 360보다 높으면 위·아래가 비지 않게 하늘 맨 윗줄·땅 맨 아랫줄을 늘여 이어 붙임.

const LAYERS: Array[String] = ["1sky", "2far", "3near", "4ground"]
const SCROLL: Array[float] = [0.1, 0.35, 0.65, 1.0]
const EDGE_EXTEND: float = 80.0   # 위·아래로 늘일 높이 (16:10은 20씩이면 충분, 더 높은 화면 대비)

## 마지막 챕터 배경 그림 보관 (같은 챕터 층을 이어 갈 때 다시 읽지 않게)
static var _cache_chapter: String = ""
static var _cache: Array = []


func build(chapter: String) -> void:
	for child: Node in get_children():
		child.queue_free()   # 층에 들어갈 때만 부름 (전투 중 아님)
	if chapter != _cache_chapter:
		_cache = []
		for layer: String in LAYERS:
			_cache.append(load(HdArt.path("res://assets/backgrounds/%s/%s.png" % [chapter, layer])))
		_cache_chapter = chapter
	for i: int in LAYERS.size():
		var tex: Texture2D = _cache[i]
		if tex == null:
			push_error("[StageBackground] 배경 없음: %s/%s" % [chapter, LAYERS[i]])
			continue
		var key: String = "backgrounds/%s/%s" % [chapter, LAYERS[i]]
		var k: float = 1.0 / HdArt.px(key)   # 고해상도 그림은 줄여 그림
		var parallax: Parallax2D = Parallax2D.new()
		parallax.texture_filter = HdArt.filter_for(key)
		parallax.scroll_scale = Vector2(SCROLL[i], 1.0)
		parallax.repeat_size = Vector2(tex.get_width() * k, 0)
		parallax.repeat_times = 3
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = tex
		sprite.centered = false
		sprite.scale = Vector2(k, k)
		parallax.add_child(sprite)
		if i == 0:
			parallax.add_child(_edge(tex, 0, -EDGE_EXTEND, k))
		elif i == LAYERS.size() - 1:
			parallax.add_child(_edge(tex, tex.get_height() - 1, tex.get_height() * k, k))
		add_child(parallax)


## 그림의 한 줄(row)을 EDGE_EXTEND 높이로 늘인 띠
func _edge(tex: Texture2D, row: int, y: float, k: float) -> Sprite2D:
	var s: Sprite2D = Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.region_enabled = true
	s.region_rect = Rect2(0, row, tex.get_width(), 1)
	s.scale = Vector2(k, EDGE_EXTEND)
	s.position = Vector2(0, y)
	return s
