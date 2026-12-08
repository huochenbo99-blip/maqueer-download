# -*- coding: utf-8 -*-
"""在改名版基础上：1) 去掉 Henau 品牌字样（保留教务系统域名）；2) 给函数补中文备注；3) 重排分页。"""
import copy, re, sys
import docx
from docx.oxml.ns import qn
from docx.oxml import OxmlElement
from docx.text.paragraph import Paragraph
from docx.enum.text import WD_BREAK

SRC = '软著-源代码-改名版.docx'
OUT = '软著-源代码-提交版.docx'

BRAND = [
    ('HenauApp', 'MaqueerApp'),          # 同时覆盖 _HenauAppState
    ('com.hcb.henau_app', 'com.hcb.maqueer_app'),
    ('com/hcb/henau_app', 'com/hcb/maqueer_app'),
    ('henau/courier', 'maqueer/courier'),
]

# (行号, 声明行片段, 备注)
COMMENTS = [
    (12,  'Future<void> main() async', '// 入口：初始化绑定后直接起根组件，启动逻辑都放在 _startup 里'),
    (38,  'Future<void> _startup() async', '// 启动：先读隐私同意状态，同意过就恢复缓存，否则先走引导页'),
    (57,  'Future<void> _buildAppState() async', '// 缓存损坏或字段缺失时不让启动卡死，清掉重来即可'),
    (65,  'Future<void> _acceptAgreement() async', '// 记下同意的协议版本，协议改版后会重新弹一次'),
    (179, 'Future<void> init() async', '// 读本地缓存回填内存；这里不抛异常，缺什么就当没登录'),
    (190, 'Future<void> bindCardAccount(', '// 绑卡：先换 token，再拉一次余额确认卡号密码没问题'),
    (201, 'Future<String> _renewCardToken() async', '// token 快到期时提前续，避免请求打到一半失效'),
    (207, 'Future<String> _reloginCard() async', '// 续期失败再用保存的密码登一次，还不行就让用户手动处理'),
    (232, 'Future<EcardBarcodes> loadBarcodes() async', '// 付款码有时效，调用方自己控制刷新频率'),
    (245, 'Future<void> releaseCardBinding() async', '// 解绑同时清掉本地保存的卡号和密码'),
    (253, 'Future<void> onJwLoggedIn(', '// 教务登录成功后存 cookie，再拉一次课表'),
    (270, 'Future<void> refreshTimetable() async', '// 课表刷新：没有缓存验证码时先取一张'),
    (299, 'Future<void> _fetchTimetable(', '// 实际请求课表，验证码为空时按普通接口走'),
    (331, 'Future<void> signOutJw() async', '// 只清教务登录态，校园卡那边不动'),
    (627, 'static Future<void> init() async', '// 缓存 key 集中在这里，改字段名时要考虑旧版本数据'),
    (741, 'int weekOfTerm(String startDate)', '// 按开学日期推周次，跨年的学期也能算对'),
    (765, 'List<Course> coursesOnDay(', '// 同一门课可能挂多段周次，这里按周过滤'),
    (771, 'String periodsToString(', '// 节次转成 "1-2节" 这种展示格式'),
    (787, 'String relativeTimeText(int ms)', '// 超过一周就不再显示具体时间'),
    (860, 'void _keepSetCookies(HttpHeaders headers)', '// 教务一次会回多条 Set-Cookie，要逐条并进 cookie 容器'),
    (869, 'Future<JwResponse> dispatchRequest(', '// 请求统一走这里：带 cookie/UA/超时，返回登录页说明会话失效'),
    (989, 'Future<Uint8List> fetchCaptcha(', '// 验证码每次都变，seed 只给测试用'),
    (998, 'Future<List<Course>> queryTimetableCourses(', '// 课表接口需要班级名，班级从学生信息里取'),
    (1040, 'Future<List<GradeItem>> queryGrades(', '// 成绩按学年+学期查询，两个参数都不能省'),
    (1125, 'Future<List<ExamItem>> queryExams(', '// 考试安排要先定学期，再定轮次'),
    (1162, 'String removeHtmlTags(String s)', '// 教务返回的单元格里夹着标签和 &nbsp;，统一清掉'),
    (1171, 'List<int> weeksFromCell(', '// "1-8周(单)" 这类写法都要能解析'),
    (1202, 'int paletteIndex(String key)', '// 课程颜色按名字算，保证同一门课每次颜色一样'),
    (1210, 'String readSemesterName(String html)', '// 学期名在页面标题里，取不到就返回空串'),
    (1278, 'List<Course> readTimetable(', '// 按行解析课表，一行可能对应上午和下午两个时段'),
    (1406, 'List<ScoreDetail> readScoreDetails(', '// 平时分/期末分可能缺，缺的留空，不要补 0'),
    (1455, 'Future<void> _completeLogin(', '// 登录成功带着 cookie 回上一页，失败留在本页提示'),
    (1585, 'Future<void> _refreshData() async', '// 先拉等级成绩，再按学期补明细'),
    (1618, 'List<_Row> _mergeGradeRows(', '// 按课程名合并两份数据，没明细的保持原样'),
    (1831, 'String _levelByScore(double? n)', '// 分数换等级，边界值按教务口径卡'),
    (1870, 'Future<void> _refreshData() async', '// 先查学期列表，再查轮次，最后拉考试安排'),
    (2075, 'Future<void> _submitBind() async', '// 绑卡请求期间禁用按钮，防止重复提交'),
    (2101, 'Future<void> _pullPayCode() async', '// 付款码一分钟左右失效，页面上留手动刷新'),
    (2124, 'void _startCountdown()', '// 倒计时归零自动刷新付款码'),
    (2147, 'Future<void> _dropBinding() async', '// 解绑后本地状态一起清，避免残留 token'),
    (2800, 'Future<void> _enterApp() async', '// 同意协议后才进主界面'),
    (2984, 'private fun launchMapNavi(', '// 先试系统 geo: 协议，打不开再退回高德网页'),
]


def para_text(p):
    return ''.join(n.text or '' for n in p._p.findall('.//' + qn('w:t')))


def replace_brand(d, log):
    for n in d.element.body.iter(qn('w:t')):
        if not n.text:
            continue
        t = n.text
        for old, new in BRAND:
            t = t.replace(old, new)
        if t != n.text:
            log[0] += 1
            n.text = t


def add_comment(p, text):
    new_p = OxmlElement('w:p')
    if p._p.pPr is not None:
        new_p.append(copy.deepcopy(p._p.pPr))
    p._p.addprevious(new_p)
    para = Paragraph(new_p, p._parent)
    indent = len(para_text(p)) - len(para_text(p).lstrip())
    para.add_run(' ' * indent + text)


def main():
    apply = '--apply' in sys.argv
    d = docx.Document(SRC)
    n_text = [0]
    replace_brand(d, n_text)

    paras = list(d.paragraphs)
    # 校验锚点
    for idx, frag, _ in COMMENTS:
        if frag not in para_text(paras[idx]):
            raise SystemExit(f'锚点不匹配: {idx} {frag!r} -> {para_text(paras[idx])!r}')

    if apply:
        for idx, frag, cmt in sorted(COMMENTS, key=lambda x: -x[0]):
            add_comment(paras[idx], cmt)

    # 去掉旧分页符，每 50 行重新插入（遇到备注行顺延一行，避免备注和函数被分页拆开）
    if apply:
        for p in d.paragraphs:
            for br in list(p._p.iter(qn('w:br'))):
                if br.get(qn('w:type')) == 'page':
                    br.getparent().remove(br)
        count = 0
        paras = list(d.paragraphs)
        for p in paras[:-1]:
            count += 1
            is_comment = para_text(p).strip().startswith('//')
            if count >= 50 and not is_comment:
                p.add_run().add_break(WD_BREAK.PAGE)
                count = 0

    print(f"{'APPLIED' if apply else 'DRY-RUN'}: 品牌替换 {n_text[0]} 处, 备注 {len(COMMENTS)} 条, 总段落 {len(list(d.paragraphs))}")
    if apply:
        d.save(OUT)
        print('saved', OUT)


if __name__ == '__main__':
    main()
