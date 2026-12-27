/// Data models for Laqtati. Raw values only; formatting happens at the
/// display edge (see core.dart).
library;

enum LanguageMode { auto, arabic, english }

enum ThemeChoice { auto, light, dark }

/// Where finished files are published.
enum SaveTarget {
  /// Downloads/Laqtati via MediaStore (API 29+), visible in gallery and
  /// file managers. Default.
  downloads,

  /// A folder the user picked with the Storage Access Framework.
  customFolder,
}

class AppSettings {
  AppSettings({
    this.languageMode = LanguageMode.auto,
    this.themeChoice = ThemeChoice.auto,
    this.saveTarget = SaveTarget.downloads,
    this.customFolderUri,
    this.customFolderName,
    this.defaultQuality = 720,
    this.wifiOnly = false,
    this.maxConcurrent = 2,
  });

  LanguageMode languageMode;
  ThemeChoice themeChoice;
  SaveTarget saveTarget;
  String? customFolderUri;
  String? customFolderName;

  /// Preferred video height (e.g. 720). 0 means "best available".
  int defaultQuality;
  bool wifiOnly;
  int maxConcurrent;

  Map<String, Object?> toJson() => {
    'languageMode': languageMode.name,
    'themeChoice': themeChoice.name,
    'saveTarget': saveTarget.name,
    'customFolderUri': customFolderUri,
    'customFolderName': customFolderName,
    'defaultQuality': defaultQuality,
    'wifiOnly': wifiOnly,
    'maxConcurrent': maxConcurrent,
  };

  static AppSettings fromJson(Map<String, Object?> j) => AppSettings(
    languageMode: LanguageMode.values.firstWhere(
      (e) => e.name == j['languageMode'],
      orElse: () => LanguageMode.auto,
    ),
    themeChoice: ThemeChoice.values.firstWhere(
      (e) => e.name == j['themeChoice'],
      orElse: () => ThemeChoice.auto,
    ),
    saveTarget: SaveTarget.values.firstWhere(
      (e) => e.name == j['saveTarget'],
      orElse: () => SaveTarget.downloads,
    ),
    customFolderUri: j['customFolderUri'] as String?,
    customFolderName: j['customFolderName'] as String?,
    defaultQuality: (j['defaultQuality'] as num?)?.toInt() ?? 720,
    wifiOnly: j['wifiOnly'] == true,
    maxConcurrent: ((j['maxConcurrent'] as num?)?.toInt() ?? 2).clamp(1, 4),
  );
}

/// One downloadable choice shown to the user after probing.
class FormatChoice {
  const FormatChoice({
    required this.id,
    required this.label,
    required this.ext,
    required this.selector,
    this.height,
    this.fps,
    this.estimatedBytes,
    this.audioOnly = false,
    this.audioFormat,
    this.needsMerge = false,
  });

  /// Stable id inside one probe result (e.g. `v720`, `a-mp3`).
  final String id;

  /// e.g. `720p`, `1080p60`, `MP3`.
  final String label;
  final String ext;

  /// yt-dlp `-f` selector that realises this choice.
  final String selector;
  final int? height;
  final int? fps;
  final int? estimatedBytes;
  final bool audioOnly;

  /// `mp3` / `m4a` when [audioOnly].
  final String? audioFormat;
  final bool needsMerge;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'ext': ext,
    'selector': selector,
    'height': height,
    'fps': fps,
    'estimatedBytes': estimatedBytes,
    'audioOnly': audioOnly,
    'audioFormat': audioFormat,
    'needsMerge': needsMerge,
  };

  static FormatChoice fromJson(Map<String, Object?> j) => FormatChoice(
    id: j['id'] as String? ?? '',
    label: j['label'] as String? ?? '',
    ext: j['ext'] as String? ?? 'mp4',
    selector: j['selector'] as String? ?? 'best',
    height: (j['height'] as num?)?.toInt(),
    fps: (j['fps'] as num?)?.toInt(),
    estimatedBytes: (j['estimatedBytes'] as num?)?.toInt(),
    audioOnly: j['audioOnly'] == true,
    audioFormat: j['audioFormat'] as String?,
    needsMerge: j['needsMerge'] == true,
  );
}

/// Result of probing one URL. Never carries cookies or http headers from
/// the extractor output — those are stripped at parse time.
class ProbeResult {
  const ProbeResult({
    required this.url,
    required this.title,
    required this.choices,
    this.thumbnailUrl,
    this.durationSeconds,
    this.uploader,
    this.platform,
    this.isDirectFile = false,
  });

  final String url;
  final String title;
  final List<FormatChoice> choices;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final String? uploader;
  final String? platform;

  /// True when the URL itself is a media file (mp4/mp3/…) downloaded with
  /// the resumable HTTP downloader instead of yt-dlp.
  final bool isDirectFile;
}

enum JobState {
  queued,
  running,
  paused,
  completed,
  failed,
  cancelled,

  /// Waiting because Wi-Fi-only is on and the connection is not Wi-Fi.
  waitingWifi,
}

class DownloadJob {
  DownloadJob({
    required this.id,
    required this.url,
    required this.title,
    required this.choice,
    this.thumbnailUrl,
    this.platform,
    this.isDirectFile = false,
    this.state = JobState.queued,
    this.progress = 0,
    this.speedBytesPerSecond,
    this.etaSeconds,
    this.errorKind,
    this.createdAtMs = 0,
    this.attempts = 0,
  });

  final String id;
  final String url;
  final String title;
  final FormatChoice choice;
  final String? thumbnailUrl;
  final String? platform;
  final bool isDirectFile;
  JobState state;

  /// 0..1, or null-ish 0 when unknown yet.
  double progress;
  double? speedBytesPerSecond;
  int? etaSeconds;
  ErrorKind? errorKind;
  final int createdAtMs;
  int attempts;

  bool get isActive =>
      state == JobState.running ||
      state == JobState.queued ||
      state == JobState.waitingWifi;

  Map<String, Object?> toJson() => {
    'id': id,
    'url': url,
    'title': title,
    'choice': choice.toJson(),
    'thumbnailUrl': thumbnailUrl,
    'platform': platform,
    'isDirectFile': isDirectFile,
    // A job that was running when the app died restarts as paused, with
    // its partial file kept for --continue resume.
    'state': (state == JobState.running ? JobState.paused : state).name,
    'progress': progress,
    'errorKind': errorKind?.name,
    'createdAtMs': createdAtMs,
    'attempts': attempts,
  };

  static DownloadJob fromJson(Map<String, Object?> j) => DownloadJob(
    id: j['id'] as String? ?? '',
    url: j['url'] as String? ?? '',
    title: j['title'] as String? ?? '',
    choice: FormatChoice.fromJson(
      Map<String, Object?>.from(j['choice'] as Map? ?? const {}),
    ),
    thumbnailUrl: j['thumbnailUrl'] as String?,
    platform: j['platform'] as String?,
    isDirectFile: j['isDirectFile'] == true,
    state: JobState.values.firstWhere(
      (e) => e.name == j['state'],
      orElse: () => JobState.paused,
    ),
    progress: (j['progress'] as num?)?.toDouble() ?? 0,
    errorKind: ErrorKind.values
        .where((e) => e.name == j['errorKind'])
        .firstOrNull,
    createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
    attempts: (j['attempts'] as num?)?.toInt() ?? 0,
  );
}

class LibraryItem {
  const LibraryItem({
    required this.id,
    required this.title,
    required this.fileName,
    required this.sizeBytes,
    required this.addedAtMs,
    this.contentUri,
    this.localPath,
    this.thumbnailUrl,
    this.platform,
    this.durationSeconds,
    this.audioOnly = false,
    this.locationLabel,
  });

  final String id;
  final String title;
  final String fileName;
  final int sizeBytes;
  final int addedAtMs;

  /// MediaStore / SAF content URI when published visibly.
  final String? contentUri;

  /// App-private path when publishing was not possible (pre-API-29 or a
  /// publish failure). Exactly one of the two is normally set.
  final String? localPath;
  final String? thumbnailUrl;
  final String? platform;
  final int? durationSeconds;
  final bool audioOnly;

  /// Human location, e.g. `Downloads/Laqtati`.
  final String? locationLabel;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'fileName': fileName,
    'sizeBytes': sizeBytes,
    'addedAtMs': addedAtMs,
    'contentUri': contentUri,
    'localPath': localPath,
    'thumbnailUrl': thumbnailUrl,
    'platform': platform,
    'durationSeconds': durationSeconds,
    'audioOnly': audioOnly,
    'locationLabel': locationLabel,
  };

  static LibraryItem fromJson(Map<String, Object?> j) => LibraryItem(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    fileName: j['fileName'] as String? ?? '',
    sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
    addedAtMs: (j['addedAtMs'] as num?)?.toInt() ?? 0,
    contentUri: j['contentUri'] as String?,
    localPath: j['localPath'] as String?,
    thumbnailUrl: j['thumbnailUrl'] as String?,
    platform: j['platform'] as String?,
    durationSeconds: (j['durationSeconds'] as num?)?.toInt(),
    audioOnly: j['audioOnly'] == true,
    locationLabel: j['locationLabel'] as String?,
  );
}

class HistoryEntry {
  const HistoryEntry({
    required this.url,
    required this.title,
    required this.atMs,
    this.platform,
    this.thumbnailUrl,
    this.downloaded = false,
  });

  final String url;
  final String title;
  final int atMs;
  final String? platform;
  final String? thumbnailUrl;
  final bool downloaded;

  Map<String, Object?> toJson() => {
    'url': url,
    'title': title,
    'atMs': atMs,
    'platform': platform,
    'thumbnailUrl': thumbnailUrl,
    'downloaded': downloaded,
  };

  static HistoryEntry fromJson(Map<String, Object?> j) => HistoryEntry(
    url: j['url'] as String? ?? '',
    title: j['title'] as String? ?? '',
    atMs: (j['atMs'] as num?)?.toInt() ?? 0,
    platform: j['platform'] as String?,
    thumbnailUrl: j['thumbnailUrl'] as String?,
    downloaded: j['downloaded'] == true,
  );
}

/// Named, user-facing failure states. Raw extractor output is mapped to
/// one of these and never shown to the user.
enum ErrorKind {
  invalidUrl,
  unsupportedSite,
  privateOrLogin,
  ageGated,
  regionLocked,
  expiredLink,
  offline,
  lowStorage,
  permissionDenied,
  engineOutdated,
  cancelled,
  unknown,
}

class AppFailure implements Exception {
  const AppFailure(this.kind, [this.detail]);
  final ErrorKind kind;

  /// Internal detail for logs/tests only; UI shows the named state.
  final String? detail;

  @override
  String toString() => 'AppFailure(${kind.name})';
}
