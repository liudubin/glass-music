import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/crypto/netease_crypto.dart';

String hex(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('md5 hex matches known vector', () {
    expect(NetEaseCrypto.md5Hex('123456'), 'e10adc3949ba59abbe56e057f20f883e');
    expect(NetEaseCrypto.md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
  });

  test('AES-CBC with PKCS7 matches NIST SP800-38A first block', () {
    final key = hexDecode('2b7e151628aed2a6abf7158809cf4f3c');
    final iv = hexDecode('000102030405060708090a0b0c0d0e0f');
    final plaintext = hexDecode('6bc1bee22e409f96e93d7e117393172a');
    final encrypted = NetEaseCrypto.aesCbcForTest(plaintext, key, iv);
    expect(encrypted, isNotNull);
    expect(encrypted!.length, 32);
    expect(hex(encrypted.sublist(0, 16)), '7649abac8119b246cee98e9b12e9197d');
  });

  test('AES-ECB with PKCS7 matches NIST SP800-38A first block', () {
    final key = hexDecode('2b7e151628aed2a6abf7158809cf4f3c');
    final plaintext = hexDecode('6bc1bee22e409f96e93d7e117393172a');
    final encrypted = NetEaseCrypto.aesEcbForTest(plaintext, key);
    expect(encrypted, isNotNull);
    expect(encrypted!.length, 32);
    expect(hex(encrypted.sublist(0, 16)), '3ad77bb40d7a3660a89ecaf32466ef97');
  });

  test('raw RSA produces a fixed 128-byte value', () {
    final encrypted = NetEaseCrypto.rawRsaForTest(const [1]);
    expect(encrypted, isNotNull);
    expect(encrypted!.length, 128);
    expect(encrypted.last, 1);
    expect(encrypted.sublist(0, 127).every((byte) => byte == 0), isTrue);
  });

  test(
    'weapi produces params and encSecKey; eapi param is hex of even length',
    () {
      final weapi = NetEaseCrypto.weapi({'s': '周杰伦', 'type': 1});
      expect(weapi['params'], isNotEmpty);
      expect(weapi['encSecKey'], hasLength(256));
      expect(RegExp(r'^[0-9a-f]+$').hasMatch(weapi['encSecKey']!), isTrue);

      final eapi = NetEaseCrypto.eapi({'id': 1}, '/api/song/lyric');
      expect(eapi['params'], isNotEmpty);
      expect(eapi['params']!.length.isEven, isTrue);
      expect(RegExp(r'^[0-9a-f]+$').hasMatch(eapi['params']!), isTrue);
    },
  );

  test('jsonString output is valid UTF-8 JSON', () {
    final text = NetEaseCrypto.jsonString({'name': '周杰伦', 'ok': true});
    expect(jsonDecode(text), {'name': '周杰伦', 'ok': true});
  });
}

Uint8List hexDecode(String value) {
  final result = Uint8List(value.length ~/ 2);
  for (var i = 0; i < result.length; i++) {
    result[i] = int.parse(value.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return result;
}
