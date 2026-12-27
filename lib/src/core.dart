/// Pure logic: URL/platform detection, format grouping, formatting,
/// filename safety and error mapping. All unit-tested.
library;

import 'models.dart';

/// Extracts the first http(s) URL from shared/pasted text, or null.
String? extractUrl(String text) {
  final match = RegExp(r'https?://[^\s<>"\)\]]+').firstMatch(text.trim());
  if (match == null) return null;
  var url = match.group(0)!;
  // Trailing punctuation from sentences is not part of the link.
  while (url.isNotEmpty && '.,;:!?'.contains(url[url.length - 1])) {
    url = url.substring(0, url.length - 1);
  }
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  return url;
}

bool isValidHttpUrl(String text) => extractUrl(text) != null;

const _platformHosts = <String, String>{
  'youtube.com': 'YouTube',
  'youtu.be': 'YouTube',
  'facebook.com': 'Facebook',
  'fb.watch': 'Facebook',
  'instagram.com': 'Instagram',
  'tiktok.com': 'TikTok',
  'twitter.com': 'X',
  'x.com': 'X',
  'vimeo.com': 'Vimeo',
  'dailymotion.com': 'Dailymotion',
  'twitch.tv': 'Twitch',
  'reddit.com': 'Reddit',
  'soundcloud.com': 'SoundCloud',
  'archive.org': 'Archive.org',
};

/// Display name of the platform a URL belongs to, or null for other sites.
String? platformOf(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  for (final entry in _platformHosts.entries) {
    if (host == entry.key || host.endsWith('.${entry.key}')) return entry.value;
  }
  return null;
}

const directMediaExtensions = {
  'mp4',
  'webm',
  'mkv',
  'mov',
  'm4v',
  'mp3',
  'm4a',
  'opus',
  'ogg',
  'wav',
};

/// True when the URL path itself points at a media file we can fetch with
/// the resumable HTTP downloader.
bool isDirectMediaUrl(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  return directMediaExtensions.contains(path.substring(dot + 1));
}

bool isAudioExtension(String ext) =>
    const {'mp3', 'm4a', 'opus', 'ogg', 'wav', 'aac'}.contains(ext);

/// Heuristic: does this browser URL look like a video page worth probing?
bool looksLikeVideoPage(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  if (isDirectMediaUrl(url)) return true;
  final host = uri.host.toLowerCase();
  final path = uri.path.toLowerCase();
  bool on(String domain) => host == domain || host.endsWith('.$domain');
  if (on('youtube.com')) {
    return path.startsWith('/watch') ||
        path.startsWith('/shorts/') ||
        path.startsWith('/live/');
  }
  if (on('youtu.be')) return path.length > 1;
  if (on('facebook.com') || on('fb.watch')) {
    return path.contains('/watch') ||
        path.contains('/videos/') ||
        path.contains('/reel/') ||
        host.startsWith('fb.watch');
  }
  if (on('instagram.com')) {
    return path.startsWith('/reel/') ||
        path.startsWith('/reels/') ||
        path.startsWith('/p/') ||
        path.startsWith('/tv/');
  }
  if (on('tiktok.com')) return path.contains('/video/');
  if (on('x.com') || on('twitter.com')) return path.contains('/status/');
  if (on('vimeo.com')) return RegExp(r'^/\d+').hasMatch(path);
  if (on('dailymotion.com')) return path.startsWith('/video/');
  if (on('twitch.tv')) {
    return path.startsWith('/videos/') || path.contains('/clip/');
  }
  // Unknown site: still allow probing any non-root page; yt-dlp decides.
  return path.length > 1;
}

/// True when the browser landed on a sign-in page. We name the state and
/// never try to extract cookies or bypass the wall.
bool looksLikeLoginPage(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  final host = uri.host.toLowerCase();
  final path = uri.path.toLowerCase();
  if (host.startsWith('accounts.') || host.startsWith('login.')) return true;
  return path.contains('/login') ||
      path.contains('/signin') ||
      path.contains('/sign-in') ||
      path.contains('/accounts/login');
}

/// Normalises what the user typed in the browser bar into a URL: full
/// URLs pass through, bare domains get https://, anything else becomes a
/// web search.
String browserInputToUrl(String input) {
  final text = input.trim();
  if (text.isEmpty) return 'about:blank';
  final extracted = extractUrl(text);
  if (extracted != null && !text.contains(' ')) return extracted;
  if (!text.contains(' ') && text.contains('.')) {
    return 'https://$text';
  }
  return 'https://duckduckgo.com/?q=${Uri.encodeQueryComponent(text)}';
}

/// One raw format row from yt-dlp's JSON (already stripped of cookies and
/// headers by the parser).
class RawFormat {
  const RawFormat({
    required this.formatId,
    required this.ext,
    this.height,
    this.fps,
    this.filesize,
    this.filesizeApprox,
    this.vcodec,
    this.acodec,
    this.tbr,
    this.abr,
  });

  final String formatId;
  final String ext;
  final int? height;
  final double? fps;
  final int? filesize;
  final int? filesizeApprox;
  final String? vcodec;
  final String? acodec;
  final double? tbr;
  final double? abr;

  bool get hasVideo => vcodec != null && vcodec != 'none';
  bool get hasAudio => acodec != null && acodec != 'none';
  int? get size => filesize ?? filesizeApprox;
}

/// Groups raw yt-dlp formats into the short choice list the user sees:
/// one row per video height (best compatible stream wins) plus MP3/M4A
/// audio-only rows when an audio stream exists.
List<FormatChoice> buildChoices(List<RawFormat> formats) {
  final videos = formats.where((f) => f.hasVideo && (f.height ?? 0) > 0);
  final audios = formats.where((f) => !f.hasVideo && f.hasAudio).toList()
    ..sort((a, b) => (b.abr ?? b.tbr ?? 0).compareTo(a.abr ?? a.tbr ?? 0));
  final bestAudio = audios.firstOrNull;

  final byHeight = <int, List<RawFormat>>{};
  for (final f in videos) {
    byHeight.putIfAbsent(f.height!, () => []).add(f);
  }

  int rank(RawFormat f) {
    var score = 0;
    // Prefer streams that merge cleanly into MP4 (H.264 + AAC) so the
    // result plays everywhere; then combined audio+video; then bitrate.
    if ((f.vcodec ?? '').startsWith('avc1')) score += 40;
    if (f.ext == 'mp4') score += 20;
    if (f.hasAudio) score += 10;
    score += ((f.tbr ?? 0) / 1000).clamp(0, 9).toInt();
    return score;
  }

  final heights = byHeight.keys.toList()..sort((a, b) => b.compareTo(a));
  final choices = <FormatChoice>[];
  for (final height in heights) {
    final candidates = byHeight[height]!..sort((a, b) => rank(b) - rank(a));
    final best = candidates.first;
    final fps = best.fps?.round();
    final label = fps != null && fps > 30 ? '${height}p$fps' : '${height}p';
    final needsMerge = !best.hasAudio && bestAudio != null;
    final estimated = best.size == null
        ? null
        : best.size! + (needsMerge ? (bestAudio.size ?? 0) : 0);
    choices.add(
      FormatChoice(
        id: 'v$height',
        label: label,
        ext: best.ext,
        selector: needsMerge
            ? '${best.formatId}+bestaudio/${best.formatId}'
            : best.formatId,
        height: height,
        fps: fps,
        estimatedBytes: estimated,
        needsMerge: needsMerge,
      ),
    );
  }

  if (choices.isEmpty && formats.isNotEmpty) {
    // No height metadata (some extractors): offer best overall.
    choices.add(
      const FormatChoice(
        id: 'best',
        label: 'Best',
        ext: 'mp4',
        selector: 'bestvideo+bestaudio/best',
        needsMerge: true,
      ),
    );
  }

  if (bestAudio != null || choices.isNotEmpty) {
    for (final audioFormat in const ['mp3', 'm4a']) {
      choices.add(
        FormatChoice(
          id: 'a-$audioFormat',
          label: audioFormat.toUpperCase(),
          ext: audioFormat,
          selector: 'bestaudio/best',
          estimatedBytes: bestAudio?.size,
          audioOnly: true,
          audioFormat: audioFormat,
        ),
      );
    }
  }
  return choices;
}

/// Picks the choice matching the user's default quality (nearest height
/// not above the preference, else the smallest video, else first).
FormatChoice? pickDefaultChoice(List<FormatChoice> choices, int preferred) {
  final videos = choices.where((c) => !c.audioOnly).toList();
  if (videos.isEmpty) return choices.firstOrNull;
  if (preferred <= 0) return videos.first;
  for (final c in videos) {
    if ((c.height ?? 0) <= preferred) return c;
  }
  return videos.last;
}

/// yt-dlp arguments for one job. Pause = kill the process; resume runs
/// the same command again and `--continue` picks the `.part` file up.
List<String> downloadArgs({
  required String url,
  required FormatChoice choice,
  required String outputTemplate,
}) {
  final args = <String>[
    '--no-playlist',
    '--continue',
    '--newline',
    '--no-warnings',
    '-f',
    choice.selector,
    '-o',
    outputTemplate,
  ];
  if (choice.audioOnly) {
    args.addAll([
      '-x',
      '--audio-format',
      choice.audioFormat ?? 'mp3',
      '--audio-quality',
      '0',
    ]);
  } else if (choice.needsMerge) {
    args.addAll(['--merge-output-format', 'mp4/mkv']);
  }
  args.add(url);
  return args;
}

List<String> probeArgs(String url) => [
  '--no-playlist',
  '--dump-single-json',
  '--no-warnings',
  url,
];

/// Maps raw extractor / network error text to a named state. The raw text
/// itself is never displayed.
ErrorKind mapError(String raw) {
  final s = raw.toLowerCase();
  bool has(List<String> needles) => needles.any(s.contains);
  if (has([
    'sign in to confirm your age',
    'age-restricted',
    'age restricted',
    'inappropriate for some users',
  ])) {
    return ErrorKind.ageGated;
  }
  if (has([
    'private video',
    'login required',
    'log in',
    'sign in',
    'members-only',
    'members only',
    'join this channel',
    'this video is available to',
    'cookies',
    'authentication',
  ])) {
    return ErrorKind.privateOrLogin;
  }
  if (has([
    'not available in your country',
    'available in your country',
    'blocked it in your country',
    'geo',
    'region',
  ])) {
    return ErrorKind.regionLocked;
  }
  if (has([
    'video unavailable',
    'has been removed',
    'no longer available',
    '404',
    'not found',
    'expired',
  ])) {
    return ErrorKind.expiredLink;
  }
  if (has(['unsupported url', 'no suitable extractor', 'unable to extract'])) {
    return ErrorKind.unsupportedSite;
  }
  if (has(['no space left', 'disk full', 'not enough space'])) {
    return ErrorKind.lowStorage;
  }
  if (has(['permission denied', 'operation not permitted'])) {
    return ErrorKind.permissionDenied;
  }
  if (has([
    'failed to resolve',
    'network is unreachable',
    'connection refused',
    'timed out',
    'timeout',
    'temporary failure',
    'socket',
    'urlopen error',
  ])) {
    return ErrorKind.offline;
  }
  if (has([
    'please update',
    'outdated',
    'signature extraction failed',
    'nsig',
    'unable to download webpage',
    'http error 403',
    'http error 429',
    'confirm you’re not a bot',
    "confirm you're not a bot",
  ])) {
    return ErrorKind.engineOutdated;
  }
  return ErrorKind.unknown;
}

/// Safe file name from a video title: keeps Arabic, drops path-hostile
/// characters, caps length.
String safeFileName(String title, String ext) {
  var base = title
      .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (base.isEmpty) base = 'video';
  if (base.length > 80) base = base.substring(0, 80).trim();
  return '$base.$ext';
}

String formatBytes(int? bytes) {
  if (bytes == null) return '—';
  if (bytes < 1024) return '$bytes B';
  final units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unit]}';
}

String formatSpeed(double? bytesPerSecond) =>
    bytesPerSecond == null ? '—' : '${formatBytes(bytesPerSecond.round())}/s';

String formatDuration(int? seconds) {
  if (seconds == null) return '—';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String formatEta(int? seconds) {
  if (seconds == null || seconds < 0) return '—';
  if (seconds < 60) return '${seconds}s';
  final m = seconds ~/ 60;
  if (m < 60) return '${m}m ${seconds % 60}s';
  return '${m ~/ 60}h ${m % 60}m';
}

/// Parses one yt-dlp progress line. Returns null for non-progress lines.
/// The native callback already gives percent + ETA; the line adds speed.
({double percent, double? speedBytes})? parseProgressLine(String line) {
  final match = RegExp(
    r'\[download\]\s+([\d.]+)%(?:\s+of\s+~?[\d.]+\w+)?(?:\s+at\s+([\d.]+)([KMG]i?B)/s)?',
  ).firstMatch(line);
  if (match == null) return null;
  final percent = double.tryParse(match.group(1)!) ?? 0;
  double? speed;
  if (match.group(2) != null) {
    final value = double.tryParse(match.group(2)!) ?? 0;
    final unit = match.group(3)!;
    final factor = unit.startsWith('G')
        ? 1024 * 1024 * 1024
        : unit.startsWith('M')
        ? 1024 * 1024
        : 1024;
    speed = value * factor;
  }
  return (percent: percent, speedBytes: speed);
}
