import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/controller.dart';
import 'src/engine.dart';
import 'src/platform.dart';
import 'src/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final work = Directory('${docs.path}/downloads-work');
  await work.create(recursive: true);
  final controller = AppController(
    store: LocalStore(docs),
    engine: ChannelEngine(),
    platform: ChannelPlatformBridge(),
    workDirectory: work,
  );
  await controller.load();
  runApp(
    ProviderScope(
      overrides: [controllerProvider.overrideWith((ref) => controller)],
      child: const LaqtatiApp(),
    ),
  );
}
