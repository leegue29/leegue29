class_name StageBackground
extends Node2D
## 챕터 배경 4장 패럴랙스 (assets/backgrounds/chNN/1sky~4ground.png)

const LAYERS: Array[String] = ["1sky", "2far", "3near", "4ground"]
const SCROLL: Array[float] = [0.1, 0.35, 0.65, 1.0]


func build(chapter: String) -> void:
	for child: Node in get_children():
		child.queue_free()   # 층에 들어갈 때만 부름 (전투 중 아님)
	for i: int in LAYERS.size():
		var tex: Texture2D = load("res://assets/backgrounds/%s/%s.png" % [chapter, LAYERS[i]])
		if tex == null:
			push_error("[StageBackground] 배경 없음: %s/%s" % [chapter, LAYERS[i]])
			continue
		var parallax: Parallax2D = Parallax2D.new()
		parallax.scroll_scale = Vector2(SCROLL[i], 1.0)
		parallax.repeat_size = Vector2(tex.get_width(), 0)
		parallax.repeat_times = 3
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = tex
		sprite.centered = false
		parallax.add_child(sprite)
		add_child(parallax)
