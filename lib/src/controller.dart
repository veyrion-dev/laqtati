/// App controller: probe flow, download queue state machine, library,
/// history and settings. Queue rules:
/// - at most settings.maxConcurrent running;
/// - Wi-Fi-only parks queued jobs as waitingWifi until Wi-Fi returns;
/// - pause kills the engine process, partial file stays, resume
///   re-runs the same job (yt-dlp --continue / HTTP Range);
/// - cancel kills and deletes partials; retry re-queues a failed job.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'core.dart';
import 'engine.dart';
import 'models.dart';
import 'platform.dart';
import 'store.dart';

final controllerProvider = ChangeNotifierProvider<AppController>(
  (ref) => throw UnimplementedError('overridden in main'),
);

class AppController extends ChangeNotifier {
  AppController({
    required this.store,
    required this.engine,
    required this.platform,
    required this.workDirectory,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LocalStore store;
  final DownloadEngine engine;
  final PlatformBridge platform;

  /// App-private directory where downloads land before publishing.
  final Directory workDirectory;
  final DateTime Function() _clock;

  bool loaded = false;
  bool probing = false;
  ProbeResult? probeResult;
  ErrorKind? probeError;
  String? engineVersion;
  bool engineUpdating = false;
  String? engineUpdateMessage;
  int tabIndex = 0;

  final _running = <String>{};
  int _jobCounter = 0;
  Timer? _wifiTimer;
  StreamSubscription<String>? _shareSub;

  AppSettings get settings => store.settings;
  List<DownloadJob> get jobs => store.jobs;
  List<LibraryItem> get library => store.library;
  List<HistoryEntry> get history => store.history;
  int get runningCount => _running.length;

  Future<void> load() async {
    await store.load();
    loaded = true;
    notifyListeners();
    // Jobs persisted as paused/queued stay that way until the user or
    // the scheduler acts; queued ones resume scheduling immediately.
    _schedule();
    _shareSub = platform.sharedTexts.listen(handleSharedText);
    final initial = await platform.initialSharedText();
    if (initial != null) handleSharedText(initial);
  }

  @override
  void dispose() {
    _wifiTimer?.cancel();
    _shareSub?.cancel();
    super.dispose();
  }

  void setTab(int index) {
    tabIndex = index;
    notifyListeners();
  }

  /// Shared text from another app (or the browser download button)
  /// opens the probe flow on Home.
  void handleSharedText(String text) {
    final url = extractUrl(text);
    if (url == null) return;
    tabIndex = 0;
    notifyListeners();
    unawaited(probe(url));
  }

  Future<void> probe(String rawInput) async {
    final url = extractUrl(rawInput);
    if (url == null) {
      probeError = ErrorKind.invalidUrl;
      probeResult = null;
      notifyListeners();
      return;
    }
    probing = true;
    probeError = null;
    probeResult = null;
    notifyListeners();
    try {
      final result = await engine.probe(url);
      probeResult = result;
      _recordHistory(result, downloaded: false);
    } on AppFailure catch (e) {
      probeError = e.kind;
    } catch (_) {
      probeError = ErrorKind.unknown;
    } finally {
      probing = false;
      notifyListeners();
      unawaited(store.save());
    }
  }

  void _recordHistory(ProbeResult result, {required bool downloaded}) {
    store.history.removeWhere((h) => h.url == result.url);
    store.history.insert(
      0,
      HistoryEntry(
        url: result.url,
        title: result.title,
        atMs: _clock().millisecondsSinceEpoch,
        platform: result.platform,
        thumbnailUrl: result.thumbnailUrl,
        downloaded: downloaded,
      ),
    );
    if (store.history.length > 100) {
      store.history = store.history.sublist(0, 100);
    }
  }

  Future<void> clearHistory() async {
    store.history = [];
    notifyListeners();
    await store.save();
  }

  /// Enqueues a download for the current probe result.
  DownloadJob? enqueue(FormatChoice choice) {
    final result = probeResult;
    if (result == null) return null;
    final job = DownloadJob(
      id: 'j${_clock().millisecondsSinceEpoch}-${_jobCounter++}',
      url: result.url,
      title: result.title,
      choice: choice,
      thumbnailUrl: result.thumbnailUrl,
      platform: result.platform,
      isDirectFile: result.isDirectFile,
      createdAtMs: _clock().millisecondsSinceEpoch,
    );
    store.jobs.insert(0, job);
    _recordHistory(result, downloaded: true);
    notifyListeners();
    unawaited(store.save());
    unawaited(platform.requestNotificationPermission());
    _schedule();
    return job;
  }

  void _schedule() {
    unawaited(_scheduleAsync());
  }

  Future<void> _scheduleAsync() async {
    final queued = jobs.where(
      (j) => j.state == JobState.queued || j.state == JobState.waitingWifi,
    );
    if (queued.isEmpty) return;
    if (settings.wifiOnly) {
      final kind = await platform.networkKind();
      if (kind != NetworkKind.wifi) {
        var changed = false;
        for (final job in queued) {
          if (job.state != JobState.waitingWifi) {
            job.state = JobState.waitingWifi;
            changed = true;
          }
        }
        if (changed) {
          notifyListeners();
          unawaited(store.save());
        }
        _wifiTimer ??= Timer.periodic(
          const Duration(seconds: 20),
          (_) => _schedule(),
        );
        return;
      }
    }
    _wifiTimer?.cancel();
    _wifiTimer = null;
    for (final job in queued.toList()) {
      if (_running.length >= settings.maxConcurrent) break;
      if (job.state == JobState.waitingWifi) job.state = JobState.queued;
      unawaited(_run(job));
    }
  }

  Future<void> _run(DownloadJob job) async {
    if (_running.contains(job.id)) return;
    _running.add(job.id);
    job.state = JobState.running;
    job.errorKind = null;
    job.attempts++;
    notifyListeners();
    unawaited(store.save());
    _updateForeground();
    try {
      final estimated = job.choice.estimatedBytes;
      if (estimated != null) {
        final free = await platform.freeSpaceBytes(workDirectory.path);
        if (free != null && free < estimated) {
          throw const AppFailure(ErrorKind.lowStorage);
        }
      }
      final file = await engine.download(
        job: job,
        workDir: workDirectory,
        onProgress: (event) {
          job.progress = event.fraction;
          job.speedBytesPerSecond = event.speedBytesPerSecond;
          job.etaSeconds = event.etaSeconds;
          notifyListeners();
          _updateForeground();
        },
      );
      await _publish(job, file);
      job.state = JobState.completed;
      job.progress = 1;
      job.speedBytesPerSecond = null;
      job.etaSeconds = null;
    } on AppFailure catch (e) {
      if (e.kind == ErrorKind.cancelled) {
        // Pause/cancel already set the state; do not overwrite it.
        if (job.state == JobState.running) job.state = JobState.paused;
      } else {
        job.state = JobState.failed;
        job.errorKind = e.kind;
      }
      job.speedBytesPerSecond = null;
      job.etaSeconds = null;
    } catch (_) {
      job.state = JobState.failed;
      job.errorKind = ErrorKind.unknown;
    } finally {
      _running.remove(job.id);
      notifyListeners();
      unawaited(store.save());
      _updateForeground();
      _schedule();
    }
  }

  Future<void> _publish(DownloadJob job, File file) async {
    final ext = file.path.split('.').last.toLowerCase();
    final fileName = safeFileName(job.title, ext);
    final size = await file.length();
    final published = await platform.publishFile(
      path: file.path,
      fileName: fileName,
      mimeType: mimeTypeFor(ext, audioOnly: job.choice.audioOnly),
      customFolder: settings.saveTarget == SaveTarget.customFolder,
      customFolderUri: settings.customFolderUri,
    );
    String? localPath;
    if (published != null) {
      // The visible copy is the library copy; drop the private one.
      try {
        await file.delete();
      } catch (_) {}
    } else {
      localPath = file.path;
    }
    store.library.insert(
      0,
      LibraryItem(
        id: job.id,
        title: job.title,
        fileName: fileName,
        sizeBytes: size,
        addedAtMs: _clock().millisecondsSinceEpoch,
        contentUri: published?.contentUri,
        localPath: localPath,
        thumbnailUrl: job.thumbnailUrl,
        platform: job.platform,
        audioOnly: job.choice.audioOnly,
        locationLabel: published?.locationLabel ?? 'Laqtati (app folder)',
      ),
    );
  }

  Future<void> pauseJob(DownloadJob job) async {
    if (job.state != JobState.running && job.state != JobState.queued) return;
    job.state = JobState.paused;
    notifyListeners();
    unawaited(store.save());
    await engine.cancel(job.id);
  }

  void resumeJob(DownloadJob job) {
    if (job.state != JobState.paused &&
        job.state != JobState.failed &&
        job.state != JobState.cancelled) {
      return;
    }
    job.state = JobState.queued;
    job.errorKind = null;
    notifyListeners();
    unawaited(store.save());
    _schedule();
  }

  Future<void> cancelJob(DownloadJob job) async {
    final wasRunning = job.state == JobState.running;
    job.state = JobState.cancelled;
    job.speedBytesPerSecond = null;
    job.etaSeconds = null;
    notifyListeners();
    unawaited(store.save());
    if (wasRunning) await engine.cancel(job.id);
    await _deletePartials(job);
  }

  Future<void> removeJob(DownloadJob job) async {
    if (job.isActive || job.state == JobState.paused) {
      await cancelJob(job);
    }
    store.jobs.removeWhere((j) => j.id == job.id);
    notifyListeners();
    unawaited(store.save());
  }

  Future<void> _deletePartials(DownloadJob job) async {
    try {
      await for (final entity in workDirectory.list()) {
        if (entity is File &&
            entity.uri.pathSegments.last.startsWith('${job.id}.')) {
          await entity.delete();
        }
      }
    } catch (_) {}
  }

  Future<void> deleteLibraryItem(LibraryItem item) async {
    if (item.contentUri != null) {
      await platform.deleteUri(item.contentUri!);
    }
    if (item.localPath != null) {
      try {
        await File(item.localPath!).delete();
      } catch (_) {}
    }
    store.library.removeWhere((i) => i.id == item.id);
    notifyListeners();
    unawaited(store.save());
  }

  Future<void> updateSettings(void Function(AppSettings) change) async {
    change(settings);
    notifyListeners();
    await store.save();
    _schedule();
  }

  Future<void> refreshEngineVersion() async {
    engineVersion = await engine.engineVersion();
    notifyListeners();
  }

  Future<void> updateEngine(String Function(String?) ok, String fail) async {
    engineUpdating = true;
    engineUpdateMessage = null;
    notifyListeners();
    try {
      final version = await engine.updateEngine();
      engineVersion = version ?? engineVersion;
      engineUpdateMessage = ok(engineVersion);
    } catch (_) {
      engineUpdateMessage = fail;
    } finally {
      engineUpdating = false;
      notifyListeners();
    }
  }

  void _updateForeground() {
    final running = jobs.where((j) => j.state == JobState.running).toList();
    final percent = running.isEmpty
        ? 0
        : (running.map((j) => j.progress).reduce((a, b) => a + b) /
                  running.length *
                  100)
              .round();
    unawaited(
      platform.foregroundDownloads(
        count: running.length,
        title: running.isEmpty ? '' : running.first.title,
        percent: percent,
      ),
    );
  }
}
