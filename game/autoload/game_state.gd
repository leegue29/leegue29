extends Node
## 전역 게임 상태 (자동 로드: GameState)
## 지금은 빈 껍데기. 난이도·현재 층·파티 정보 등을 여기에 모아 둘 예정.

enum Difficulty { EASY, NORMAL, HARD }

var difficulty: Difficulty = Difficulty.NORMAL
var current_floor: int = 0
var in_battle: bool = false  # 전투 중에는 저장 금지 (기획서 9-6)


func _ready() -> void:
	print("[GameState] 준비됨")
