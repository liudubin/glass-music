import 'package:glass_music/data/api/netease_api.dart';

Future<void> main() async {
  final api = NetEaseApi();
  final stopwatch = Stopwatch()..start();
  try {
    final key = await api.qrKey();
    print('qrKey in ${stopwatch.elapsedMilliseconds}ms: $key');
    final code = await api.qrCheck(key);
    print('qrCheck code: $code');
  } catch (e, st) {
    print('qr failed in ${stopwatch.elapsedMilliseconds}ms: $e\n$st');
  }
}
