extends Node
## 저장·불러오기 (자동 로드: SaveManager)
## 기획서 9-6: 난이도별 슬롯 3개 + 계정 데이터 1개, JSON + 체크섬, 이전 저장 2개 보관, 버전 번호.
## 지금은 빈 껍데기. 실제 구현은 로드맵 6단계.

const SAVE_VERSION: int = 1
const SLOT_COUNT: int = 3
const BACKUP_COUNT: int = 2
const SAVE_DIR: String = "user://saves/"


func _ready() -> void:
	print("[SaveManager] 준비됨 (저장 버전 %d)" % SAVE_VERSION)


func save_slot(_slot: int) -> bool:
	if GameState.in_battle:
		push_warning("[SaveManager] 전투 중에는 저장하지 않음")
		return false
	return false  # TODO: 6단계에서 구현


func load_slot(_slot: int) -> Dictionary:
	return {}  # TODO: 6단계에서 구현
