"""生成软著申请用的源代码 DOCX：前 30 页 + 后 30 页，每页 50 行。

用法：
    python tool/gen_soft_copyright.py

输出：
    docs/store/软著-源代码.docx

注意：
- 自动剔除 key.properties、jks 等敏感文件；
- 自动把 Supabase URL/发布 key 替换为 ***；
- 生成后请用 Word 打开检查页数、页眉和排版，再导出 PDF 提交。
"""

from __future__ import annotations

import re
from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.text import WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "store" / "软著-源代码.docx"

SOFTWARE = "麻雀儿校园课表查询软件"
VERSION = "V1.3.0"
PAGES = 60
LINES_PER_PAGE = 50

# 按功能模块排列，保证前后各 30 页覆盖主要代码
ORDER = [
    "lib/main.dart",
    "lib/app_state.dart",
    "lib/core/models.dart",
    "lib/core/storage.dart",
    "lib/core/time_utils.dart",
    "lib/jw/jw_service.dart",
    "lib/jw/jw_parser.dart",
    "lib/jw/jw_login_page.dart",
    "lib/ecard/ecard_service.dart",
    "lib/express/courier_models.dart",
    "lib/express/parcel_store.dart",
    "lib/express/courier_input_service.dart",
    "lib/express/express_page.dart",
    "lib/cloud/cloud_api.dart",
    "lib/forum/forum_page.dart",
    "lib/forum/forum_compose_page.dart",
    "lib/forum/forum_detail_page.dart",
    "lib/teachers/teachers_page.dart",
    "lib/teachers/teacher_detail_page.dart",
    "lib/widgets/stars.dart",
    "lib/legal/app_info.dart",
    "lib/legal/legal_texts.dart",
    "lib/pages/home_page.dart",
    "lib/pages/timetable_page.dart",
    "lib/pages/grades_page.dart",
    "lib/pages/exams_page.dart",
    "lib/pages/ecard_page.dart",
    "lib/pages/settings_page.dart",
    "lib/pages/root_page.dart",
    "lib/pages/legal_page.dart",
    "lib/pages/privacy_consent_page.dart",
    "android/app/src/main/kotlin/com/hcb/henau_app/MainActivity.kt",
]

REDACTIONS = [
    (re.compile(r"https://[^\s'\"]*supabase[^\s'\"]*", re.I), "***"),
    (re.compile(r"sb_publishable_[A-Za-z0-9_\-]+"), "***"),
    (re.compile(r"eyJ[A-Za-z0-9_\-]{20,}"), "***"),
]


def redact(text: str) -> str:
    for pattern, repl in REDACTIONS:
        text = pattern.sub(repl, text)
    return text


def collect_lines() -> list[str]:
    lines: list[str] = []
    seen: set[str] = set()
    for rel in ORDER:
        path = ROOT / rel
        if not path.exists():
            continue
        seen.add(rel)
        lines.append(f"// ===== {rel} =====")
        for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
            lines.append(redact(raw.replace("\t", "    ")))
    # 把 ORDER 里没列到的 Dart/Kotlin 文件补在后面（排除第三方和敏感文件）
    extras = []
    for path in sorted((ROOT / "lib").rglob("*.dart")):
        rel = path.relative_to(ROOT).as_posix()
        if rel not in seen:
            extras.append(rel)
    for path in sorted((ROOT / "android" / "app" / "src" / "main" / "kotlin").rglob("*.kt")):
        rel = path.relative_to(ROOT).as_posix()
        if rel not in seen:
            extras.append(rel)
    for rel in extras:
        path = ROOT / rel
        lines.append(f"// ===== {rel} =====")
        for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
            lines.append(redact(raw.replace("\t", "    ")))
    return lines


def set_run_font(run, size: float = 7.5):
    run.font.name = "Consolas"
    run.font.size = Pt(size)
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")


def add_page_number_field(paragraph):
    run = paragraph.add_run()
    fld_begin = OxmlElement("w:fldChar")
    fld_begin.set(qn("w:fldCharType"), "begin")
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = " PAGE "
    fld_end = OxmlElement("w:fldChar")
    fld_end.set(qn("w:fldCharType"), "end")
    run._r.append(fld_begin)
    run._r.append(instr)
    run._r.append(fld_end)
    set_run_font(run, 9)


def build_header(section):
    header = section.header
    p = header.paragraphs[0]
    p.alignment = 1
    run = p.add_run(f"{SOFTWARE} {VERSION}　第 ")
    set_run_font(run, 9)
    add_page_number_field(p)
    run = p.add_run(f" 页　共 {PAGES} 页")
    set_run_font(run, 9)


def main():
    lines = collect_lines()
    total_needed = PAGES * LINES_PER_PAGE
    if len(lines) >= total_needed:
        selected = lines[: total_needed // 2] + lines[-(total_needed // 2) :]
    else:
        selected = lines
        print(f"警告：源代码只有 {len(lines)} 行，不足 {total_needed} 行，将全部提交。")

    doc = Document()
    section = doc.sections[0]
    section.page_height = Cm(29.7)
    section.page_width = Cm(21.0)
    section.top_margin = Cm(1.5)
    section.bottom_margin = Cm(1.5)
    section.left_margin = Cm(1.6)
    section.right_margin = Cm(1.6)
    build_header(section)

    style = doc.styles["Normal"]
    style.paragraph_format.space_before = Pt(0)
    style.paragraph_format.space_after = Pt(0)
    style.paragraph_format.line_spacing = Pt(10.5)
    style.font.name = "Consolas"
    style.font.size = Pt(7.5)

    for i, line in enumerate(selected):
        p = doc.add_paragraph()
        run = p.add_run(line if line else " ")
        set_run_font(run)
        if (i + 1) % LINES_PER_PAGE == 0 and i + 1 < len(selected):
            p.add_run().add_break(WD_BREAK.PAGE)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(OUT)
    pages = (len(selected) + LINES_PER_PAGE - 1) // LINES_PER_PAGE
    print(f"已生成：{OUT}")
    print(f"提交行数：{len(selected)}，页数：{pages}")


if __name__ == "__main__":
    main()
