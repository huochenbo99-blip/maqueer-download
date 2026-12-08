# -*- coding: utf-8 -*-
"""按参考件（高校固定资产系统·程序鉴别材料）的排版重排提交版：

- 正文 10.5pt（五号），西文 Times New Roman，中文宋体
- 固定行距 14 磅，段前段后 0
- 页边距：上下 2.5cm，左右 3.17cm；页眉 1.5cm / 页脚 1.75cm
- 去掉手工分页符，交给 Word 按 50 行/页自动分页
- 保留页眉（软件名+版本+页码）和文件分隔行
"""
import shutil
import time

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.shared import Cm, Pt

SRC = '软著-源代码-提交版.docx'
BACKUP = f'软著-源代码-提交版_备份_{time.strftime("%Y%m%d_%H%M%S")}.docx'

W = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
def q(tag):
    return W + tag

shutil.copy2(SRC, BACKUP)
print('backup ->', BACKUP)

doc = Document(SRC)

# --- 文档默认字体：中文宋体，西文 Times New Roman ---
styles_el = doc.styles.element
rpr_default = styles_el.find(q('docDefaults')).find(q('rPrDefault')).find(q('rPr'))
rfonts = rpr_default.find(q('rFonts'))
rfonts.set(qn('w:ascii'), 'Times New Roman')
rfonts.set(qn('w:hAnsi'), 'Times New Roman')
rfonts.set(qn('w:eastAsia'), '宋体')
rfonts.set(qn('w:cs'), 'Times New Roman')

# --- 去掉默认段后 10 磅 / 1.15 倍行距 ---
ppr_default = styles_el.find(q('docDefaults')).find(q('pPrDefault')).find(q('pPr'))
if ppr_default is not None:
    for el in ppr_default.findall(q('spacing')):
        ppr_default.remove(el)

# --- Normal 样式：五号、两端对齐、固定行距 14 磅 ---
normal = doc.styles['Normal']
normal.font.name = 'Times New Roman'
normal.font.size = Pt(10.5)
normal_rfonts = normal.element.get_or_add_rPr().get_or_add_rFonts()
normal_rfonts.set(qn('w:ascii'), 'Times New Roman')
normal_rfonts.set(qn('w:hAnsi'), 'Times New Roman')
normal_rfonts.set(qn('w:eastAsia'), '宋体')
normal_rfonts.set(qn('w:cs'), 'Times New Roman')
npf = normal.paragraph_format
npf.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
npf.line_spacing = Pt(14)
npf.space_before = Pt(0)
npf.space_after = Pt(0)

# --- 每个段落：固定行距 14 磅，整段字体归位 ---
for p in doc.paragraphs:
    pf = p.paragraph_format
    pf.line_spacing = Pt(14)
    pf.space_before = Pt(0)
    pf.space_after = Pt(0)
    pf.alignment = None  # 交给 Normal 的两端对齐，与参考件一致
    for r in p.runs:
        rf = r._r.get_or_add_rPr().get_or_add_rFonts()
        rf.set(qn('w:ascii'), 'Times New Roman')
        rf.set(qn('w:hAnsi'), 'Times New Roman')
        rf.set(qn('w:eastAsia'), '宋体')
        rf.set(qn('w:cs'), 'Times New Roman')
        rf.set(qn('w:hint'), 'eastAsia')

# --- 去掉手工分页符（参考件不手工分页，靠行距自然每页 50 行）---
breaks = [br for br in doc.element.body.iter(qn('w:br'))
          if br.get(qn('w:type')) == 'page']
for br in breaks:
    br.getparent().remove(br)
print('removed page breaks:', len(breaks))

# --- 页面：A4，边距与参考件一致，行网格 15.6 磅 ---
sec = doc.sections[0]
sec.top_margin = Cm(2.5)
sec.bottom_margin = Cm(2.5)
sec.left_margin = Cm(3.17)
sec.right_margin = Cm(3.17)
sec.header_distance = Cm(1.5)
sec.footer_distance = Cm(1.75)
sect_pr = sec._sectPr
grid = sect_pr.find(q('docGrid'))
grid.set(qn('w:type'), 'lines')
grid.set(qn('w:linePitch'), '312')
grid.set(qn('w:charSpace'), '0')

doc.save(SRC)
print('saved', SRC, 'paragraphs:', len(doc.paragraphs))
