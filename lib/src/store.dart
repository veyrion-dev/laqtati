/// Local JSON persistence: settings, queue, library, history.
/// One file, atomic-ish write (tmp + rename), fail-closed on corruption:
/// a corrupt store is reported and never overwritten by the seed.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';

class LocalStore {
  LocalStore(this.directory);

  final Directory directory;

  AppSettings settings = AppSettings();
  List<DownloadJob> jobs = [];
  List<LibraryItem> library = [];
  List<HistoryEntry> history = [];

  /// Set when the store file exists but cannot be parsed. While set,
  /// [save] is a no-op so the unreadable data is not destroyed.
  bool loadError = false;

  /// Last save failed (e.g. storage vanished); surfaced for diagnosis,
  /// never an unhandled async error.
  bool saveError = false;

  File get _file => File('${directory.path}/laqtati-store.json');

  Future<void> load() async {
    if (!await _file.exists()) return;
    try {
      final decoded = jsonDecode(await _file.readAsString());
      final root = Map<String, Object?>.from(decoded as Map);
      settings = AppSettings.fromJson(
        Map<String, Object?>.from(root['settings'] as Map? ?? const {}),
      );
      jobs = [
        for (final j in (root['jobs'] as List? ?? const []))
          DownloadJob.fromJson(Map<String, Object?>.from(j as Map)),
      ];
      library = [
        for (final j in (root['library'] as List? ?? const []))
          LibraryItem.fromJson(Map<String, Object?>.from(j as Map)),
      ];
      history = [
        for (final j in (root['history'] as List? ?? const []))
          HistoryEntry.fromJson(Map<String, Object?>.from(j as Map)),
      ];
    } catch (_) {
      loadError = true;
    }
  }

  Future<void> _saveChain = Future.value();

  /// Saves are serialised: concurrent callers (queue progress, settings,
  /// history) must not race on the same tmp file.
  Future<void> save() {
    _saveChain = _saveChain.then((_) => _saveNow());
    return _saveChain;
  }

  Future<void> _saveNow() async {
    if (loadError) return;
    try {
      await _write();
      saveError = false;
    } catch (_) {
      saveError = true;
    }
  }

  Future<void> _write() async {
    await directory.create(recursive: true);
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'settings': settings.toJson(),
        'jobs': [for (final j in jobs) j.toJson()],
        'library': [for (final i in library) i.toJson()],
        'history': [for (final h in history) h.toJson()],
      }),
      flush: true,
    );
    await tmp.rename(_file.path);
  }
}
