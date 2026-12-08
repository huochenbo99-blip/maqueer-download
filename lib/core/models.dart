class EcardAccInfo {
  final String name;
  final String type;
  final double balance;

  const EcardAccInfo({required this.name, required this.type, required this.balance});

  factory EcardAccInfo.fromJson(Map<String, dynamic> j) => EcardAccInfo(
        name: (j['name'] ?? '').toString(),
        type: (j['type'] ?? '').toString(),
        balance: ((j['balance'] ?? 0) as num).toDouble() / 100,
      );

  Map<String, dynamic> toJson() => {'name': name, 'type': type, 'balance': (balance * 100).round()};
}

class EcardCard {
  final String account;
  final String name;
  final String cardName;
  final double balance;
  final double cardBalance;
  final double unsettle;
  final String sno;
  final String cardtype;
  final List<EcardAccInfo> accinfo;

  const EcardCard({
    required this.account,
    required this.name,
    required this.cardName,
    required this.balance,
    required this.cardBalance,
    required this.unsettle,
    required this.sno,
    required this.cardtype,
    required this.accinfo,
  });

  /// 付款码的 payacc：电子账户 type（如 "98489-000"）的后缀；没有电子账户用 "###"。
  String get payacc {
    for (final a in accinfo) {
      if (a.type.contains('-')) return a.type.split('-').last;
    }
    return '###';
  }

  /// 充值下单的 yktcard：学校 charge-app 默认使用卡号（card.account）；
  /// 电子账户 type 只用于付款码 payacc 和学校页面里的手动选择。
  String get rechargeAccount {
    if (account.isNotEmpty) return account;
    for (final a in accinfo) {
      if (a.type.isNotEmpty) return a.type;
    }
    return '';
  }

  factory EcardCard.fromJson(Map<String, dynamic> j) => EcardCard(
        account: (j['account'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        cardName: (j['cardName'] ?? j['card_name'] ?? '').toString(),
        balance: ((j['balance'] ?? 0) as num).toDouble(),
        cardBalance: ((j['cardBalance'] ?? 0) as num).toDouble(),
        unsettle: ((j['unsettle'] ?? 0) as num).toDouble(),
        sno: (j['sno'] ?? '').toString(),
        cardtype: (j['cardtype'] ?? '').toString(),
        accinfo: ((j['accinfo'] as List?) ?? const [])
            .map((e) => EcardAccInfo.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'account': account,
        'name': name,
        'cardName': cardName,
        'balance': balance,
        'cardBalance': cardBalance,
        'unsettle': unsettle,
        'sno': sno,
        'cardtype': cardtype,
        'accinfo': accinfo.map((e) => e.toJson()).toList(),
      };
}

class Course {
  final String code;
  final String name;
  final String teacher;
  final String location;
  final int weekday;
  final List<int> periods;
  final List<int> weeks;
  final int color;

  const Course({
    required this.code,
    required this.name,
    required this.teacher,
    required this.location,
    required this.weekday,
    required this.periods,
    required this.weeks,
    required this.color,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'teacher': teacher,
        'location': location,
        'weekday': weekday,
        'periods': periods,
        'weeks': weeks,
        'color': color,
      };

  factory Course.fromJson(Map<String, dynamic> j) => Course(
        code: (j['code'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        teacher: (j['teacher'] ?? '').toString(),
        location: (j['location'] ?? '').toString(),
        weekday: (j['weekday'] ?? 1) as int,
        periods: ((j['periods'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
        weeks: ((j['weeks'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
        color: (j['color'] ?? 0) as int,
      );
}

class Semester {
  final String code;
  final String name;
  const Semester({required this.code, required this.name});
}

class StudentInfo {
  final String id;
  final String name;
  final String className;
  final String grade;
  final String dept;
  final String major;

  const StudentInfo({
    this.id = '',
    this.name = '',
    this.className = '',
    this.grade = '',
    this.dept = '',
    this.major = '',
  });

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'className': className, 'grade': grade, 'dept': dept, 'major': major};

  factory StudentInfo.fromJson(Map<String, dynamic> j) => StudentInfo(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        className: (j['className'] ?? '').toString(),
        grade: (j['grade'] ?? '').toString(),
        dept: (j['dept'] ?? '').toString(),
        major: (j['major'] ?? '').toString(),
      );
}

class GradeItem {
  final String semester;
  final String code;
  final String name;
  final double credits;
  final String category;
  final String attribute;
  final String examType;
  final String nature;
  final String grade;

  const GradeItem({
    required this.semester,
    required this.code,
    required this.name,
    required this.credits,
    required this.category,
    required this.attribute,
    required this.examType,
    required this.nature,
    required this.grade,
  });
}

class ExamItem {
  final String code;
  final String name;
  final double credits;
  final String date;
  final int week;
  final String weekdayText;
  final String start;
  final String end;
  final String location;
  final String seat;

  const ExamItem({
    required this.code,
    required this.name,
    required this.credits,
    required this.date,
    required this.week,
    required this.weekdayText,
    required this.start,
    required this.end,
    required this.location,
    required this.seat,
  });

  DateTime? get startAt {
    final d = DateTime.tryParse('$date $start:00');
    return d;
  }

  /// 用于考试提醒的唯一标识。
  String get reminderKey => '$code|$date|$start|$name';

  factory ExamItem.fromJson(Map<String, dynamic> j) => ExamItem(
        code: (j['code'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        credits: (j['credits'] as num?)?.toDouble() ?? 0,
        date: (j['date'] ?? '').toString(),
        week: (j['week'] as num?)?.toInt() ?? 0,
        weekdayText: (j['weekdayText'] ?? '').toString(),
        start: (j['start'] ?? '').toString(),
        end: (j['end'] ?? '').toString(),
        location: (j['location'] ?? '').toString(),
        seat: (j['seat'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'credits': credits,
        'date': date,
        'week': week,
        'weekdayText': weekdayText,
        'start': start,
        'end': end,
        'location': location,
        'seat': seat,
      };
}

class ScoreDetail {
  final String semester;
  final String code;
  final String name;
  final double credits;
  final double hours;
  final String category;
  final String nature;
  final String examType;
  final String obtainType;
  final String score;
  final String remark;

  const ScoreDetail({
    required this.semester,
    required this.code,
    required this.name,
    required this.credits,
    required this.hours,
    required this.category,
    required this.nature,
    required this.examType,
    required this.obtainType,
    required this.score,
    required this.remark,
  });
}

class EcardTurnover {
  final String orderId;
  final double amount;
  final bool income;
  final String title;
  final String time;
  final String account;
  final String payName;
  final String remark;
  final double balance;
  final String typeId;

  const EcardTurnover({
    required this.orderId,
    required this.amount,
    required this.income,
    required this.title,
    required this.time,
    required this.account,
    required this.payName,
    required this.remark,
    required this.balance,
    required this.typeId,
  });

  static const _nameEn = {
    'recharge': '充值',
    'consume': '消费',
    'consumption': '消费',
    'refund': '退款',
    'transfer': '转账',
    'subsidy': '补助',
    'allowance': '补助',
    'withdraw': '提现',
    'withdrawals': '提现',
    'correction': '卡片校正',
    'adjust': '金额调整',
    'management': '管理费',
    'managefee': '管理费',
    'meal': '餐饮消费',
  };

  factory EcardTurnover.fromJson(Map<String, dynamic> j, {String myAccount = ''}) {
    // 真实接口（新开普 berserker）用 typeFrom 标记方向：1=收入，2=支出；
    // 记录里通常没有 type 字段，且收入/支出两条 fromAccount 都可能是本人卡号。
    final typeFrom = _intValue(j['typeFrom']);
    final type = _intValue(j['type']);
    final toAccount = (j['toAccount'] ?? '').toString();
    final fromAccount = (j['fromAccount'] ?? '').toString();
    final merchant = (j['toMerchant'] ?? j['merchant'] ?? '').toString();
    final nameEn = (j['nameEn'] ?? '').toString().toLowerCase();
    final turnoverType = (j['turnoverType'] ?? '').toString();
    final resume = (j['resume'] ?? '').toString();

    final keywordBlob = '$turnoverType $resume $merchant $nameEn'.toLowerCase();
    const incomeKeywords = [
      '充值', '圈存', '补助', '补贴', '退款', '退费', '发放', '奖金', '奖励',
      '收入', '入账', '转入', 'recharge', 'deposit', 'refund', 'income',
      'credit', 'subsidy', 'top-up', 'topup',
    ];
    final keywordIncome = incomeKeywords.any(keywordBlob.contains);

    final toIsMine = _accountMatches(toAccount, myAccount);
    final fromIsMine = _accountMatches(fromAccount, myAccount);
    final bool income;
    if (typeFrom == 1 || type == 1) {
      income = true;
    } else if (typeFrom == 2 || type == 2) {
      income = false;
    } else if (keywordIncome) {
      income = true;
    } else if (toIsMine && !fromIsMine) {
      income = true;
    } else if (fromIsMine && !toIsMine) {
      income = false;
    } else {
      income = false;
    }

    var title = turnoverType;
    if (title.isEmpty && nameEn.isNotEmpty) {
      title = _nameEn[nameEn] ?? resume;
    }
    if (title.isEmpty) title = merchant.isNotEmpty ? merchant : '交易';
    if (title.isEmpty) title = income ? '收入' : '支出';

    final accountRaw = income
        ? (fromAccount.isNotEmpty ? fromAccount : toAccount)
        : (toAccount.isNotEmpty ? toAccount : fromAccount);
    final date = (j['effectdateStr'] ?? j['jndatetimeStr'] ?? '').toString();

    return EcardTurnover(
      orderId: (j['orderId'] ?? '').toString(),
      // 收入必须以正数显示；部分流水会把收入记成负数。
      amount: _numValue(j['tranamt']).abs() / 100,
      income: income,
      title: title,
      time: date,
      account: accountRaw,
      payName: (j['payName'] ?? '').toString(),
      remark: (resume.isNotEmpty ? resume : merchant),
      balance: _numValue(j['ebagamt']) / 100,
      typeId: (j['typeId'] ?? '').toString(),
    );
  }

  static int? _intValue(dynamic raw) {
    if (raw is num) return raw.toInt();
    final text = (raw ?? '').toString().trim();
    return text.isEmpty ? null : int.tryParse(text);
  }

  static double _numValue(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse((raw ?? '').toString().trim()) ?? 0;
  }

  /// 卡号在接口里可能带后缀/分隔符（98489-000、2008xxxx），按数字后缀宽松匹配。
  static bool _accountMatches(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final da = a.replaceAll(RegExp(r'\D'), '');
    final db = b.replaceAll(RegExp(r'\D'), '');
    if (da.isEmpty || db.isEmpty) return false;
    return da == db ||
        da.endsWith(db) ||
        db.endsWith(da) ||
        (db.length >= 5 && da.startsWith(db)) ||
        (da.length >= 5 && db.startsWith(da));
  }
}

class EcardTurnoverPage {
  final List<EcardTurnover> records;
  final int total;
  final int pages;
  final int current;
  const EcardTurnoverPage({
    required this.records,
    required this.total,
    required this.pages,
    required this.current,
  });
}

class EcardFeeItem {
  final double minAmount;
  final double maxAmount;
  final List<double> presets;
  const EcardFeeItem({
    this.minAmount = 0.01,
    this.maxAmount = 1000,
    this.presets = const [20, 30, 50, 100, 200, 500],
  });
}
