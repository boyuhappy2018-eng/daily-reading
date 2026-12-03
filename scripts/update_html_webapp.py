"""Injects Days 8-28 and Craft Notes #7-24 from Curriculum_Month1_Units2_to_4.json into DailyReading_Universal_Preview.html."""
import json
from pathlib import Path

html_path = Path("/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d0a4d6cf-181d-44b9-8c16-87b4b0f81c0b/DailyReading_Universal_Preview.html")
pack_path = Path("/home/antigravity/DailyReading/Packages/DailyReadingCore/Sources/DailyReadingCore/Resources/Curriculum_Month1_Units2_to_4.json")

html = html_path.read_text(encoding="utf-8")
pack = json.loads(pack_path.read_text(encoding="utf-8"))

new_readings = []
for r in pack["readings"]:
    obj = {
        "dayNumber": r["dayNumber"],
        "dateBJT": r["dateBJT"],
        "unitNumber": r["unitNumber"],
        "unitTheme": r["unitTheme"],
        "era": r.get("eraLabel", "World Canon"),
        "genre": r.get("genreLabel", "Literature"),
        "author": r["author"],
        "workTitle": r["workTitle"],
        "excerptLabel": r["excerptLabel"],
        "year": r["year"],
        "sourceLabel": r["sourceLabel"],
        "sourceURL": r["sourceURL"],
        "estimatedMinutes": r["estimatedMinutes"],
        "isExcerpt": r["isExcerpt"],
        "textBlocks": r["textBlocks"],
        "authorBackground": r["authorBackground"],
        "vocabulary": r["vocabulary"],
        "openQuestion": r["openQuestion"],
        "quiz": r["quiz"],
        "completed": False,
        "score": None,
        "userAnswers": None,
        "personalReflection": "",
    }
    if r.get("translator"):
        obj["translator"] = r["translator"]
    if r.get("isExcerpt") and r.get("excerptContext"):
        obj["excerptContext"] = r["excerptContext"]
    if r.get("unitSynthesis"):
        syn = r["unitSynthesis"]
        obj["unitSynthesis"] = {
            "headline": syn["synthesisHeadline"],
            "body": " ".join(syn["intellectualSynthesis"])
        }
    new_readings.append(obj)

new_notes = []
for n in pack["craftNotes"]:
    new_notes.append({
        "noteNumber": n["noteNumber"],
        "category": n["category"],
        "title": n["title"],
        "linked": n.get("linkedReadingLabel", ""),
        "legend": n.get("notationLegend") or n["category"],
        "readCompleted": False,
        "summary": " ".join(n.get("keyTakeaways", []))
    })

anchor_readings = '          completed: false, score: null, userAnswers: null, personalReflection: ""\n        }\n      ],\n      craftNotes:'
assert anchor_readings in html, "Readings anchor missing"
extra_readings_js = ",\n" + ",\n".join("        " + json.dumps(item, ensure_ascii=False) for item in new_readings)
html = html.replace(
    anchor_readings,
    '          completed: false, score: null, userAnswers: null, personalReflection: ""\n        }' + extra_readings_js + '\n      ],\n      craftNotes:',
    1
)

anchor_notes = 'summary: "Romantic lyrics pair song-like metrical simplicity with multi-layered symbols that resist flat allegory." }\n      ],'
assert anchor_notes in html, "Notes anchor missing"
extra_notes_js = ",\n" + ",\n".join("        " + json.dumps(item, ensure_ascii=False) for item in new_notes)
html = html.replace(
    anchor_notes,
    'summary: "Romantic lyrics pair song-like metrical simplicity with multi-layered symbols that resist flat allegory." }' + extra_notes_js + '\n      ],',
    1
)

html = html.replace("Week 1 (Days 1–7)", "Month 1 (Days 1–28 · 3-Year Runway)")
html_path.write_text(html, encoding="utf-8")
# Also mirror a copy inside the project directory for easy local access
mirror_path = Path("/home/antigravity/DailyReading/DailyReading_Offline_WebApp.html")
mirror_path.write_text(html, encoding="utf-8")
print("Updated HTML preview & mirrored offline web app successfully.")
