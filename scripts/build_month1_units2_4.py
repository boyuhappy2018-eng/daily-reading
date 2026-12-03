"""Generates and validates Curriculum_Month1_Units2_to_4.json (Days 8-28, Craft Notes #7-24, Weekly Craft Quizzes #2-4)."""

import json
import os
from pathlib import Path

from build_unit2_data import get_unit2_readings, get_unit2_craft_notes, get_week2_quiz
from build_unit3_data import get_unit3_readings, get_unit3_craft_notes, get_week3_quiz
from build_unit4_data import get_unit4_readings, get_unit4_craft_notes, get_week4_quiz


def validate_pack(payload):
    readings = payload["readings"]
    notes = payload["craftNotes"]
    quizzes = payload["weeklyCraftQuizzes"]

    assert [r["dayNumber"] for r in readings] == list(range(8, 29)), "Days must be 8..28"
    assert [n["noteNumber"] for n in notes] == list(range(7, 25)), "Craft notes must be 7..24"
    assert [q["weekNumber"] for q in quizzes] == [2, 3, 4], "Weekly quizzes must be 2, 3, 4"

    for r in readings:
        day = r["dayNumber"]
        assert len(r["textBlocks"]) > 0, f"Day {day} missing textBlocks"
        assert len(r["vocabulary"]) == 5, f"Day {day} must have 5 vocab words"
        assert len(r["quiz"]) == 3, f"Day {day} must have 3 MCQs"
        if r["isExcerpt"]:
            assert r.get("excerptContext", "").strip(), f"Day {day} excerpt missing excerptContext"
        else:
            assert "excerptContext" not in r, f"Day {day} non-excerpt must omit excerptContext"
        if day in (14, 21, 28):
            assert "unitSynthesis" in r and r["unitSynthesis"], f"Day {day} missing unitSynthesis"

    for q in quizzes:
        assert len(q["questions"]) == 6, f"Week {q['weekNumber']} quiz must have 6 questions"
        assert len(q["noteNumbersCovered"]) == 6, f"Week {q['weekNumber']} must cover 6 craft notes"


def main():
    readings = get_unit2_readings() + get_unit3_readings() + get_unit4_readings()
    craft_notes = get_unit2_craft_notes() + get_unit3_craft_notes() + get_unit4_craft_notes()
    weekly_quizzes = [get_week2_quiz(), get_week3_quiz(), get_week4_quiz()]

    payload = {
        "readings": readings,
        "craftNotes": craft_notes,
        "weeklyCraftQuizzes": weekly_quizzes,
        "monthlyExams": []
    }

    validate_pack(payload)

    repo_root = Path(__file__).resolve().parent.parent
    out_path = repo_root / "Packages" / "DailyReadingCore" / "Sources" / "DailyReadingCore" / "Resources" / "Curriculum_Month1_Units2_to_4.json"
    out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
