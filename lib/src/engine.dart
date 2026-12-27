/// Download engine boundary.
///
/// Real implementation: yt-dlp + FFmpeg on-device through
/// youtubedl-android 0.18.1, wired directly over a Kotlin platform
/// channel (see android/.../EngineBridge.kt). The pub.dev `extractor`
/// wrapper was audited and rejected: old Groovy build (compileSdk 34,
/// AGP 8.11 classpath) against our AGP 9.3.1 toolchain, a broken
/// output-path result, bundled aria2c we do not need, and no speed in
/// its progress events.
///
/// Direct media-file URLs use a resumable HTTP downloader instead —
/// simpler and more reliable than yt-dlp for a plain file.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'core.dart';
import 'models.dart';

class ProgressEvent {
  const ProgressEvent({
    required this.jobId,
    required this.fraction,
    this.speedBytesPerSecond,
    this.etaSeconds,
  });

  final String jobId;

  /// 0..1
  final double fraction;
  final double? speedBytesPerSecond;
  final int? etaSeconds;
}

abstract class DownloadEngine {
  Future<void> init();
  Future<ProbeResult> probe(String url);

  /// Downloads into [workDir] (app-private). Returns the finished file.
  /// Pause/cancel is [cancel] + re-running: yt-dlp `--continue` and the
  /// HTTP Range resume both pick the partial file up.
  Future<File> download({
    required DownloadJob job,
    required Directory workDir,
    required void Function(ProgressEvent) onProgress,
  });

  Future<void> cancel(String jobId);
  Future<String?> engineVersion();

  /// Returns the version after updating (or the current one).
  Future<String?> updateEngine();
}

/// Parses yt-dlp `--dump-single-json` output. Cookies and http headers
/// that yt-dlp embeds in format rows are deliberately never read.
ProbeResult parseProbeJson(String url, String jsonText) {
  final root = Map<String, Object?>.from(jsonDecode(jsonText) as Map);
  final formats = <RawFormat>[];
  for (final raw in (root['formats'] as List? ?? const [])) {
    final f = Map<String, Object?>.from(raw as Map);
    formats.add(
      RawFormat(
        formatId: '${f['format_id'] ?? ''}',
        ext: '${f['ext'] ?? 'mp4'}',
        height: (f['height'] as num?)?.toInt(),
        fps: (f['fps'] as num?)?.toDouble(),
        filesize: (f['filesize'] as num?)?.toInt(),
        filesizeApprox: (f['filesize_approx'] as num?)?.toInt(),
        vcodec: f['vcodec'] as String?,
        acodec: f['acodec'] as String?,
        tbr: (f['tbr'] as num?)?.toDouble(),
        abr: (f['abr'] as num?)?.toDouble(),
      ),
    );
  }
  if (formats.isEmpty && root['url'] is String) {
    formats.add(
      RawFormat(
        formatId: 'best',
        ext: '${root['ext'] ?? 'mp4'}',
        height: (root['height'] as num?)?.toInt(),
        vcodec: root['vcodec'] as String? ?? 'avc1',
        acodec: root['acodec'] as String? ?? 'mp4a',
      ),
    );
  }
  return ProbeResult(
    url: url,
    title: (root['title'] as String?)?.trim().isNotEmpty == true
        ? root['title'] as String
        : url,
    choices: buildChoices(formats),
    thumbnailUrl: root['thumbnail'] as String?,
    durationSeconds: (root['duration'] as num?)?.toInt(),
    uploader: root['uploader'] as String? ?? root['channel'] as String?,
    platform: platformOf(url),
  );
}

class ChannelEngine implements DownloadEngine {
  ChannelEngine({
    MethodChannel? channel,
    EventChannel? progressChannel,
    HttpDownloader? http,
  }) : _channel = channel ?? const MethodChannel('dev.ahmed.laqtati/engine'),
       _progress =
           progressChannel ??
           const EventChannel('dev.ahmed.laqtati/engine-progress'),
       _http = http ?? HttpDownloader();

  final MethodChannel _channel;
  final EventChannel _progress;
  final HttpDownloader _http;
  bool _initialized = false;
  StreamSubscription<Object?>? _progressSub;
  final _progressHandlers = <String, void Function(ProgressEvent)>{};

  @override
  Future<void> init() async {
    if (_initialized) return;
    _progressSub ??= _progress.receiveBroadcastStream().listen((event) {
      if (event is! Map) return;
      final jobId = event['jobId'] as String? ?? '';
      final handler = _progressHandlers[jobId];
      if (handler == null) return;
      final line = event['line'] as String? ?? '';
      final parsed = parseProgressLine(line);
      final percent = (event['percent'] as num?)?.toDouble() ?? parsed?.percent;
      if (percent == null || percent < 0) return;
      handler(
        ProgressEvent(
          jobId: jobId,
          fraction: (percent / 100).clamp(0, 1),
          speedBytesPerSecond: parsed?.speedBytes,
          etaSeconds: (event['eta'] as num?)?.toInt(),
        ),
      );
    });
    try {
      await _channel.invokeMethod<void>('init');
      _initialized = true;
    } on PlatformException catch (e) {
      throw AppFailure(mapError(e.message ?? ''), e.code);
    } on MissingPluginException {
      throw const AppFailure(ErrorKind.unknown, 'engine channel missing');
    }
  }

  @override
  Future<ProbeResult> probe(String url) async {
    if (isDirectMediaUrl(url)) return _http.probe(url);
    await init();
    try {
      final json = await _channel.invokeMethod<String>('probe', {
        'url': url,
        'args': probeArgs(url),
      });
      if (json == null || json.isEmpty) {
        throw const AppFailure(ErrorKind.unsupportedSite);
      }
      final result = parseProbeJson(url, json);
      if (result.choices.isEmpty) {
        throw const AppFailure(ErrorKind.unsupportedSite);
      }
      return result;
    } on PlatformException catch (e) {
      throw AppFailure(mapError(e.message ?? e.code));
    }
  }

  @override
  Future<File> download({
    required DownloadJob job,
    required Directory workDir,
    required void Function(ProgressEvent) onProgress,
  }) async {
    await workDir.create(recursive: true);
    if (job.isDirectFile) {
      final ext = job.choice.ext;
      return _http.download(
        job: job,
        target: File('${workDir.path}/${job.id}.$ext'),
        onProgress: onProgress,
      );
    }
    await init();
    _progressHandlers[job.id] = onProgress;
    try {
      final template = '${workDir.path}/${job.id}.%(ext)s';
      final path = await _channel.invokeMethod<String>('download', {
        'jobId': job.id,
        'url': job.url,
        'args': downloadArgs(
          url: job.url,
          choice: job.choice,
          outputTemplate: template,
        ),
        'workDir': workDir.path,
        'filePrefix': job.id,
      });
      if (path == null) throw const AppFailure(ErrorKind.unknown);
      final file = File(path);
      if (!await file.exists() || await file.length() == 0) {
        throw const AppFailure(ErrorKind.unknown, 'output missing');
      }
      return file;
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') {
        throw const AppFailure(ErrorKind.cancelled);
      }
      throw AppFailure(mapError(e.message ?? e.code));
    } finally {
      _progressHandlers.remove(job.id);
    }
  }

  @override
  Future<void> cancel(String jobId) async {
    _http.cancel(jobId);
    try {
      await _channel.invokeMethod<void>('cancel', {'jobId': jobId});
    } catch (_) {
      // Process may already be gone; cancellation is best-effort here,
      // the queue state machine is the source of truth.
    }
  }

  @override
  Future<String?> engineVersion() async {
    try {
      await init();
      return await _channel.invokeMethod<String>('engineVersion');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> updateEngine() async {
    await init();
    try {
      return await _channel.invokeMethod<String>('updateEngine');
    } on PlatformException catch (e) {
      throw AppFailure(mapError(e.message ?? e.code));
    }
  }

  Future<void> dispose() async => _progressSub?.cancel();
}

/// Resumable HTTP downloader for direct media-file URLs.
/// Resume = `Range: bytes=<partial>-`; if the server ignores Range
/// (200 instead of 206) the partial is discarded and it restarts.
class HttpDownloader {
  HttpDownloader({HttpClient Function()? clientFactory})
    : _clientFactory = clientFactory ?? HttpClient.new;

  final HttpClient Function() _clientFactory;
  final _active = <String, HttpClient>{};

  Future<ProbeResult> probe(String url) async {
    final client = _clientFactory();
    try {
      final request = await client.headUrl(Uri.parse(url));
      final response = await request.close();
      await response.drain<void>();
      if (response.statusCode == 404 || response.statusCode == 410) {
        throw const AppFailure(ErrorKind.expiredLink);
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AppFailure(ErrorKind.privateOrLogin);
      }
      if (response.statusCode >= 400) {
        throw AppFailure(ErrorKind.unknown, 'http ${response.statusCode}');
      }
      final uri = Uri.parse(url);
      final fileName = uri.pathSegments.isEmpty
          ? 'video'
          : Uri.decodeComponent(uri.pathSegments.last);
      final ext = fileName.contains('.')
          ? fileName.split('.').last.toLowerCase()
          : 'mp4';
      final title = fileName.contains('.')
          ? fileName.substring(0, fileName.lastIndexOf('.'))
          : fileName;
      return ProbeResult(
        url: url,
        title: title.replaceAll(RegExp(r'[_-]+'), ' ').trim(),
        platform: platformOf(url),
        isDirectFile: true,
        choices: [
          FormatChoice(
            id: 'direct',
            label: ext.toUpperCase(),
            ext: ext,
            selector: 'direct',
            estimatedBytes: response.contentLength > 0
                ? response.contentLength
                : null,
            audioOnly: isAudioExtension(ext),
            audioFormat: isAudioExtension(ext) ? ext : null,
          ),
        ],
      );
    } on SocketException {
      throw const AppFailure(ErrorKind.offline);
    } finally {
      client.close(force: true);
    }
  }

  Future<File> download({
    required DownloadJob job,
    required File target,
    required void Function(ProgressEvent) onProgress,
  }) async {
    final partial = File('${target.path}.part');
    var existing = await partial.exists() ? await partial.length() : 0;
    final client = _clientFactory();
    _active[job.id] = client;
    try {
      final request = await client.getUrl(Uri.parse(job.url));
      if (existing > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existing-');
      }
      final response = await request.close();
      if (response.statusCode == 404 || response.statusCode == 410) {
        throw const AppFailure(ErrorKind.expiredLink);
      }
      if (response.statusCode >= 400 && response.statusCode != 416) {
        throw AppFailure(ErrorKind.unknown, 'http ${response.statusCode}');
      }
      final resumed = existing > 0 && response.statusCode == 206;
      if (!resumed) existing = 0;
      final total = response.contentLength > 0
          ? existing + response.contentLength
          : null;
      final sink = partial.openWrite(
        mode: resumed ? FileMode.append : FileMode.write,
      );
      var received = existing;
      var lastReport = DateTime.now();
      var lastBytes = received;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          final now = DateTime.now();
          final elapsed = now.difference(lastReport).inMilliseconds;
          if (elapsed >= 500) {
            final speed = (received - lastBytes) * 1000 / elapsed;
            onProgress(
              ProgressEvent(
                jobId: job.id,
                fraction: total == null ? 0 : (received / total).clamp(0, 1),
                speedBytesPerSecond: speed,
                etaSeconds: total != null && speed > 0
                    ? ((total - received) / speed).round()
                    : null,
              ),
            );
            lastReport = now;
            lastBytes = received;
          }
        }
      } finally {
        await sink.close();
      }
      if (total != null && received < total) {
        throw const AppFailure(ErrorKind.offline, 'short read');
      }
      if (await target.exists()) await target.delete();
      return await partial.rename(target.path);
    } on SocketException {
      throw const AppFailure(ErrorKind.offline);
    } finally {
      _active.remove(job.id);
      client.close(force: true);
    }
  }

  void cancel(String jobId) => _active.remove(jobId)?.close(force: true);
}
