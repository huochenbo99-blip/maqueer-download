import 'package:flutter_test/flutter_test.dart';
import 'package:henau_app/jw/jkingo_des.dart';

void main() {
  // 向量由原教务前端脚本 jkingo.des.js 的 strEnc(data, key, null, null) 生成。
  const vectors = [
    ['hello world!', '12345678', 'CE17AABE817314E937DC75060A0F09ACCBCEAB82E896A7C3'],
    ['_u=abc&_p=def', 'AbCdEfGh', '059772CE29CBDB39BB0DB959113F823DD5117EAB9640D66F06654140A2CFAC83'],
    ['a', 'k3y', 'ECEC3FFC0FB2EBC9'],
    ['测试中文', '12345678', 'E88802E32C13A92B'],
    ['0123456789abcdefghij', 'Zz9x8Y7w', 'A4A12B4FE381F1F445AD5EEFFE09F727BB8679FEAE7F522F6E7B561A87D252C10C0C760D7318B13F'],
  ];

  test('jkingo DES matches the original login script', () {
    for (final v in vectors) {
      expect(JkingoDes.strEnc(v[0], v[1]), v[2], reason: 'plain=${v[0]} key=${v[1]}');
    }
  });
}
