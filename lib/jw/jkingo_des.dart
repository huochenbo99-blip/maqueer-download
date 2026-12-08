/// 金智（KingoSoft）CAS 登录用的 DES 加密，逐行移植自教务前端
/// `jkingo.des.js` 的 `strEnc(data, key, null, null)`。
///
/// 注意：这不是标准 DES 库（位序约定与 openssl 不同），必须按原脚本的
/// 位数组算法实现；测试向量由原 JS 脚本生成（test/jkingo_des_test.dart）。
class JkingoDes {
  static String strEnc(String data, String key) {
    final keyBlocks = _getKeyBytes(key);
    if (keyBlocks.isEmpty) throw ArgumentError('DES key is empty');
    final out = StringBuffer();
    final full = data.length ~/ 4;
    for (var i = 0; i < full; i++) {
      out.write(_encryptBlock(_strToBt(data.substring(i * 4, i * 4 + 4)), keyBlocks));
    }
    if (data.length % 4 > 0) {
      out.write(_encryptBlock(_strToBt(data.substring(full * 4)), keyBlocks));
    }
    return out.toString();
  }

  static String _encryptBlock(List<int> bits, List<List<int>> keys) {
    var block = bits;
    for (final key in keys) {
      block = _enc(block, key);
    }
    return _bt64ToHex(block);
  }

  static List<List<int>> _getKeyBytes(String key) {
    final blocks = <List<int>>[];
    final full = key.length ~/ 4;
    for (var i = 0; i < full; i++) {
      blocks.add(_strToBt(key.substring(i * 4, i * 4 + 4)));
    }
    if (key.length % 4 > 0) {
      blocks.add(_strToBt(key.substring(full * 4)));
    }
    return blocks;
  }

  /// 4 个字符 → 64 位（每个字符 16 位，高位在前，不足补 0）。
  static List<int> _strToBt(String str) {
    final bt = List<int>.filled(64, 0);
    for (var i = 0; i < 4; i++) {
      final code = i < str.length ? str.codeUnitAt(i) : 0;
      for (var j = 0; j < 16; j++) {
        bt[i * 16 + j] = (code >> (15 - j)) & 1;
      }
    }
    return bt;
  }

  static List<int> _enc(List<int> dataByte, List<int> keyByte) {
    final keys = _generateKeys(keyByte);
    final ip = _initPermute(dataByte);
    var left = ip.sublist(0, 32);
    var right = ip.sublist(32);
    for (var i = 0; i < 16; i++) {
      final tempLeft = List<int>.from(left);
      left = List<int>.from(right);
      final tempRight = _xor(
        _pPermute(_sBoxPermute(_xor(_expandPermute(right), keys[i]))),
        tempLeft,
      );
      right = tempRight;
    }
    final finalData = List<int>.filled(64, 0);
    for (var i = 0; i < 32; i++) {
      finalData[i] = right[i];
      finalData[32 + i] = left[i];
    }
    return _finallyPermute(finalData);
  }

  static List<int> _initPermute(List<int> originalData) {
    final ipByte = List<int>.filled(64, 0);
    var m = 1;
    var n = 0;
    for (var i = 0; i < 4; i++, m += 2, n += 2) {
      var k = 0;
      for (var j = 7; j >= 0; j--, k++) {
        ipByte[i * 8 + k] = originalData[j * 8 + m];
        ipByte[i * 8 + k + 32] = originalData[j * 8 + n];
      }
    }
    return ipByte;
  }

  static List<int> _expandPermute(List<int> rightData) {
    final ep = List<int>.filled(48, 0);
    for (var i = 0; i < 8; i++) {
      ep[i * 6 + 0] = i == 0 ? rightData[31] : rightData[i * 4 - 1];
      ep[i * 6 + 1] = rightData[i * 4 + 0];
      ep[i * 6 + 2] = rightData[i * 4 + 1];
      ep[i * 6 + 3] = rightData[i * 4 + 2];
      ep[i * 6 + 4] = rightData[i * 4 + 3];
      ep[i * 6 + 5] = i == 7 ? rightData[0] : rightData[i * 4 + 4];
    }
    return ep;
  }

  static List<int> _xor(List<int> a, List<int> b) {
    final out = List<int>.filled(a.length, 0);
    for (var i = 0; i < a.length; i++) {
      out[i] = a[i] ^ b[i];
    }
    return out;
  }

  static List<int> _sBoxPermute(List<int> expandByte) {
    final sBoxByte = List<int>.filled(32, 0);
    for (var m = 0; m < 8; m++) {
      final i = expandByte[m * 6 + 0] * 2 + expandByte[m * 6 + 5];
      final j = expandByte[m * 6 + 1] * 8 +
          expandByte[m * 6 + 2] * 4 +
          expandByte[m * 6 + 3] * 2 +
          expandByte[m * 6 + 4];
      final value = _sBox[m][i][j];
      sBoxByte[m * 4 + 0] = (value >> 3) & 1;
      sBoxByte[m * 4 + 1] = (value >> 2) & 1;
      sBoxByte[m * 4 + 2] = (value >> 1) & 1;
      sBoxByte[m * 4 + 3] = value & 1;
    }
    return sBoxByte;
  }

  static List<int> _pPermute(List<int> sBoxByte) {
    const p = [
      15, 6, 19, 20, 28, 11, 27, 16, 0, 14, 22, 25, 4, 17, 30, 9,
      1, 7, 23, 13, 31, 26, 2, 8, 18, 12, 29, 5, 21, 10, 3, 24,
    ];
    final out = List<int>.filled(32, 0);
    for (var i = 0; i < 32; i++) {
      out[i] = sBoxByte[p[i]];
    }
    return out;
  }

  static List<int> _finallyPermute(List<int> endByte) {
    const fp = [
      39, 7, 47, 15, 55, 23, 63, 31, 38, 6, 46, 14, 54, 22, 62, 30,
      37, 5, 45, 13, 53, 21, 61, 29, 36, 4, 44, 12, 52, 20, 60, 28,
      35, 3, 43, 11, 51, 19, 59, 27, 34, 2, 42, 10, 50, 18, 58, 26,
      33, 1, 41, 9, 49, 17, 57, 25, 32, 0, 40, 8, 48, 16, 56, 24,
    ];
    final out = List<int>.filled(64, 0);
    for (var i = 0; i < 64; i++) {
      out[i] = endByte[fp[i]];
    }
    return out;
  }

  static String _bt64ToHex(List<int> bits) {
    const digits = '0123456789ABCDEF';
    final sb = StringBuffer();
    for (var i = 0; i < 16; i++) {
      var nibble = 0;
      for (var j = 0; j < 4; j++) {
        nibble = (nibble << 1) | bits[i * 4 + j];
      }
      sb.write(digits[nibble]);
    }
    return sb.toString();
  }

  static List<List<int>> _generateKeys(List<int> keyByte) {
    final key = List<int>.filled(56, 0);
    for (var i = 0; i < 7; i++) {
      for (var j = 0, k = 7; j < 8; j++, k--) {
        key[i * 8 + j] = keyByte[8 * k + i];
      }
    }

    const loop = [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1];
    const pc2 = [
      13, 16, 10, 23, 0, 4, 2, 27, 14, 5, 20, 9, 22, 18, 11, 3,
      25, 7, 15, 6, 26, 19, 12, 1, 40, 51, 30, 36, 46, 54, 29, 39,
      50, 44, 32, 47, 43, 48, 38, 55, 33, 52, 45, 41, 49, 35, 28, 31,
    ];

    final keys = <List<int>>[];
    for (var i = 0; i < 16; i++) {
      for (var j = 0; j < loop[i]; j++) {
        final tempLeft = key[0];
        final tempRight = key[28];
        for (var k = 0; k < 27; k++) {
          key[k] = key[k + 1];
          key[28 + k] = key[29 + k];
        }
        key[27] = tempLeft;
        key[55] = tempRight;
      }
      final roundKey = List<int>.filled(48, 0);
      for (var m = 0; m < 48; m++) {
        roundKey[m] = key[pc2[m]];
      }
      keys.add(roundKey);
    }
    return keys;
  }

  // 8 组 S 盒，结构：[盒][行][列]
  static const List<List<List<int>>> _sBox = [
    [
      [14, 4, 13, 1, 2, 15, 11, 8, 3, 10, 6, 12, 5, 9, 0, 7],
      [0, 15, 7, 4, 14, 2, 13, 1, 10, 6, 12, 11, 9, 5, 3, 8],
      [4, 1, 14, 8, 13, 6, 2, 11, 15, 12, 9, 7, 3, 10, 5, 0],
      [15, 12, 8, 2, 4, 9, 1, 7, 5, 11, 3, 14, 10, 0, 6, 13],
    ],
    [
      [15, 1, 8, 14, 6, 11, 3, 4, 9, 7, 2, 13, 12, 0, 5, 10],
      [3, 13, 4, 7, 15, 2, 8, 14, 12, 0, 1, 10, 6, 9, 11, 5],
      [0, 14, 7, 11, 10, 4, 13, 1, 5, 8, 12, 6, 9, 3, 2, 15],
      [13, 8, 10, 1, 3, 15, 4, 2, 11, 6, 7, 12, 0, 5, 14, 9],
    ],
    [
      [10, 0, 9, 14, 6, 3, 15, 5, 1, 13, 12, 7, 11, 4, 2, 8],
      [13, 7, 0, 9, 3, 4, 6, 10, 2, 8, 5, 14, 12, 11, 15, 1],
      [13, 6, 4, 9, 8, 15, 3, 0, 11, 1, 2, 12, 5, 10, 14, 7],
      [1, 10, 13, 0, 6, 9, 8, 7, 4, 15, 14, 3, 11, 5, 2, 12],
    ],
    [
      [7, 13, 14, 3, 0, 6, 9, 10, 1, 2, 8, 5, 11, 12, 4, 15],
      [13, 8, 11, 5, 6, 15, 0, 3, 4, 7, 2, 12, 1, 10, 14, 9],
      [10, 6, 9, 0, 12, 11, 7, 13, 15, 1, 3, 14, 5, 2, 8, 4],
      [3, 15, 0, 6, 10, 1, 13, 8, 9, 4, 5, 11, 12, 7, 2, 14],
    ],
    [
      [2, 12, 4, 1, 7, 10, 11, 6, 8, 5, 3, 15, 13, 0, 14, 9],
      [14, 11, 2, 12, 4, 7, 13, 1, 5, 0, 15, 10, 3, 9, 8, 6],
      [4, 2, 1, 11, 10, 13, 7, 8, 15, 9, 12, 5, 6, 3, 0, 14],
      [11, 8, 12, 7, 1, 14, 2, 13, 6, 15, 0, 9, 10, 4, 5, 3],
    ],
    [
      [12, 1, 10, 15, 9, 2, 6, 8, 0, 13, 3, 4, 14, 7, 5, 11],
      [10, 15, 4, 2, 7, 12, 9, 5, 6, 1, 13, 14, 0, 11, 3, 8],
      [9, 14, 15, 5, 2, 8, 12, 3, 7, 0, 4, 10, 1, 13, 11, 6],
      [4, 3, 2, 12, 9, 5, 15, 10, 11, 14, 1, 7, 6, 0, 8, 13],
    ],
    [
      [4, 11, 2, 14, 15, 0, 8, 13, 3, 12, 9, 7, 5, 10, 6, 1],
      [13, 0, 11, 7, 4, 9, 1, 10, 14, 3, 5, 12, 2, 15, 8, 6],
      [1, 4, 11, 13, 12, 3, 7, 14, 10, 15, 6, 8, 0, 5, 9, 2],
      [6, 11, 13, 8, 1, 4, 10, 7, 9, 5, 0, 15, 14, 2, 3, 12],
    ],
    [
      [13, 2, 8, 4, 6, 15, 11, 1, 10, 9, 3, 14, 5, 0, 12, 7],
      [1, 15, 13, 8, 10, 3, 7, 4, 12, 5, 6, 11, 0, 14, 9, 2],
      [7, 11, 4, 1, 9, 12, 14, 2, 0, 6, 10, 13, 15, 3, 5, 8],
      [2, 1, 14, 7, 4, 10, 8, 13, 15, 12, 9, 0, 3, 5, 6, 11],
    ],
  ];
}
