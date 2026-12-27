import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:laqtati/src/controller.dart';
import 'package:laqtati/src/models.dart';
import 'package:laqtati/src/platform.dart';
import 'package:laqtati/src/store.dart';

import 'fakes.dart';

void main() {
  late Directory dir;
  late FakeEngine engine;
  late FakePlatform platform;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('laqtati-test');
    engine = FakeEngine();
    platform = FakePlatform();
    controller = AppController(
      store: LocalStore(dir),
      engine: engine,
      platform: platform,
      workDirectory: Directory('${dir.path}/work'),
    );
    await controller.load();
  });

  tearDown(() async {
    controller.dispose();
    await dir.delete(recursive: true);
  });

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('condition not met in time');
  }

  Future<DownloadJob> enqueueOne() async {
    await controller.probe('https://youtu.be/abc');
    return controller.enqueue(controller.probeResult!.choices.first)!;
  }

  test('probe records history and enqueue starts the job', () async {
    final job = await enqueueOne();
    await pumpEventQueue();
    expect(controller.history.single.downloaded, isTrue);
    expect(job.state, JobState.running);
    expect(job.progress, 0.5);
    expect(platform.foregroundCalls.last, 1);
  });

  test('completion publishes to library and stops foreground', () async {
    final job = await enqueueOne();
    await pumpEventQueue();
    await engine.completeJob(job, controller.workDirectory);
    await until(() => job.state == JobState.completed);
    expect(controller.library.single.locationLabel, 'Downloads/Laqtati');
    expect(controller.library.single.contentUri, isNotNull);
    expect(platform.foregroundCalls.last, 0);
  });

  test('publish failure keeps the private file, labelled honestly', () async {
    platform.publishSucceeds = false;
    final job = await enqueueOne();
    await pumpEventQueue();
    await engine.completeJob(job, controller.workDirectory);
    await until(() => controller.library.isNotEmpty);
    expect(controller.library.single.locationLabel, contains('app folder'));
  });

  test('pause kills engine, resume re-runs the same job', () async {
    final job = await enqueueOne();
    await pumpEventQueue();
    await controller.pauseJob(job);
    await until(
      () => job.state == JobState.paused && controller.runningCount == 0,
    );
    expect(engine.cancelled, contains(job.id));
    controller.resumeJob(job);
    await until(() => job.state == JobState.running);
    expect(engine.downloadCalls, 2);
  });

  test('cancel deletes partial files', () async {
    final job = await enqueueOne();
    await pumpEventQueue();
    final partial = File('${controller.workDirectory.path}/${job.id}.mp4.part');
    await partial.parent.create(recursive: true);
    await partial.writeAsBytes([1, 2, 3]);
    await controller.cancelJob(job);
    await pumpEventQueue();
    expect(job.state, JobState.cancelled);
    expect(await partial.exists(), isFalse);
  });

  test('concurrent limit queues extra jobs', () async {
    await controller.updateSettings((s) => s.maxConcurrent = 1);
    final first = await enqueueOne();
    final second = await enqueueOne();
    await pumpEventQueue();
    expect(first.state, JobState.running);
    expect(second.state, JobState.queued);
    await engine.completeJob(first, controller.workDirectory);
    await pumpEventQueue();
    expect(second.state, JobState.running);
  });

  test('wifi-only parks jobs until wifi returns', () async {
    platform.kind = NetworkKind.mobile;
    await controller.updateSettings((s) => s.wifiOnly = true);
    final job = await enqueueOne();
    await pumpEventQueue();
    expect(job.state, JobState.waitingWifi);
    expect(engine.downloadCalls, 0);
    platform.kind = NetworkKind.wifi;
    await controller.updateSettings((s) => s.wifiOnly = true);
    await pumpEventQueue();
    expect(job.state, JobState.running);
  });

  test('failed job carries named error and retry re-queues', () async {
    final job = await enqueueOne();
    await pumpEventQueue();
    engine.completers[job.id]?.completeError(
      const AppFailure(ErrorKind.regionLocked),
    );
    await pumpEventQueue();
    expect(job.state, JobState.failed);
    expect(job.errorKind, ErrorKind.regionLocked);
    controller.resumeJob(job);
    await pumpEventQueue();
    expect(job.state, JobState.running);
  });

  test('queue and settings persist; running restarts as paused', () async {
    final job = await enqueueOne();
    await pumpEventQueue();
    await controller.updateSettings((s) {
      s.languageMode = LanguageMode.arabic;
      s.defaultQuality = 480;
    });
    await controller.store.save();

    final reloaded = AppController(
      store: LocalStore(dir),
      engine: FakeEngine(),
      platform: FakePlatform(),
      workDirectory: controller.workDirectory,
    );
    await reloaded.store.load();
    expect(reloaded.settings.languageMode, LanguageMode.arabic);
    expect(reloaded.settings.defaultQuality, 480);
    expect(reloaded.jobs.single.id, job.id);
    expect(reloaded.jobs.single.state, JobState.paused);
    reloaded.dispose();
  });

  test('corrupt store fails closed and is not overwritten', () async {
    final file = File('${dir.path}/laqtati-store.json');
    await file.writeAsString('{broken');
    final store = LocalStore(dir);
    await store.load();
    expect(store.loadError, isTrue);
    await store.save();
    expect(await file.readAsString(), '{broken');
  });

  test('invalid probe input is a named error, no engine call', () async {
    await controller.probe('not a link');
    expect(controller.probeError, ErrorKind.invalidUrl);
    expect(controller.history, isEmpty);
  });

  test('shared text opens the probe flow', () async {
    controller.handleSharedText('check this https://youtu.be/xyz please');
    await pumpEventQueue();
    expect(controller.tabIndex, 0);
    expect(controller.probeResult?.title, 'Sample video');
  });
}
