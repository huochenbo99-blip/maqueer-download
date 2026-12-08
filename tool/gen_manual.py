"""生成软著申请用的《软件说明书》DOCX 骨架，并插入已截取的界面图。"""

from pathlib import Path

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.shared import Cm, Pt

ROOT = Path(__file__).resolve().parents[1]
SHOTS = ROOT / "docs" / "store" / "screenshots" / "内部验证"
OUT = ROOT / "docs" / "store" / "软著-软件说明书.docx"


def set_cn_font(run, name="宋体", size=10.5, bold=False):
    run.font.name = name
    run.font.size = Pt(size)
    run.bold = bold
    run._element.rPr.rFonts.set(qn("w:eastAsia"), name)


def heading(doc, text, level=1):
    p = doc.add_heading(level=level)
    r = p.add_run(text)
    set_cn_font(r, "黑体", 16 if level == 1 else 13, True)


def para(doc, text, indent=True):
    p = doc.add_paragraph()
    if indent:
        p.paragraph_format.first_line_indent = Cm(0.74)
    p.paragraph_format.line_spacing = 1.5
    r = p.add_run(text)
    set_cn_font(r)


def image(doc, name, caption):
    path = SHOTS / name
    if path.exists():
        doc.add_picture(str(path), width=Cm(8.5))
        doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run(caption)
    set_cn_font(r, "宋体", 9)


def main():
    doc = Document()
    section = doc.sections[0]
    section.top_margin = Cm(2.4)
    section.bottom_margin = Cm(2.4)
    section.left_margin = Cm(2.6)
    section.right_margin = Cm(2.6)

    # 封面
    for _ in range(6):
        doc.add_paragraph()
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("麻雀儿校园课表查询软件")
    set_cn_font(r, "黑体", 26, True)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("V1.3.0")
    set_cn_font(r, "黑体", 18)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("软件说明书")
    set_cn_font(r, "黑体", 20, True)
    for _ in range(8):
        doc.add_paragraph()
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("2026 年 11 月")
    set_cn_font(r, "宋体", 12)
    doc.add_page_break()

    heading(doc, "一、软件概述")
    para(doc, "麻雀儿校园课表查询软件是一款面向在校学生的 Android 校园工具。用户在内置网页中登录学校教务系统后，可查看课表、成绩和考试安排；可选绑定校园卡查询余额、展示动态付款码；可手动记录快递单号和取件码；并提供校园论坛和教师评分功能。")
    para(doc, "本软件为个人开发的非官方工具，与学校、教务系统及校园卡平台无隶属关系。软件不收集用户手机号、短信、通讯录、位置、相册等个人信息；教务、校园卡和快递数据仅保存在本机，论坛和教师评分内容存储于 Supabase。")

    heading(doc, "二、运行环境")
    para(doc, "硬件环境：Android 手机，ARM64 架构，建议 2GB 以上内存。")
    para(doc, "软件环境：Android 12 及以上；首次使用需联网访问学校教务系统。")
    para(doc, "开发环境：Flutter 3.47、Dart 3.13、Kotlin、Android SDK 36。")

    heading(doc, "三、安装与首次启动")
    para(doc, "用户安装 APK 后首次打开，软件展示隐私政策和用户协议确认页。用户需阅读并勾选同意后才能继续；不同意则退出软件。同意前软件不初始化本地存储、不发起网络请求。")
    image(doc, "01-privacy-consent.png", "图 1 首次启动隐私政策确认页")

    heading(doc, "四、教务登录")
    para(doc, "在“我的”页面点击“登录教务”，软件打开内置 WebView 加载学校教务系统登录页。用户输入本人学号和密码完成登录，软件保存学校返回的会话 Cookie，用于后续查询课表、成绩和考试。")
    image(doc, "03-settings.png", "图 2 我的页面（含教务登录入口）")

    heading(doc, "五、课表查询")
    para(doc, "登录教务后，首页展示“今日课程”和当前教学周；点击底部“课表”进入周课表。课表按星期和节次排列，显示课程名称、教室和上课时间，支持切换周次，页面随手机屏幕自适应。")
    image(doc, "04-home-filled.png", "图 3 首页今日课程")
    image(doc, "05-timetable.png", "图 4 周课表")

    heading(doc, "六、成绩查询")
    para(doc, "在首页快捷入口点击“成绩”，软件并行请求学校教务系统的等级成绩和具体分数接口，按课程代码合并展示，并计算学分加权平均。")

    heading(doc, "七、考试查询")
    para(doc, "在首页快捷入口点击“考试”，软件请求学校教务系统考试安排接口，展示考试时间、考场和座位信息。")

    heading(doc, "八、校园卡")
    para(doc, "用户可使用学号和六位校园卡密码绑定校园卡。软件通过学校一卡通平台的数字安全键盘登录，查询卡号、余额和电子账户信息；绑定后可展示动态付款码。校园卡密码保存在 Android Keystore 中，付款码仅在内存中短暂展示，不写入本地存储。")

    heading(doc, "九、快递记录")
    para(doc, "用户可手动添加快递单号、取件码、快递公司和取件点，也可从剪贴板粘贴文本自动识别。软件按三期菜鸟驿站、老澡堂菜鸟驿站、京东校园服务站三个取件点归类，并支持标记已取、修改取件点、删除和地图导航。本版本不读取短信、不申请短信权限、不收集手机号。")

    heading(doc, "十、校园论坛与教师评分")
    para(doc, "校园论坛支持匿名发帖、回复、举报和删除自己的帖子，内容保留 7 天。教师评分支持匿名评分、评论和举报，教师名单从本机课表提取。论坛和教师评分数据通过 Supabase RPC 接口存储，使用每次安装随机生成的安装标识区分“我的帖子/我的评分”。举报达到阈值的内容自动隐藏。")

    heading(doc, "十一、设置与隐私合规")
    para(doc, "“我的”页面提供隐私政策、用户协议、权限说明入口，以及开发者、联系邮箱和 APP 备案号信息。软件仅申请网络访问权限；剪贴板仅在用户主动点击“从剪贴板识别”时读取一次。")

    heading(doc, "十二、技术特点")
    para(doc, "1. 使用 Flutter 构建跨平台界面，Android 端采用 Material 3 设计。")
    para(doc, "2. 教务登录使用 flutter_inappwebview 内置网页，避免在客户端保存教务密码。")
    para(doc, "3. 本地数据使用 shared_preferences，校园卡密码使用 flutter_secure_storage（Android Keystore）。")
    para(doc, "4. 论坛和教师评分使用 Supabase 的 security definer RPC，数据库表禁止直接访问。")
    para(doc, "5. 首次启动隐私确认、仅网络权限、关闭 allowBackup，满足应用商店隐私合规要求。")

    heading(doc, "十三、常见问题")
    para(doc, "1. 教务登录失效：学校会话过期后需重新登录一次。")
    para(doc, "2. 一卡通被顶号：校园卡平台单设备登录，与官方公众号/农宝小助手会互相顶号。")
    para(doc, "3. 论坛/教师评分无法加载：检查网络；Supabase 免费项目闲置 7 天会暂停，访问一次自动恢复。")
    para(doc, "4. 课表为空：学校课表接口调整或尚未发布课表，可在“我的”中刷新课表。")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(OUT)
    print(f"已生成：{OUT}")


if __name__ == "__main__":
    main()
