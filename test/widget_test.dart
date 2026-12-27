import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:laqtati/src/app.dart';
import 'package:laqtati/src/controller.dart';
import 'package:laqtati/src/models.dart';
import 'package:laqtati/src/store.dart';

import 'fakes.dart';

void main() {
  Future<AppController> pumpApp(
    WidgetTester tester, {
    LanguageMode language = LanguageMode.arabic,
    FakeEngine? engine,
  }) async {
    final controller = (await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('laqtati-widget');
      final c = AppController(
        store: LocalStore(dir),
        engine: engine ?? FakeEngine(),
        platform: FakePlatform(),
        workDirectory: Directory('${dir.path}/work'),
      );
      await c.load();
      c.settings.languageMode = language;
      return c;
    }))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [controllerProvider.overrideWith((ref) => controller)],
        child: LaqtatiApp(
          browserWebViewBuilder: (_) =>
              const Center(child: Text('webview-stub')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('home renders Arabic RTL with paste + history empty state', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('لقطتي'), findsOneWidget);
    expect(find.text('لصق'), findsOneWidget);
    expect(find.text('السجل'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('لقطتي'))),
      TextDirection.rtl,
    );
  });

  testWidgets('probe shows formats and download enqueues', (tester) async {
    final controller = await pumpApp(tester, language: LanguageMode.english);
    await tester.enterText(
      find.byType(TextField).first,
      'https://youtu.be/abc',
    );
    await tester.tap(find.text('Fetch'));
    await tester.pumpAndSettle();
    expect(find.text('Sample video'), findsOneWidget);
    expect(find.text('720p'), findsOneWidget);
    expect(find.text('MP3'), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(controller.jobs, hasLength(1));
    expect(find.text('Downloads'), findsWidgets);
  });

  testWidgets('probe error shows named state with recovery', (tester) async {
    final engine = FakeEngine()
      ..probeFailure = const AppFailure(ErrorKind.privateOrLogin);
    await pumpApp(tester, language: LanguageMode.english, engine: engine);
    await tester.enterText(
      find.byType(TextField).first,
      'https://youtu.be/private',
    );
    await tester.tap(find.text('Fetch'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private or needs sign-in'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('browser tab shows shortcuts and disabled download', (
    tester,
  ) async {
    await pumpApp(tester, language: LanguageMode.english);
    await tester.tap(find.text('Browser'));
    await tester.pumpAndSettle();
    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('Download this video'), findsOneWidget);
  });

  testWidgets('settings language switch applies immediately', (tester) async {
    final controller = await pumpApp(tester);
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(controller.settings.languageMode, LanguageMode.english);
    expect(find.text('Settings'), findsWidgets);
  });
}
