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
}

SKIP_SHEETS = {"목차"}
IMPORT_KEEP = '[remap]\n\nimporter="keep"\n'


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
