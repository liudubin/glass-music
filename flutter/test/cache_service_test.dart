import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/features/diagnostics/cache_service.dart';

void main() {
  late Directory root;
  late Directory support;
  late Directory docs;
  late Directory temp;

  setUp(() {
    root = Directory.systemTemp.createTempSync('glass_cache_service_test');
    support = Directory('${root.path}/support')..createSync();
    docs = Directory('${root.path}/docs')..createSync();
    temp = Directory('${root.path}/temp')..createSync();
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// 在 [dir] 下写一个 [bytes] 字节的文件（子目录会自动创建）。
  File writeFile(Directory dir, String relative, int bytes) {
    final file = File('${dir.path}/$relative');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(List<int>.filled(bytes, 7));
    return file;
  }

  CacheInspector makeInspector() {
    return CacheInspector(
      supportDirectory: Future<Directory>.value(support),
      documentsDirectory: Future<Directory>.value(docs),
      temporaryDirectory: Future<Directory>.value(temp),
    );
  }

  group('formatCacheBytes', () {
    test('matches formatDownloadBytes style', () {
      expect(formatCacheBytes(0), '0 KB');
      expect(formatCacheBytes(-1), '0 KB');
      expect(formatCacheBytes(512), '512 B');
      expect(formatCacheBytes(1024), '1.0 KB');
      expect(formatCacheBytes(1536 * 1024), '1.5 MB');
      expect(formatCacheBytes(20 * 1024 * 1024), '20 MB');
      expect(formatCacheBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
    });
  });

  group('measure', () {
    test('empty directories report zero for every category', () async {
      final sizes = await makeInspector().measure();
      for (final category in CacheCategory.values) {
        expect(sizes.bytesFor(category), 0, reason: category.name);
      }
      expect(sizes.total, 0);
    });

    test('categories are disjoint: image cache files count once, temp excludes'
        ' them', () async {
      writeFile(temp, 'libCachedImageData/a', 1000);
      writeFile(temp, 'libCachedImageData/nested/b', 500);
      writeFile(temp, 'share.bin', 300);
      writeFile(support, 'libCachedImageFiles.db', 70);
      writeFile(support, 'logs/app.log', 200);
      writeFile(docs, 'Downloads/song.mp3', 4000);
      writeFile(docs, 'LocalMusic/local.mp3', 2000);
      writeFile(docs, 'unrelated.txt', 9000);

      final sizes = await makeInspector().measure();

      expect(sizes.bytesFor(CacheCategory.images), 1000 + 500 + 70);
      expect(sizes.bytesFor(CacheCategory.temp), 300);
      expect(sizes.bytesFor(CacheCategory.network), 0);
      expect(sizes.bytesFor(CacheCategory.downloads), 4000);
      expect(sizes.bytesFor(CacheCategory.localMusic), 2000);
      expect(sizes.bytesFor(CacheCategory.logs), 200);
      expect(sizes.total, 1570 + 300 + 0 + 4000 + 2000 + 200);
    });

    test('missing directories do not throw and count as zero', () async {
      final inspector = CacheInspector(
        supportDirectory: Future<Directory>.value(
          Directory('${root.path}/missing-support'),
        ),
        documentsDirectory: Future<Directory>.value(
          Directory('${root.path}/missing-docs'),
        ),
        temporaryDirectory: Future<Directory>.value(
          Directory('${root.path}/missing-temp'),
        ),
      );
      final sizes = await inspector.measure();
      expect(sizes.total, 0);
    });
  });

  group('clear', () {
    test(
      'images removes libCachedImage* in temp and support, keeps others',
      () async {
        writeFile(temp, 'libCachedImageData/a', 100);
        writeFile(temp, 'keep.bin', 10);
        writeFile(support, 'libCachedImageFiles.db', 20);
        writeFile(support, 'logs/app.log', 30);

        await makeInspector().clear(CacheCategory.images);

        expect(
          Directory('${temp.path}/libCachedImageData').existsSync(),
          isFalse,
        );
        expect(File('${temp.path}/keep.bin').existsSync(), isTrue);
        expect(
          File('${support.path}/libCachedImageFiles.db').existsSync(),
          isFalse,
        );
        expect(File('${support.path}/logs/app.log').existsSync(), isTrue);
      },
    );

    test('temp removes temp contents except the image cache', () async {
      writeFile(temp, 'libCachedImageData/a', 100);
      writeFile(temp, 'other/thing.bin', 10);
      writeFile(root, 'outside.txt', 5);

      await makeInspector().clear(CacheCategory.temp);

      expect(File('${temp.path}/libCachedImageData/a').existsSync(), isTrue);
      expect(Directory('${temp.path}/other').existsSync(), isFalse);
      expect(File('${root.path}/outside.txt').existsSync(), isTrue);
    });

    test('clearAll clears images, temp and logs but keeps downloads and '
        'local music', () async {
      writeFile(temp, 'libCachedImageData/a', 100);
      writeFile(temp, 'other.bin', 10);
      writeFile(support, 'logs/app.log', 30);
      writeFile(docs, 'Downloads/song.mp3', 4000);
      writeFile(docs, 'LocalMusic/local.mp3', 2000);

      await makeInspector().clearAll();

      expect(
        Directory('${temp.path}/libCachedImageData').existsSync(),
        isFalse,
      );
      expect(File('${temp.path}/other.bin').existsSync(), isFalse);
      expect(File('${support.path}/logs/app.log').existsSync(), isFalse);
      // 下载与本地音乐必须保留。
      expect(File('${docs.path}/Downloads/song.mp3').existsSync(), isTrue);
      expect(File('${docs.path}/LocalMusic/local.mp3').existsSync(), isTrue);

      final sizes = await makeInspector().measure();
      expect(sizes.bytesFor(CacheCategory.downloads), 4000);
      expect(sizes.bytesFor(CacheCategory.localMusic), 2000);
      expect(sizes.bytesFor(CacheCategory.images), 0);
      expect(sizes.bytesFor(CacheCategory.temp), 0);
      expect(sizes.bytesFor(CacheCategory.logs), 0);
    });

    test('downloads removes the Downloads folder contents only', () async {
      writeFile(docs, 'Downloads/song.mp3', 4000);
      writeFile(docs, 'Downloads/index.json', 40);
      writeFile(docs, 'LocalMusic/local.mp3', 2000);

      await makeInspector().clear(CacheCategory.downloads);

      expect(File('${docs.path}/Downloads/song.mp3').existsSync(), isFalse);
      expect(File('${docs.path}/Downloads/index.json').existsSync(), isFalse);
      expect(File('${docs.path}/LocalMusic/local.mp3').existsSync(), isTrue);
    });

    test('localMusic removes the LocalMusic folder contents only', () async {
      writeFile(docs, 'Downloads/song.mp3', 4000);
      writeFile(docs, 'LocalMusic/local.mp3', 2000);
      writeFile(docs, 'LocalMusic/album/cover.jpg', 50);

      await makeInspector().clear(CacheCategory.localMusic);

      expect(File('${docs.path}/LocalMusic/local.mp3').existsSync(), isFalse);
      expect(
        File('${docs.path}/LocalMusic/album/cover.jpg').existsSync(),
        isFalse,
      );
      expect(File('${docs.path}/Downloads/song.mp3').existsSync(), isTrue);
    });

    test('logs removes the logs folder contents only', () async {
      writeFile(support, 'logs/app.log', 30);
      writeFile(support, 'logs/app.log.1', 20);
      writeFile(support, 'plugins.json', 10);

      await makeInspector().clear(CacheCategory.logs);

      expect(File('${support.path}/logs/app.log').existsSync(), isFalse);
      expect(File('${support.path}/logs/app.log.1').existsSync(), isFalse);
      expect(File('${support.path}/plugins.json').existsSync(), isTrue);
    });

    test('network clear is a no-op', () async {
      writeFile(temp, 'libCachedImageData/a', 100);
      await makeInspector().clear(CacheCategory.network);
      expect(File('${temp.path}/libCachedImageData/a').existsSync(), isTrue);
    });
  });

  test('CacheSizes.without zeroes a single category', () {
    const sizes = CacheSizes({
      CacheCategory.images: 10,
      CacheCategory.temp: 20,
      CacheCategory.logs: 30,
    });
    final cleared = sizes.without(CacheCategory.temp);
    expect(cleared.bytesFor(CacheCategory.images), 10);
    expect(cleared.bytesFor(CacheCategory.temp), 0);
    expect(cleared.bytesFor(CacheCategory.logs), 30);
    expect(cleared.bytesFor(CacheCategory.network), 0);
    expect(sizes.bytesFor(CacheCategory.temp), 20);
    expect(cleared.total, 40);
  });
}
