import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:laqtati/src/engine.dart';
import 'package:laqtati/src/models.dart';

/// Real HTTP behaviour against a local server: probe, full download,
/// and Range resume from a partial file.
void main() {
  late HttpServer server;
  late Directory dir;
  final payload = List<int>.generate(300000, (i) => i % 251);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('laqtati-http');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (request.method == 'HEAD') {
        request.response.headers.contentLength = payload.length;
        await request.response.close();
        return;
      }
      if (range != null) {
        final start = int.parse(
          RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!,
        );
        request.response.statusCode = 206;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${payload.length - 1}/${payload.length}',
        );
        request.response.headers.contentLength = payload.length - start;
        request.response.add(payload.sublist(start));
      } else {
        request.response.headers.contentLength = payload.length;
        request.response.add(payload);
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  DownloadJob jobFor(String url) => DownloadJob(
    id: 'jhttp',
    url: url,
    title: 'clip',
    isDirectFile: true,
    choice: const FormatChoice(
      id: 'direct',
      label: 'MP4',
      ext: 'mp4',
      selector: 'direct',
    ),
  );

  test('probe + download a direct media file for real', () async {
    final url = 'http://127.0.0.1:${server.port}/clip.mp4';
    final downloader = HttpDownloader();
    final probe = await downloader.probe(url);
    expect(probe.isDirectFile, isTrue);
    expect(probe.choices.single.estimatedBytes, payload.length);

    final target = File('${dir.path}/jhttp.mp4');
    final file = await downloader.download(
      job: jobFor(url),
      target: target,
      onProgress: (_) {},
    );
    expect(await file.length(), payload.length);
    expect((await file.readAsBytes()).last, payload.last);
  });

  test('resume continues from the partial file via Range', () async {
    final url = 'http://127.0.0.1:${server.port}/clip.mp4';
    final target = File('${dir.path}/jhttp.mp4');
    await File('${target.path}.part').writeAsBytes(payload.sublist(0, 120000));
    final file = await HttpDownloader().download(
      job: jobFor(url),
      target: target,
      onProgress: (_) {},
    );
    final bytes = await file.readAsBytes();
    expect(bytes.length, payload.length);
    expect(bytes, payload);
  });
}
