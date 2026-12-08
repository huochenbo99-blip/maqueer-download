import '../core/models.dart';

const _weekdayMap = {'一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '日': 7, '天': 7};
const _gradeBuckets = ['优秀', '良好', '中等', '及格', '不及格'];

String stripTags(String s) => s
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll(RegExp(r'&ensp;|&nbsp;|&#160;'), ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

List<int> parseWeeks(String text, [String oddEven = '']) {
  final weeks = <int>{};
  final clean = text.replaceAll('周', '').trim();
  for (final part in clean.split(RegExp(r'[,，]'))) {
    final m = RegExp(r'^(\d+)\s*-\s*(\d+)$').firstMatch(part.trim());
    if (m != null) {
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2)!);
      for (var w = a; w <= b; w++) {
        weeks.add(w);
      }
    } else if (RegExp(r'^\d+$').hasMatch(part.trim())) {
      weeks.add(int.parse(part.trim()));
    }
  }
  var list = weeks.toList()..sort();
  final oe = oddEven.trim();
  if (oe.contains('单')) list = list.where((w) => w.isOdd).toList();
  if (oe.contains('双')) list = list.where((w) => w.isEven).toList();
  return list;
}

({int weekday, List<int> periods})? parsePeriod(String text) {
  final m = RegExp(r'([一二三四五六日天])\s*\[\s*(\d+)\s*(?:-\s*(\d+))?\s*节\s*\]').firstMatch(text);
  if (m == null) return null;
  final start = int.parse(m.group(2)!);
  final end = m.group(3) == null ? start : int.parse(m.group(3)!);
  final periods = <int>[for (var p = start; p <= end; p++) p];
  return (weekday: _weekdayMap[m.group(1)!]!, periods: periods);
}

int colorIndex(String key) {
  var h = 0;
  for (final c in key.codeUnits) {
    h = (h * 31 + c) & 0xffffffff;
  }
  return h % 8;
}

String parseSemester(String html) {
  final m = RegExp(r'(\d{4}-\d{4}学年第[一二]学期)').firstMatch(html);
  return m?.group(1) ?? '';
}

/// 个人选课结果页（无需验证码）→ 课表条目
List<Course> parseSelection(String html) {
  final out = <Course>[];
  for (final row in RegExp(r'<tr[^>]*>([\s\S]*?)</tr>').allMatches(html)) {
    final raw = row.group(1)!;
    final cells = RegExp(r'<td[^>]*>([\s\S]*?)</td>')
        .allMatches(raw)
        .map((m) => stripTags(m.group(1)!))
        .toList();
    if (cells.length < 13) continue;

    String? courseCell;
    for (final c in cells) {
      if (RegExp(r'^\[[^\]]+\]').hasMatch(c)) {
        courseCell = c;
        break;
      }
    }
    if (courseCell == null) continue;
    final cm = RegExp(r'^\[([^\]]*)\](.*)$').firstMatch(courseCell);
    if (cm == null) continue;
    final code = cm.group(1)!.trim();
    final name = cm.group(2)!.trim();
    if (name.isEmpty) continue;

    final tm = RegExp(r'''showTeacherInfo\([^)]*\)['"]?\s*>\s*([^<]+)<''').firstMatch(raw);
    final teacher = tm?.group(1)?.trim() ?? '';

    String? timeCell;
    for (final c in cells) {
      if (c.contains('周') && c.contains('[')) {
        timeCell = c;
        break;
      }
    }
    if (timeCell == null) continue;

    for (final seg in timeCell.split(RegExp(r'[；;]'))) {
      final m = RegExp(r'^(.*?)周(?:[（(]([单双])[）)])?\s*([一二三四五六日])\[(\d+)(?:-(\d+))?节?\]\s*(.*)$')
          .firstMatch(seg.trim());
      if (m == null) continue;
      final weeks = parseWeeks(m.group(1) ?? '', m.group(2) ?? '');
      if (weeks.isEmpty) continue;
      final start = int.parse(m.group(4)!);
      final end = m.group(5) == null ? start : int.parse(m.group(5)!);
      final location = (m.group(6) ?? '').replaceAll(RegExp(r'[（(]\d+[）)]\s*$'), '').trim();
      out.add(Course(
        code: code,
        name: name,
        teacher: teacher,
        location: location,
        weekday: _weekdayMap[m.group(3)!]!,
        periods: [for (var p = start; p <= end; p++) p],
        weeks: weeks,
        color: colorIndex(code + name),
      ));
    }
  }
  out.sort((a, b) => a.weekday != b.weekday ? a.weekday - b.weekday : a.periods.first - b.periods.first);
  return out;
}

/// 课程课表（格式二）→ 按班级过滤的跟班课程（需要验证码的兜底路径）
List<Course> parseCourses(String html, String className) {
  final courses = <Course>[];
  final seen = <String>{};
  final blocks = html.split('课程：[').skip(1);

  for (final block in blocks) {
    final head = RegExp(r'^([^\]]*)\]([^<]*)').firstMatch(block);
    if (head == null) continue;
    final code = head.group(1)!.trim();
    final name = head.group(2)!.trim();
    if (name.isEmpty) continue;

    var lastTeacher = '';
    var lastComposition = '';
    for (final row in RegExp(r'<tr>([\s\S]*?)</tr>').allMatches(block)) {
      final cells = RegExp(r'<td[^>]*>([\s\S]*?)</td>')
          .allMatches(row.group(1)!)
          .map((m) => stripTags(m.group(1)!))
          .toList();
      if (cells.length < 11) continue;
      final teacher = cells[0];
      final section = cells[1];
      final composition = cells[6];
      final weeksRaw = cells[7];
      final oddEven = cells[8];
      final periodRaw = cells[9];
      final place = cells[10];
      if (teacher.isNotEmpty) lastTeacher = teacher;
      final isContinuation = composition.isEmpty && teacher.isEmpty && section.isEmpty;
      if (composition.isNotEmpty) lastComposition = composition;
      final comp = composition.isNotEmpty ? composition : (isContinuation ? lastComposition : '');
      if (!comp.contains(className)) continue;

      final period = parsePeriod(periodRaw);
      if (period == null) continue;
      final weeks = parseWeeks(weeksRaw, oddEven);
      if (weeks.isEmpty) continue;

      final key = [code, period.weekday, period.periods.join('-'), place, weeksRaw, oddEven].join('|');
      if (!seen.add(key)) continue;

      courses.add(Course(
        code: code,
        name: name,
        teacher: (teacher.isNotEmpty ? teacher : lastTeacher).replaceAll(RegExp(r'^\[[^\]]*\]'), '').trim(),
        location: place,
        weekday: period.weekday,
        periods: period.periods,
        weeks: weeks,
        color: colorIndex(code + name),
      ));
    }
  }
  courses.sort((a, b) => a.weekday != b.weekday ? a.weekday - b.weekday : a.periods.first - b.periods.first);
  return courses;
}

List<GradeItem> parseGrades(String html) {
  final out = <GradeItem>[];
  var semester = '';
  for (final row in RegExp(r'''<tr id=['"]tr\d+['"][^>]*>([\s\S]*?)</tr>''').allMatches(html)) {
    final cells = RegExp(r'<td[^>]*>([\s\S]*?)</td>')
        .allMatches(row.group(1)!)
        .map((m) => stripTags(m.group(1)!))
        .toList();
    if (cells.length < 12) continue;
    if (cells[0].isNotEmpty) semester = cells[0];
    final course = cells[1];
    if (course.isEmpty) continue;
    final cm = RegExp(r'^\[([^\]]*)\](.*)$').firstMatch(course);
    final code = cm?.group(1)?.trim() ?? '';
    final name = cm?.group(2)?.trim() ?? course;

    var grade = '';
    for (var i = 7; i < 12; i++) {
      if (cells[i] == '√') {
        grade = _gradeBuckets[i - 7];
        break;
      }
    }
    out.add(GradeItem(
      semester: semester,
      code: code,
      name: name,
      credits: double.tryParse(cells[2]) ?? 0,
      category: cells[3],
      attribute: cells[4],
      examType: cells[5],
      nature: cells[6],
      grade: grade,
    ));
  }
  return out;
}

List<ExamItem> parseExams(String html) {
  final out = <ExamItem>[];
  for (final row in RegExp(r'<tr[^>]*>([\s\S]*?)</tr>').allMatches(html)) {
    final cells = RegExp(r'<td[^>]*>([\s\S]*?)</td>')
        .allMatches(row.group(1)!)
        .map((m) => stripTags(m.group(1)!))
        .toList();
    if (cells.length < 5) continue;
    final cm = RegExp(r'^\[([^\]]*)\](.*)$').firstMatch(cells[0]);
    if (cm == null) continue;

    final tm = RegExp(r'^(\d{4}-\d{2}-\d{2})\((\d+)周\s*([^)]+)\)\s*(\d{1,2}:\d{2})\s*-\s*(\d{1,2}:\d{2})$')
        .firstMatch(cells[2]);
    if (tm == null) continue;

    final location = cells[3];
    out.add(ExamItem(
      code: cm.group(1)!.trim(),
      name: cm.group(2)!.trim(),
      credits: double.tryParse(cells[1]) ?? 0,
      date: tm.group(1)!,
      week: int.tryParse(tm.group(2)!) ?? 0,
      weekdayText: tm.group(3)!.trim(),
      start: tm.group(4)!.padLeft(5, '0'),
      end: tm.group(5)!.padLeft(5, '0'),
      location: location,
      seat: cells[4],
    ));
  }
  return out;
}

/// 学业成绩明细（含具体分数），来源 xscj.stuckcj_data.jsp
List<ScoreDetail> parseScoreDetail(String html) {
  final out = <ScoreDetail>[];
  final parts = html.split('学年学期：');
  for (var i = 1; i < parts.length; i++) {
    final sm = RegExp(r'^([^<]+)').firstMatch(parts[i]);
    final semester = sm?.group(1)?.trim() ?? '';
    for (final row in RegExp(r'<tr[^>]*>([\s\S]*?)</tr>').allMatches(parts[i])) {
      final c = RegExp(r'<td[^>]*>([\s\S]*?)</td>')
          .allMatches(row.group(1)!)
          .map((m) => stripTags(m.group(1)!))
          .toList();
      if (c.length < 10) continue;
      final cm = RegExp(r'^\[([^\]]*)\](.*)$').firstMatch(c[1]);
      if (cm == null) continue;
      out.add(ScoreDetail(
        semester: semester,
        code: cm.group(1)!.trim(),
        name: cm.group(2)!.trim(),
        credits: double.tryParse(c[2]) ?? 0,
        hours: double.tryParse(c[3]) ?? 0,
        category: c[4],
        nature: c[5],
        examType: c[6],
        obtainType: c[7],
        score: c[8],
        remark: c[9],
      ));
    }
  }
  return out;
}
