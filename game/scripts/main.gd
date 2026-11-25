extends Node2D
## 1단계 확인용 시작 화면. 3단계부터 실제 타이틀/전투 씬으로 바뀐다.


func _ready() -> void:
	print("[Main] 시작 화면 준비됨 (%dx%d)" % [
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"),
	])
