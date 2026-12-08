# -*- coding: utf-8 -*-
"""改名脚本 v2：只在 w:t 文本节点层替换，保留分页符等非文本元素。"""
import re, sys, docx
from docx.oxml.ns import qn

SRC = '软著-源代码.backup-20261112-162849.docx'
OUT = '软著-源代码-改名版.docx'

MAP = {
    '_bootstrap': '_startup',
    '_initApp': '_buildAppState',
    '_onAgree': '_acceptAgreement',
    '_home': '_homeTab',
    'bindEcard': 'bindCardAccount',
    '_freshEcardToken': '_renewCardToken',
    '_reloginEcard': '_reloginCard',
    'refreshCard': 'reloadCardInfo',
    'barcodes': 'loadBarcodes',
    'unbindEcard': 'releaseCardBinding',
    'afterJwLogin': 'onJwLoggedIn',
    'reloadTimetable': 'refreshTimetable',
    'reloadTimetableWithCaptcha': 'refreshTimetableWithCaptcha',
    '_loadTimetableWith': '_fetchTimetable',
    'logoutJw': 'signOutJw',

    'setSupabaseUrl': 'saveSupabaseUrl',
    'setSupabaseAnonKey': 'saveSupabaseAnonKey',
    'setEcardToken': 'saveEcardToken',
    'setEcardAccount': 'saveEcardAccount',
    'readEcardPassword': 'loadEcardPassword',
    'setEcardPassword': 'saveEcardPassword',
    'setEcardCard': 'saveEcardCard',
    'clearEcard': 'wipeEcard',
    'setJwCookies': 'saveJwCookies',
    'clearJw': 'wipeJw',
    'setJwUserAgent': 'saveJwUserAgent',
    'setStudent': 'saveStudent',
    'setTimetable': 'saveTimetable',
    'setSemester': 'saveSemester',
    'setCalendarStart': 'saveCalendarStart',

    'currentWeek': 'weekOfTerm',
    'greeting': 'greetingText',
    'todayText': 'todayLabel',
    'coursesOfDay': 'coursesOnDay',
    'periodsText': 'periodsToString',
    'timeAgo': 'relativeTimeText',

    '_absorbCookies': '_keepSetCookies',
    'request': 'dispatchRequest',
    'studentInfo': 'queryStudentInfo',
    'semesters': 'listSemesters',
    'selectionCourses': 'querySelectionCourses',
    'timetableCourses': 'queryTimetableCourses',
    'grades': 'queryGrades',
    'scoreDetail': 'queryScoreDetail',
    'examSemesters': 'listExamSemesters',
    'examRounds': 'listExamRounds',
    'exams': 'queryExams',

    'stripTags': 'removeHtmlTags',
    'parseWeeks': 'weeksFromCell',
    'colorIndex': 'paletteIndex',
    'parseSemester': 'readSemesterName',
    'parseSelection': 'readSelectionCourses',
    'parseCourses': 'readTimetable',
    'parseGrades': 'readGrades',
    'parseExams': 'readExams',
    'parseScoreDetail': 'readScoreDetails',

    '_finish': '_completeLogin',
    '_load': '_refreshData',
    '_merge': '_mergeGradeRows',
    '_needLogin': '_loginPrompt',
    '_errorView': '_errorPanel',
    '_list': '_buildList',
    '_stat': '_summaryItem',
    '_gradeTile': '_gradeCell',
    '_levelFromScore': '_levelByScore',
    '_row': '_infoRow',
    '_bind': '_submitBind',
    '_loadCode': '_pullPayCode',
    '_startTimer': '_startCountdown',
    '_refreshBalance': '_pullBalance',
    '_unbind': '_dropBinding',
    '_bindForm': '_buildBindForm',
    '_bound': '_buildBoundView',
    '_balanceCard': '_buildBalanceCard',
    '_section': '_buildSectionTitle',
    '_open': '_openLegalDoc',
    '_continue': '_enterApp',
    '_bullet': '_bulletLine',
    '_link': '_docLink',
}

CALL_ONLY = {
    'captcha': 'fetchCaptcha',
    'openMap': 'launchMapNavi',
}

WORD = lambda n: re.compile(r'(?<![A-Za-z0-9_])' + re.escape(n) + r'(?![A-Za-z0-9_])')


def apply(text, counts):
    for old, new in MAP.items():
        text, n = WORD(old).subn(new, text)
        counts[old] += n
    for old, new in CALL_ONLY.items():
        pat = re.compile(r'(?<![A-Za-z0-9_])' + re.escape(old) + r'(?=\s*\()')
        text, n = pat.subn(new, text)
        counts[old] += n
    return text


def main():
    dry = '--apply' not in sys.argv
    d = docx.Document(SRC)
    counts = {k: 0 for k in list(MAP) + list(CALL_ONLY)}
    changed = 0
    for p in d.paragraphs:
        nodes = p._p.findall('.//' + qn('w:t'))
        if not nodes:
            continue
        old = ''.join(n.text or '' for n in nodes)
        new = apply(old, counts)
        if new == old:
            continue
        changed += 1
        if dry:
            continue
        nodes[0].text = new
        nodes[0].set('{http://www.w3.org/XML/1998/namespace}space', 'preserve')
        for n in nodes[1:]:
            n.text = ''
    print(f"{'DRY-RUN' if dry else 'APPLIED'}: 改动段落 {changed}，替换点 {sum(counts.values())}")
    if not dry:
        d.save(OUT)
        print("saved", OUT)


if __name__ == '__main__':
    main()
