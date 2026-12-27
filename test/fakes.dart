import 'dart:async';
import 'dart:io';

import 'package:laqtati/src/engine.dart';
import 'package:laqtati/src/models.dart';
import 'package:laqtati/src/platform.dart';

class FakeEngine implements DownloadEngine {
  ProbeResult? nextProbe;
  AppFailure? probeFailure;
  final completers = <String, Completer<File>>{};
  final cancelled = <String>[];
  int downloadCalls = 0;
  String? version = '2026.12.12';

  @override
  Future<void> init() async {}

  @override
  Future<ProbeResult> probe(String url) async {
    if (probeFailure != null) throw probeFailure!;
    return nextProbe ??
        ProbeResult(
          url: url,
          title: 'Sample video',
          platform: 'YouTube',
          durationSeconds: 754,
          uploader: 'Channel',
          choices: const [
            FormatChoice(
              id: 'v720',
              label: '720p',
              ext: 'mp4',
              selector: '136+bestaudio/136',
              height: 720,
              estimatedBytes: 42000000,
              needsMerge: true,
            ),
            FormatChoice(
              id: 'a-mp3',
              label: 'MP3',
              ext: 'mp3',
              selector: 'bestaudio/best',
              audioOnly: true,
              audioFormat: 'mp3',
            ),
          ],
        );
  }

  @override
  Future<File> download({
    required DownloadJob job,
    required Directory workDir,
    required void Function(ProgressEvent) onProgress,
  }) {
    downloadCalls++;
    onProgress(
      ProgressEvent(
        jobId: job.id,
        fraction: 0.5,
        speedBytesPerSecond: 2000000,
        etaSeconds: 12,
      ),
    );
    final completer = Completer<File>();
    completers[job.id] = completer;
    return completer.future;
  }

  Future<File> completeJob(DownloadJob job, Directory workDir) async {
    await workDir.create(recursive: true);
    final file = File('${workDir.path}/${job.id}.${job.choice.ext}');
    await file.writeAsBytes(List.filled(2048, 7));
    completers[job.id]?.complete(file);
    return file;
  }

  @override
  Future<void> cancel(String jobId) async {
    cancelled.add(jobId);
    final completer = completers.remove(jobId);
    if (completer != null && !completer.isCompleted) {
      completer.completeError(const AppFailure(ErrorKind.cancelled));
    }
  }

  @override
  Future<String?> engineVersion() async => version;

  @override
  Future<String?> updateEngine() async => version;
}

class FakePlatform implements PlatformBridge {
  NetworkKind kind = NetworkKind.wifi;
  bool publishSucceeds = true;
  final foregroundCalls = <int>[];
  final deletedUris = <String>[];
  String? sharedText;

  @override
  Future<NetworkKind> networkKind() async => kind;

  @override
  Future<PublishedFile?> publishFile({
    required String path,
    required String fileName,
    required String mimeType,
    required bool customFolder,
    String? customFolderUri,
  }) async => publishSucceeds
      ? const PublishedFile(
          contentUri: 'content://media/external/video/42',
          locationLabel: 'Downloads/Laqtati',
        )
      : null;

  @override
  Future<({String uri, String name})?> pickFolder() async =>
      (uri: 'content://tree/folder', name: 'MyFolder');

  @override
  Future<bool> share({
    String? contentUri,
    String? path,
    required String mimeType,
    required String title,
  }) async => true;

  @override
  Future<bool> deleteUri(String contentUri) async {
    deletedUris.add(contentUri);
    return true;
  }

  @override
  Future<bool> openDownloads() async => true;

  @override
  Future<String?> initialSharedText() async => sharedText;

  @override
  Stream<String> get sharedTexts => const Stream.empty();

  @override
  Future<void> foregroundDownloads({
    required int count,
    required String title,
    required int percent,
  }) async {
    foregroundCalls.add(count);
  }

  @override
  Future<int?> freeSpaceBytes(String path) async => 1 << 40;

  @override
  Future<void> requestNotificationPermission() async {}
}
