import 'package:flutter_test/flutter_test.dart';
import 'package:henau_app/core/models.dart';
import 'package:henau_app/ecard/ecard_service.dart';
import 'package:henau_app/update/update_service.dart';

void main() {
  test('compareVersions handles v-prefix and missing segments', () {
    expect(compareVersions('1.4.0', '1.3.0'), 1);
    expect(compareVersions('v1.4', '1.4.0'), 0);
    expect(compareVersions('1.4.1', '1.4'), 1);
    expect(compareVersions('1.3.9', '1.4.0'), -1);
    expect(compareVersions('2.0', '10.0'), -1);
  });

  test('assetForAbi picks arm64 or universal', () {
    const release = AppRelease(
      version: '1.4.0',
      tag: 'v1.4.0',
      notes: '',
      pageUrl: '',
      assets: [
        UpdateAsset(name: 'maqueer-v1.4.0-arm64.apk', url: 'arm'),
        UpdateAsset(name: 'maqueer-v1.4.0-universal.apk', url: 'uni'),
      ],
    );
    expect(release.assetForAbi('arm64-v8a')?.url, 'arm');
    expect(release.assetForAbi('x86_64')?.url, 'uni');
    expect(release.assetForAbi('')?.url, 'uni');
  });

  test('rechargeSign matches the official charge-app SHA256 scheme', () {
    final data = <String, String>{
      'feeitemid': '401',
      'appid': '56321',
      'tranamt': '100',
      'source': 'app',
      'synjones-auth': 'bearer TESTTOKEN',
      'yktcard': '123456',
      'synAccessSource': 'h5',
      'abstracts': '{"type":"recharge"}',
      'APP_ID': '56321',
      'TIMESTAMP': '20261123120000',
      'SIGN_TYPE': 'SHA256',
      'NONCE': 'abc123xyz789',
    };
    expect(
      EcardService.rechargeSign(data),
      '4299C23E83A7F51E4B60D1F23FD598B72B8255998E5E65C3F17873A0F354B908',
    );
  });

  test('EcardCard rechargeAccount defaults to card number, payacc uses suffix', () {
    const card = EcardCard(
      account: '123456',
      name: '测试',
      cardName: '校园卡',
      balance: 10,
      cardBalance: 0,
      unsettle: 0,
      sno: '2518',
      cardtype: '1',
      accinfo: [
        EcardAccInfo(name: '电子账户', type: '98489-000', balance: 10),
      ],
    );
    expect(card.rechargeAccount, '123456');
    expect(card.payacc, '000');
  });

  test('EcardTurnover parses expense and income records', () {
    final expense = EcardTurnover.fromJson({
      'orderId': 'A1',
      'tranamt': 1234,
      'type': 2,
      'toMerchant': '食堂',
      'toAccount': '98489',
      'effectdateStr': '2026-11-20 12:00:00',
      'turnoverType': '消费',
      'ebagamt': 5000,
    });
    expect(expense.amount, 12.34);
    expect(expense.income, isFalse);
    expect(expense.title, '消费');
    expect(expense.balance, 50.0);
    expect(expense.account, '98489');

    final income = EcardTurnover.fromJson({
      'tranamt': 10000,
      'type': 1,
      'fromAccount': 'BANK',
      'nameEn': 'recharge',
      'jndatetimeStr': '2026-11-21 09:00:00',
    });
    expect(income.income, isTrue);
    expect(income.title, '充值');
    expect(income.amount, 100.0);
  });

  test('EcardTurnover treats string type and negative income amounts correctly', () {
    final stringIncome = EcardTurnover.fromJson({
      'tranamt': '-5000',
      'type': '1',
      'turnoverType': '充值',
    });
    expect(stringIncome.income, isTrue);
    expect(stringIncome.amount, 50.0);

    final stringExpense = EcardTurnover.fromJson({
      'tranamt': '800',
      'type': '2',
      'toMerchant': '食堂',
    });
    expect(stringExpense.income, isFalse);
    expect(stringExpense.amount, 8.0);
  });

  test('EcardTurnover uses the real berserker typeFrom field', () {
    // 实际接口充值记录：没有 type 字段，fromAccount 也是本人卡号，toAccount=0
    final recharge = EcardTurnover.fromJson({
      'tranamt': 10000,
      'typeFrom': '1',
      'typeId': '2',
      'turnoverType': '充值',
      'fromAccount': '98489',
      'toAccount': 0,
      'resume': '微信支付转账',
      'cardBalance': 12710,
    }, myAccount: '98489');
    expect(recharge.income, isTrue);
    expect(recharge.amount, 100.0);
    expect(recharge.title, '充值');

    final payment = EcardTurnover.fromJson({
      'tranamt': 1000,
      'typeFrom': '2',
      'typeId': '4',
      'turnoverType': '二维码支付',
      'fromAccount': '98489',
      'toAccount': 1000144,
      'toMerchant': '龙子湖二餐厅二楼',
    }, myAccount: '98489');
    expect(payment.income, isFalse);
    expect(payment.amount, 10.0);
  });

  test('EcardTurnover falls back to account direction when type is missing', () {
    final income = EcardTurnover.fromJson({
      'tranamt': 2000,
      'toAccount': '98489-000',
      'fromAccount': 'BANK',
    }, myAccount: '98489');
    expect(income.income, isTrue);

    final expense = EcardTurnover.fromJson({
      'tranamt': 1500,
      'fromAccount': '2008123456',
      'toAccount': 'MERCHANT',
    }, myAccount: '2008123456');
    expect(expense.income, isFalse);
  });

  test('EcardTurnover falls back to keywords for refunds and subsidies', () {
    final subsidy = EcardTurnover.fromJson({
      'tranamt': 30000,
      'resume': '国家助学金补助',
    });
    expect(subsidy.income, isTrue);
    expect(subsidy.amount, 300.0);

    final plain = EcardTurnover.fromJson({'tranamt': 1200});
    expect(plain.income, isFalse);
  });
}
