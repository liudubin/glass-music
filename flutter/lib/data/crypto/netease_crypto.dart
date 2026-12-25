import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// 网易云 weapi / eapi 加密（对应 iOS NetEaseCrypto.swift）。
///
/// weapi：AES-CBC(固定 key) → AES-CBC(随机 key) + 反转随机 key 的 raw RSA；
/// eapi：路径 + JSON + MD5 的固定格式做 AES-ECB。
class NetEaseCrypto {
  const NetEaseCrypto._();

  static final Uint8List _fixedKey = Uint8List.fromList(
    utf8.encode('0CoJUm6Qyw8W8jud'),
  );
  static final Uint8List _fixedIv = Uint8List.fromList(
    utf8.encode('0102030405060708'),
  );
  static final Uint8List _eapiKey = Uint8List.fromList(
    utf8.encode('e82ckenh8dichen8'),
  );
  static const String _rsaModulusHex =
      '00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7';

  static String jsonString(Object payload) => jsonEncode(payload);

  static Map<String, String> weapi(
    Map<String, dynamic> payload, {
    String? secretKeyOverride,
  }) {
    final text = jsonString(payload);
    final first = _aesCbc(utf8.encode(text), _fixedKey, _fixedIv);
    if (first == null) return const {};
    final secretKey = secretKeyOverride ?? _randomKey(16);
    final second = _aesCbc(
      utf8.encode(base64Encode(first)),
      utf8.encode(secretKey),
      _fixedIv,
    );
    if (second == null) return const {};
    final reversed = secretKey.split('').reversed.join();
    final encryptedKey = _rawRsaEncrypt(utf8.encode(reversed));
    if (encryptedKey == null) return const {};
    return {'params': base64Encode(second), 'encSecKey': _hex(encryptedKey)};
  }

  static Map<String, String> eapi(Map<String, dynamic> payload, String path) {
    final text = jsonString(payload);
    final message = 'nobody${path}use${text}md5forencrypt';
    final digest = md5Hex(message);
    final data = '$path-36cd479b6b5-$text-36cd479b6b5-$digest';
    final encrypted = _aesEcb(utf8.encode(data), _eapiKey);
    if (encrypted == null) return const {};
    return {'params': _hex(encrypted)};
  }

  /// raw RSA：m^65537 mod n（无填充），输出固定 128 字节。
  static Uint8List? _rawRsaEncrypt(List<int> input) {
    final modulus = BigInt.parse(_rsaModulusHex, radix: 16);
    final message = _bytesToBigInt(input);
    if (message >= modulus) return null;
    final result = message.modPow(BigInt.from(65537), modulus);
    final out = Uint8List(128);
    var value = result;
    for (var i = 127; i >= 0; i--) {
      out[i] = (value & BigInt.from(0xff)).toInt();
      value = value >> 8;
    }
    return out;
  }

  static Uint8List? _aesCbc(List<int> input, List<int> key, List<int> iv) {
    try {
      final cipher = PaddedBlockCipherImpl(
        PKCS7Padding(),
        CBCBlockCipher(AESEngine()),
      );
      cipher.init(
        true,
        PaddedBlockCipherParameters(
          ParametersWithIV(
            KeyParameter(Uint8List.fromList(key)),
            Uint8List.fromList(iv),
          ),
          null,
        ),
      );
      return cipher.process(Uint8List.fromList(input));
    } catch (_) {
      return null;
    }
  }

  static Uint8List? _aesEcb(List<int> input, List<int> key) {
    try {
      final cipher = PaddedBlockCipherImpl(
        PKCS7Padding(),
        ECBBlockCipher(AESEngine()),
      );
      cipher.init(
        true,
        PaddedBlockCipherParameters(
          KeyParameter(Uint8List.fromList(key)),
          null,
        ),
      );
      return cipher.process(Uint8List.fromList(input));
    } catch (_) {
      return null;
    }
  }

  static BigInt _bytesToBigInt(List<int> bytes) {
    var result = BigInt.zero;
    for (final byte in bytes) {
      result = (result << 8) | BigInt.from(byte & 0xff);
    }
    return result;
  }

  static String _hex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write((byte & 0xff).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static String md5Hex(String text) {
    final digest = MD5Digest().process(Uint8List.fromList(utf8.encode(text)));
    return _hex(digest);
  }

  static String randomHex(int length) {
    const chars = '0123456789abcdef';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  static String randomKey(int length) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  static String _randomKey(int length) => randomKey(length);

  // Test-facing helpers for known-answer tests.
  static Uint8List? aesCbcForTest(
    List<int> input,
    List<int> key,
    List<int> iv,
  ) => _aesCbc(input, key, iv);

  static Uint8List? aesEcbForTest(List<int> input, List<int> key) =>
      _aesEcb(input, key);

  static Uint8List? rawRsaForTest(List<int> input) => _rawRsaEncrypt(input);
}
