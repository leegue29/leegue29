"""게임데이터 xlsx → game/data/*.csv 변환기.

사용법 (game 폴더에서):
    python tools/xlsx_to_data.py
    python tools/xlsx_to_data.py --src "다른/경로/데이터.xlsx"

- 시트마다 CSV 1개 (UTF-8, 첫 줄 = 열 이름). '목차' 시트는 건너뜀.
- 파일 이름은 시트 앞 번호로 정한 영어 이름 (SHEET_NAMES). 새 시트는 sheet_NN.csv.
- 각 CSV 옆에 .import 파일을 만들어 Godot이 번역 파일로 가져오지 않게 함 (importer="keep").
- data/_manifest.json 에 파일 ↔ 시트 제목 목록을 남김.
- data/ 는 이 스크립트가 만드는 결과물이라 직접 고치지 않음. 원본 xlsx는 읽기만 함.
필요: pip install openpyxl
"""
from __future__ import annotations

import argparse
import csv
import json
import re
import sys
from datetime import datetime
from pathlib import Path

try:
    import openpyxl
except ImportError:
    sys.exit("openpyxl이 필요해요: python -m pip install openpyxl")

GAME_DIR = Path(__file__).resolve().parent.parent
DEFAULT_SRC = GAME_DIR.parent / "00_게임데이터" / "웜스파이어_게임데이터.xlsx"
DEFAULT_OUT = GAME_DIR / "data"

# 시트 앞 번호 → 데이터 파일 이름
SHEET_NAMES: dict[int, str] = {
    1: "overview",
    2: "stats_derived",
    3: "status_effects",
    4: "class_base_stats",
    5: "armor_weights",
    6: "common_actions",
    7: "skills",
    8: "class_equipment",
    9: "grades",
    10: "grade_visuals",
    11: "fusion_rules",
    12: "gold_exp_packs",
    13: "character_roster",
    14: "character_types",
    15: "sub_character_fusion",
    16: "sortie_recommend",
    17: "card_composition",
    18: "card_grade_caps",
    19: "card_grade_rates",
    20: "shop",
    21: "dragon_requirements",
    22: "midboss_class_checks",
    23: "sector_floor_pattern",
    24: "difficulty_curve",
    25: "sector_tutorials",
    26: "sectors",
    27: "floors_sector1",
    28: "floors_sector2",
    29: "floors_sector3",
    30: "floors_sector4",
    31: "floors_sector5",
    32: "floors_sector6",
    33: "boss_common_rules",
    34: "dragons",
    35: "dragon_subbosses",
    36: "midbosses",
    37: "elite_bosses",
    38: "monsters_tier1",
    39: "monsters_tier2",
    40: "monsters_tier3",
    41: "monsters_tier4",
    42: "monsters_tier5",
    43: "monsters_variants",
    44: "difficulty_combat",
    45: "difficulty_dragon_requirements",
    46: "difficulty_repeat_counts",
    47: "awakening",
    48: "floor_expansion",
    49: "release_plan",
    50: "sprite_variants",
    51: "languages",
    52: "system_requirements",
    53: "concurrency_limits",
    54: "controls",
    55: "settings_menu",
    56: "class_advance",
    57: "advance_skills",
    58: "advance_rules",
    59: "consumables",
    60: "enhance_rates",
    61: "consumable_rules",
}

SKIP_SHEETS = {"목차"}
IMPORT_KEEP = '[remap]\n\nimporter="keep"\n'

# 코드가 읽는 표는 열 이름을 영어로 바꾸고, 식별용 값(직업·속성 등)도 영어 id로 바꾼다.
# 표에 없는 열·값은 그대로 둔다. 원본 한국어 이름이 필요하면 '<열>_ko' 열을 추가로 남긴다.
CLASS_IDS = {"파이터": "fighter", "드워프": "dwarf", "팔라딘": "paladin",
             "엘프": "elf", "씨프": "thief", "매직 유저": "mage"}
ELEMENT_IDS = {"물리": "physical", "화염": "fire", "냉기": "ice", "전격": "lightning",
               "신성": "holy", "암흑": "dark", "독": "poison"}
ROLE_IDS = {"전열": "front", "원거리": "ranged", "기동": "mobile", "교란": "disrupt", "지원": "support"}
MONSTER_SCHEMA = {
    "columns": {"#": "id", "몬스터": "name", "첫 등장": "first_floor", "역할": "role",
                "속성": "element", "약점": "weakness", "특징": "trait"},
    "values": {"role": ROLE_IDS,
               "element": {**ELEMENT_IDS, "신성·암흑": "holy|dark"},
               "weakness": {**ELEMENT_IDS, "뒤·강공격": "back|heavy", "물리(강타)": "physical_heavy", "없음": "none"}},
}
SKILL_IDS = {
    "크레센트 슬래시": "crescent_slash", "아이언 러시": "iron_rush", "휠윈드 스트라이크": "whirlwind_strike",
    "(필살기) 블레이드 스톰": "blade_storm", "(패시브) 백전노장": "veteran", "패리 카운터": "parry_counter",
    "라이트 저지먼트": "light_judgment", "이지스 리플렉트": "aegis_reflect", "세이크리드 오라": "sacred_aura",
    "(필살기) 디바인 크로스": "divine_cross", "(패시브) 신앙의 방패": "shield_of_faith", "힐링 라이트": "healing_light",
    "스위프트 댄스": "swift_dance", "엘리멘탈 애로우": "elemental_arrow", "윈드 커터": "wind_cutter",
    "(필살기) 스타폴 애로우": "starfall_arrow", "(패시브) 숲의 감각": "forest_sense", "정령 소환": "spirit_summon",
    "어스 셰이커": "earth_shaker", "블래스트 챠지": "blast_charge", "스톤 스킨": "stone_skin",
    "(필살기) 마운틴 브레이커": "mountain_breaker", "(패시브) 강철 체질": "iron_body", "화약 폭풍": "powder_storm",
    "파이어볼": "fireball", "체인 라이트닝": "chain_lightning", "아이스 노바": "ice_nova",
    "(필살기) 아케인 아포칼립스": "arcane_apocalypse", "(패시브) 마력 순환": "mana_flow", "메테오": "meteor",
    "섀도우 스텝": "shadow_step", "포이즌 팬": "poison_fan", "플런더": "plunder",
    "(필살기) 천의 칼날": "thousand_blades", "(패시브) 그림자 걸음": "shadow_walk", "연막탄": "smoke_bomb",
}
# 해금 레벨 → 조작 칸 (기획서 1-6: 1/3/6/10(필살기)/15(패시브)/25)
SKILL_SLOTS = {"1": "skill_1", "3": "skill_2", "6": "skill_3", "10": "ultimate", "15": "passive", "25": "skill_4"}
STATUS_IDS = {"화상": "burn", "빙결": "freeze", "마비": "paralysis", "중독": "poison", "기절": "stun", "실명": "blind",
              "침식": "erosion", "쇠약": "wither"}

# 전직 갈래 (전직기획 v1)
ADVANCE_IDS = {"블레이드마스터": "blademaster", "워로드": "warlord", "크루세이더": "crusader",
               "세인트 가디언": "saint_guardian", "레인저": "ranger", "윈드 댄서": "wind_dancer",
               "룬 브레이커": "rune_breaker", "봄바디어": "bombardier", "아크메이지": "archmage",
               "타임 위버": "time_weaver", "어쌔신": "assassin", "섀도우 캐스터": "shadow_caster"}
ADVANCE_SKILL_IDS = {
    "초승 검기": "crescent_wave", "폭풍 검무": "storm_blade_dance", "만검귀환": "myriad_swords", "검의 극의": "sword_mastery",
    "돌격 명령": "charge_order", "전장의 함성": "battle_cry", "군기의 창": "banner_spear", "지휘관": "commander",
    "심판의 망치": "hammer_of_judgment", "성전의 오라": "crusade_aura", "천벌의 십자": "wrath_cross", "성전사의 맹세": "crusader_oath",
    "성역의 장벽": "sanctuary_wall", "축복의 빛": "blessed_light", "성역": "sanctuary", "수호 서약": "guardian_vow",
    "롱보우 사격": "longbow_shot", "속성 연사": "elemental_volley", "관통 저격": "piercing_snipe", "천궁의 비": "sky_arrow_rain", "매의 눈": "hawk_eye",
    "질풍 난무": "gale_flurry", "바람 정령 빙의": "wind_possession", "천공 검무": "sky_blade_dance", "바람의 춤": "wind_dance",
    "룬 지진": "rune_quake", "룬 강철": "rune_steel", "대지 분쇄": "earth_shatter", "파괴의 룬": "rune_of_ruin",
    "포탄": "cannonball", "포격": "bombard", "융단 폭격": "carpet_bombing", "대포 일제사격": "cannon_barrage", "화약 장인": "powder_master",
    "인페르노": "inferno", "유성우": "meteor_shower", "원소 붕괴": "elemental_collapse", "원소 지배": "elemental_dominion",
    "가속 연쇄": "haste_chain", "시간 정지장": "time_stop_field", "시간 역행": "time_rewind", "흐름 조율": "flow_tuning",
    "암살": "assassinate", "그림자 은신": "shadow_cloak", "사신의 춤": "reaper_dance", "급소 찌르기": "vital_strike",
    "어둠 단검": "dark_dagger", "저주의 단검": "cursed_daggers", "공포의 장막": "veil_of_dread", "심연의 문": "abyss_gate",
    "어둠의 계약": "dark_pact",
}
STAT_IDS = {"힘": "str", "민첩": "dex", "지능": "int", "지혜": "wis", "체력": "con"}
ADVANCE_BONUS_IDS = {"치명타": "crit", "강인도": "poise", "방어": "def", "신성 피해": "holy_damage", "치유량": "heal",
                     "MP": "mp", "사거리": "range", "회피": "evade", "이동": "move", "부위 파괴 배율": "part_break_mult",
                     "폭발 범위": "blast_radius", "속성 피해": "element_damage", "쿨타임": "cooldown", "MP 재생": "mp_regen",
                     "백어택 피해": "back_attack", "암흑 피해": "dark_damage", "디버프 시간": "debuff_time"}

FLOOR_TYPES = {"도입 + 튜토리얼": "intro", "도입 + 튜토리얼 (분기)": "intro_branch", "일반": "normal",
               "이벤트": "event", "이벤트 (분기)": "event_branch", "정예보스": "elite_boss",
               "엘리트 전초": "elite_outpost", "중간보스": "midboss", "드래곤 하위 보스": "dragon_sub",
               "드래곤": "dragon", "드래곤 (최종)": "dragon_final"}
FLOOR_SCHEMA = {
    "columns": {"층": "floor", "유형": "type", "장면": "scene", "신규 몬": "new_monsters", "신규 변이체": "new_monsters",
                "핵심 내용": "content"},
    "values": {"type": FLOOR_TYPES},
}
BOSS_SCHEMA = {
    "columns": {"층": "floor", "보스": "name", "드래곤": "name", "정예보스": "name", "속성": "element", "약점": "weakness",
                "핵심 패턴": "pattern", "2페이즈": "phase2", "2페이즈 (HP 50%)": "phase2",
                "1페이즈": "phase1", "3페이즈": "phase3", "신화 세트 (3세트 효과)": "mythic_set",
                "원본 몬": "source_monster", "더해지는 기술": "added_skill"},
    "values": {"element": {**ELEMENT_IDS, "신성·화염": "holy|fire"},
               "weakness": {**ELEMENT_IDS, "없음 (총력전)": "none"}},
    "optional": True,
}

GRADE_IDS = {"C · 일반": "C", "B · 고급": "B", "A · 희귀": "A", "S · 영웅": "S", "SS · 전설": "SS", "SSS · 신화": "SSS"}

CONSUMABLE_IDS = {"강화석": "enhance_stone", "축복의 강화석": "blessed_stone", "하락 방지 부적": "protect_charm",
                  "장인의 망치": "master_hammer", "성장의 두루마리": "exp_scroll", "합성 결정": "fusion_crystal",
                  "황금 부적": "gold_charm", "지혜의 부적": "wisdom_charm", "분노의 물약": "rage_potion",
                  "철벽의 물약": "iron_potion", "불사조 깃털": "phoenix_feather", "보물 지도": "treasure_map",
                  "행운의 클로버": "lucky_clover",
                  "강철 집게발": "claw_grip", "자석 집게": "claw_magnet", "느린 모래시계": "claw_hourglass",
                  "감정 돋보기": "claw_lens", "별가루": "claw_stardust", "쌍둥이 집게": "claw_twin",
                  "캡슐 섞기": "claw_shake"}

TABLE_SCHEMAS: dict[str, dict] = {
    "class_advance": {
        "columns": {"직업": "class", "갈래": "branch", "전직": "id", "역할": "role", "거리 띠": "band", "사거리": "range",
                    "주 능력치": "main_stats", "보정 1": "bonus_1", "보정 1 값": "bonus_1_value",
                    "보정 2": "bonus_2", "보정 2 값": "bonus_2_value", "무기 외형": "weapon_look"},
        "values": {"class": CLASS_IDS, "id": ADVANCE_IDS, "band": {"근": "melee", "중": "mid", "원": "ranged"},
                   "main_stats": {k: "|".join(STAT_IDS[x] for x in k.split("·"))
                                  for k in ("힘·민첩", "힘·체력", "힘·지혜", "지혜·체력", "민첩·지능", "지능·지혜", "민첩·힘")},
                   "bonus_1": ADVANCE_BONUS_IDS, "bonus_2": ADVANCE_BONUS_IDS},
        "keep_ko": ["id"],
    },
    "advance_skills": {
        "columns": {"전직": "advance", "칸": "slot", "기존 스킬": "base_skill", "전직 스킬": "id", "속성": "element",
                    "계수": "coef", "타수": "hits", "계수·효과": "effect", "쿨타임": "cooldown"},
        "values": {"advance": ADVANCE_IDS, "slot": {"필살기": "ultimate", "패시브+": "passive_adv", "기본 공격": "basic",
                            **{f"skill_{i}": f"skill_{i}" for i in range(1, 5)}},
                   "base_skill": {**SKILL_IDS, "기본 공격": "basic", "-": ""}, "id": ADVANCE_SKILL_IDS,
                   "element": {**ELEMENT_IDS, "전격/냉기 전환": "lightning|ice", "무속성": "none", "-": ""}},
        "keep_ko": ["id"],
    },
    "advance_rules": {
        "columns": {"항목": "item", "값": "value", "설명": "note"},
        "values": {"item": {"전직 조건 등급 (쉬움)": "required_grade_0", "전직 조건 등급 (보통)": "required_grade_1",
                            "전직 조건 등급 (어려움)": "required_grade_2", "전직 조건 레벨 (쉬움)": "required_level_0",
                            "전직 조건 레벨 (보통)": "required_level_1", "전직 조건 레벨 (어려움)": "required_level_2",
                            "전직 금화": "advance_gold",
                            "능력치 전체 배율": "stat_mult", "주 능력치 추가 배율": "main_stat_mult",
                            "나머지 스킬 계수 배율": "other_skill_mult", "재전직 아이템": "readvance_item",
                            "재전직 아이템 수": "readvance_item_count", "재전직 금화": "readvance_gold",
                            "재전직 후 레벨": "readvance_level"},

                   "value": {"망각의 성수": "oblivion_water"}},
        "partial_values": ["value"],  # 숫자·등급은 그대로 두고 아이템 이름만 바꿈
    },
    "consumables": {
        "columns": {"아이템": "id", "분류": "category", "효과 값": "value", "상점 가격": "price",
                    "상점 가중치": "shop_weight", "사냥 가중치": "drop_weight", "효과": "note"},
        "values": {"id": CONSUMABLE_IDS, "category": {"강화": "enhance", "성장": "growth", "사냥": "hunt", "뽑기": "claw"}},
        "keep_ko": ["id"],
    },
    "enhance_rates": {
        "columns": {"현재 강화": "level", "성공 확률": "success", "실패 시 하락 확률": "drop", "설명": "note"},
        "values": {"level": {f"+{i}": str(i) for i in range(0, 20)}},
    },
    "consumable_rules": {
        "columns": {"항목": "item", "값": "value", "설명": "note"},
        "values": {"item": {"일반 몬스터 드롭 확률": "drop_monster", "정예 몬스터 드롭 확률": "drop_elite",
                            "보스 드롭 확률": "drop_boss", "나무 상자 드롭 확률": "drop_crate",
                            "철 상자 드롭 확률": "drop_crate_iron", "황금 상자 드롭 확률": "drop_crate_gold",
                            "가격 섹터 배율": "price_sector_mult", "상점 아이템 칸": "shop_slots",
                            "상점 칸당 개수": "shop_slot_count", "상점 강화석 개수": "shop_stone_count",
                            "한 층에 쓰는 사냥 아이템": "hunt_per_floor"}},
    },
    "skills": {
        "columns": {"직업": "class", "스킬": "id", "해금 Lv": "unlock_level", "속성": "element",
                    "계수·효과": "effect", "MP": "mp", "쿨타임": "cooldown"},
        "values": {"class": CLASS_IDS, "id": SKILL_IDS,
                   "element": {**ELEMENT_IDS, "전격/냉기 전환": "lightning|ice", "무속성": "none", "-": ""}},
        "keep_ko": ["id"],
        "derive": {"slot": ("unlock_level", SKILL_SLOTS)},
    },
    "grades": {
        "columns": {"단계": "step", "캐릭터": "char_grade", "장비": "equip_grade", "능력치 배율": "stat_mult",
                    "캐릭터 레벨 상한": "level_cap", "캐릭터 보너스": "char_bonus", "장비 추가 옵션": "equip_options",
                    "장비 강화 상한": "enhance_cap"},
    },
    "grade_visuals": {
        "columns": {"단계": "step", "등급": "grade", "대표 색": "color", "카드·아이콘 테두리": "border", "등급 문양": "mark",
                    "획득 연출": "obtain_fx", "캐릭터 필드 효과": "field_fx", "무기 타격 효과": "weapon_fx"},
    },
    "character_types": {
        "columns": {"항목": "item", "직업 캐릭터": "class_char", "하위 캐릭터": "sub_char"},
        "values": {"item": {"얻는 법": "obtain", "카드 1장으로 받는 수": "per_card", "기본 스탯": "base_stats", "스킬": "skills",
                            "등급·레벨 상한": "grade_cap", "장비": "equipment", "상점 가격": "shop_price", "역할": "role"}},
    },
    "gold_exp_packs": {
        "columns": {"대상 등급": "grade", "합성 1회 비용": "fusion_cost", "중복 분해 시 획득": "dismantle_gold"},
        "values": {"grade": GRADE_IDS},
    },
    "card_grade_caps": {
        "columns": {"섹터": "sectors", "섹터 카드 등급": "sector_grade", "일반·보스 카드 최고": "card_max",
                    "드래곤 +1 카드 최고": "dragon_max"},
        "values": {"sector_grade": GRADE_IDS, "card_max": GRADE_IDS, "dragon_max": GRADE_IDS},
    },
    "card_grade_rates": {
        # 열 이름에 '기준'이 두 번 나와서 순서로 이름을 붙임
        "by_index": ["kind", "basis", "m2", "m1", "p0", "p1"],
        "values": {"kind": {"일반·이벤트·엘리트 층 (첫 클리어·반복)": "normal", "정예보스 (5·15층) 첫 클리어": "elite_boss",
                            "중간보스 (10층) 첫 클리어": "midboss", "드래곤 하위 보스 (19층) 첫 클리어": "dragon_sub",
                            "드래곤 (20층) 첫 클리어, 1장째": "dragon_1", "드래곤 (20층) 첫 클리어, 2장째": "dragon_2"},
                   "basis": {"섹터 카드 등급": "sector", "파티 평균 등급": "party"}},
    },
    "sub_character_fusion": {
        "columns": {"재료": "material", "대상": "target", "재료 1장당 합성치": "rate", "카드 1번으로 얻는 양": "per_card"},
        "values": {"material": {"같은 직업 캐릭터": "same_class", "다른 직업 캐릭터": "other_class",
                                "같은 직업의 하위 캐릭터": "same_class_sub", "다른 직업의 하위 캐릭터": "other_class_sub",
                                "같은 하위 캐릭터": "same_sub", "다른 하위 캐릭터": "other_sub", "직업 캐릭터": "class_to_sub"},
                   "target": {"직업 캐릭터": "class", "하위 캐릭터": "sub"}},
    },
    "character_roster": {
        "columns": {"직업": "class", "직업 캐릭터": "class_name", "하위 캐릭터": "sub_name", "하위 캐릭터 스킬": "sub_skills"},
        "values": {"class": CLASS_IDS},
    },
    "shop": {
        "columns": {"구매 방식": "method", "내용": "content", "가격": "price"},
        "values": {"method": {"직접 구매": "direct", "뽑기코인 1개": "coin1", "뽑기코인 10개": "coin10"}},
    },
    "boss_common_rules": {
        "columns": {"항목": "item", "정예보스": "elite_boss", "중간보스": "midboss",
                    "드래곤 하위 보스": "dragon_sub", "드래곤": "dragon"},
        "values": {"item": {"HP (같은 층 일반 몬 대비)": "hp_mult", "페이즈": "phases", "그로기 게이지": "groggy",
                            "공격 예고(텔레그래프)": "telegraph", "부위 파괴": "part_break", "제한 시간": "time_limit"}},
    },
    "elite_bosses": BOSS_SCHEMA, "midbosses": BOSS_SCHEMA, "dragon_subbosses": BOSS_SCHEMA, "dragons": BOSS_SCHEMA,
    **{f"floors_sector{i}": {**FLOOR_SCHEMA, "optional": True} for i in range(1, 7)},
    "status_effects": {
        "columns": {"상태이상": "status", "원인": "cause", "효과": "effect", "지속": "duration"},
        "values": {"status": STATUS_IDS},
    },
    "class_base_stats": {
        "columns": {"직업": "class", "힘": "str", "민첩": "dex", "지능": "int", "지혜": "wis",
                    "체력": "con", "주 스탯": "main_stat", "갑옷": "armor", "난이도": "difficulty"},
        "values": {"class": CLASS_IDS, "armor": {"천": "cloth", "경갑": "light", "중갑": "heavy"},
                   "main_stat": {"힘": "str", "민첩": "dex", "지능": "int", "힘·체력": "str|con",
                                 "힘·지혜": "str|wis", "민첩·지능": "dex|int"}},
        "keep_ko": ["class"],
    },
    "armor_weights": {
        "columns": {"갑옷 무게": "armor", "이동 속도": "move_speed", "강인도(슈퍼아머)": "poise", "특징": "note"},
        "values": {"armor": {"천": "cloth", "경갑": "light", "중갑": "heavy"}},
    },
    "common_actions": {
        "columns": {"동작": "action", "계수": "coef", "비고": "note"},
        "values": {"action": {"약공격 4타 콤보": "light_combo", "강공격": "heavy", "점프 공격": "jump_attack",
                              "대시 공격": "dash_attack", "잡기·던지기": "grab", "가드": "guard", "회피": "dodge"}},
    },
    "difficulty_combat": {
        "columns": {"항목": "item", "쉬움": "easy", "보통": "normal", "어려움": "hard"},
        "values": {"item": {"몬스터 HP": "monster_hp", "몬스터 공격력": "monster_attack",
                            "보스 공격 예고": "boss_telegraph", "드래곤 광폭화": "dragon_enrage",
                            "금화 보상": "gold_reward", "조건 미달 시": "under_requirement",
                            "섹터 카드 등급 (섹터 1~6)": "sector_card_grade",
                            "신화 세트 조각 (드래곤 재도전)": "mythic_set_pieces", "최고 등급": "max_grade"}},
    },
    "difficulty_dragon_requirements": {
        "columns": {"드래곤": "dragon", "쉬움": "easy", "보통": "normal", "어려움": "hard"},
    },
    **{f"monsters_tier{i}": MONSTER_SCHEMA for i in range(1, 6)},
}


def apply_schema(name: str, rows: list[list[str]]) -> list[list[str]]:
    schema = TABLE_SCHEMAS.get(name)
    if not schema:
        return rows
    if "by_index" in schema:
        header = list(schema["by_index"]) + rows[0][len(schema["by_index"]):]
    else:
        header = [schema["columns"].get(h, h) for h in rows[0]]
    missing = set(schema.get("columns", {})) - set(rows[0])
    if missing and not schema.get("optional", False):
        print(f"  ! {name}: xlsx에서 열을 찾지 못함 {sorted(missing)}")
    keep_ko = schema.get("keep_ko", [])
    derive: dict = schema.get("derive", {})
    body = []
    for r in rows[1:]:
        out = list(r)
        extra = []
        for i, col in enumerate(header):
            table = schema.get("values", {}).get(col)
            if col in keep_ko:
                extra.append(r[i])
            if table and r[i] in table:
                out[i] = table[r[i]]
            elif table and r[i] and col not in schema.get("partial_values", []):
                print(f"  ! {name}: '{col}' 열의 값 '{r[i]}'에 영어 id가 없음")
        for new_col, (src_col, table) in derive.items():
            extra.append(table.get(r[header.index(src_col)], ""))
        body.append(out + extra)
    return [header + [f"{c}_ko" for c in keep_ko] + list(derive)] + body


def cell_to_str(value: object) -> str:
    if value is None:
        return ""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    if isinstance(value, datetime):
        return value.isoformat()
    return str(value).strip()


def sheet_file_name(title: str) -> str:
    m = re.match(r"\s*(\d+)", title)
    if not m:
        raise ValueError(f"시트 이름에 번호가 없어요: {title!r}")
    num = int(m.group(1))
    return SHEET_NAMES.get(num, f"sheet_{num:02d}")


def convert(src: Path, out_dir: Path) -> int:
    wb = openpyxl.load_workbook(src, data_only=True, read_only=True)
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest: list[dict[str, object]] = []
    used: set[str] = set()

    for ws in wb.worksheets:
        if ws.title in SKIP_SHEETS or ws.sheet_state != "visible":
            continue
        name = sheet_file_name(ws.title)
        if name in used:
            raise ValueError(f"데이터 파일 이름이 겹쳐요: {name} ({ws.title})")
        used.add(name)

        rows = [[cell_to_str(v) for v in row] for row in ws.iter_rows(values_only=True)]
        rows = [r for r in rows if any(r)]  # 완전히 빈 줄 제거
        if not rows:
            continue
        width = max(i + 1 for r in rows for i, v in enumerate(r) if v)
        rows = [(r + [""] * width)[:width] for r in rows]
        rows = apply_schema(name, rows)

        csv_path = out_dir / f"{name}.csv"
        with csv_path.open("w", encoding="utf-8", newline="") as f:
            csv.writer(f, lineterminator="\n").writerows(rows)
        import_path = out_dir / f"{name}.csv.import"
        if not import_path.exists():
            import_path.write_text(IMPORT_KEEP, encoding="utf-8")

        manifest.append({"file": csv_path.name, "sheet": ws.title, "rows": len(rows) - 1})
        print(f"  {ws.title}  ->  data/{csv_path.name}  ({len(rows) - 1}행)")

    (out_dir / "_manifest.json").write_text(
        json.dumps({"source": src.name, "tables": manifest}, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return len(manifest)


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="게임데이터 xlsx → data/*.csv")
    parser.add_argument("--src", type=Path, default=DEFAULT_SRC, help="원본 xlsx 경로")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="출력 폴더 (기본 game/data)")
    args = parser.parse_args()
    if not args.src.exists():
        sys.exit(f"원본 xlsx를 찾을 수 없어요: {args.src}")
    print(f"변환: {args.src}")
    count = convert(args.src, args.out)
    print(f"완료: 표 {count}개 -> {args.out}")


if __name__ == "__main__":
    main()
