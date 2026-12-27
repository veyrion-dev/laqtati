import 'package:flutter_test/flutter_test.dart';
import 'package:laqtati/src/core.dart';
import 'package:laqtati/src/engine.dart';
import 'package:laqtati/src/l10n.dart';
import 'package:laqtati/src/models.dart';

void main() {
  group('URL extraction and platform detection', () {
    test('extracts URL from shared text with punctuation', () {
      expect(
        extractUrl('شوف ده https://youtu.be/abc123.'),
        'https://youtu.be/abc123',
      );
      expect(extractUrl('no link here'), isNull);
      expect(extractUrl('https://'), isNull);
    });

    test('platform names', () {
      expect(platformOf('https://www.youtube.com/watch?v=x'), 'YouTube');
      expect(platformOf('https://m.facebook.com/watch'), 'Facebook');
      expect(platformOf('https://www.tiktok.com/@a/video/1'), 'TikTok');
      expect(platformOf('https://example.com/video'), isNull);
    });

    test('direct media detection ignores query strings', () {
      expect(isDirectMediaUrl('https://cdn.example.com/a/b.mp4?tok=1'), isTrue);
      expect(isDirectMediaUrl('https://youtube.com/watch?v=x'), isFalse);
    });

    test('video page detection for the browser button', () {
      expect(looksLikeVideoPage('https://www.youtube.com/watch?v=x'), isTrue);
      expect(looksLikeVideoPage('https://www.youtube.com/'), isFalse);
      expect(looksLikeVideoPage('https://www.instagram.com/reel/abc/'), isTrue);
      expect(looksLikeVideoPage('https://www.instagram.com/explore/'), isFalse);
      expect(looksLikeVideoPage('https://x.com/user/status/123'), isTrue);
      expect(looksLikeVideoPage('https://vimeo.com/123456'), isTrue);
    });

    test('login wall detection', () {
      expect(looksLikeLoginPage('https://accounts.google.com/signin'), isTrue);
      expect(
        looksLikeLoginPage('https://www.instagram.com/accounts/login/'),
        isTrue,
      );
      expect(looksLikeLoginPage('https://www.youtube.com/watch?v=x'), isFalse);
    });

    test('browser input normalisation', () {
      expect(browserInputToUrl('youtube.com'), 'https://youtube.com');
      expect(browserInputToUrl('https://youtu.be/x'), 'https://youtu.be/x');
      expect(browserInputToUrl('cute cats'), contains('duckduckgo.com'));
    });
  });

  group('format grouping', () {
    final formats = [
      const RawFormat(
        formatId: '137',
        ext: 'mp4',
        height: 1080,
        fps: 30,
        filesize: 80000000,
        vcodec: 'avc1.640028',
        acodec: 'none',
        tbr: 4000,
      ),
      const RawFormat(
        formatId: '248',
        ext: 'webm',
        height: 1080,
        fps: 30,
        filesize: 60000000,
        vcodec: 'vp9',
        acodec: 'none',
        tbr: 3000,
      ),
      const RawFormat(
        formatId: '136',
        ext: 'mp4',
        height: 720,
        fps: 60,
        filesize: 40000000,
        vcodec: 'avc1.4d401f',
        acodec: 'none',
      ),
      const RawFormat(
        formatId: '18',
        ext: 'mp4',
        height: 360,
        filesize: 15000000,
        vcodec: 'avc1.42001E',
        acodec: 'mp4a.40.2',
      ),
      const RawFormat(
        formatId: '140',
        ext: 'm4a',
        filesize: 5000000,
        vcodec: 'none',
        acodec: 'mp4a.40.2',
        abr: 128,
      ),
    ];

    test('one row per height, mp4-compatible wins, audio rows appended', () {
      final choices = buildChoices(formats);
      expect(choices.map((c) => c.label), [
        '1080p',
        '720p60',
        '360p',
        'MP3',
        'M4A',
      ]);
      final hd = choices.first;
      expect(hd.selector, '137+bestaudio/137');
      expect(hd.needsMerge, isTrue);
      expect(hd.estimatedBytes, 85000000);
      final sd = choices[2];
      expect(sd.needsMerge, isFalse);
      expect(choices.last.audioOnly, isTrue);
    });

    test('default quality picks nearest not above preference', () {
      final choices = buildChoices(formats);
      expect(pickDefaultChoice(choices, 720)?.label, '720p60');
      expect(pickDefaultChoice(choices, 0)?.label, '1080p');
      expect(pickDefaultChoice(choices, 144)?.label, '360p');
    });

    test('download args carry continue + merge / audio extraction', () {
      final choices = buildChoices(formats);
      final video = downloadArgs(
        url: 'https://youtu.be/x',
        choice: choices.first,
        outputTemplate: '/tmp/j.%(ext)s',
      );
      expect(video, contains('--continue'));
      expect(video, contains('--merge-output-format'));
      expect(video.last, 'https://youtu.be/x');
      final audio = downloadArgs(
        url: 'https://youtu.be/x',
        choice: choices[3],
        outputTemplate: '/tmp/j.%(ext)s',
      );
      expect(audio, contains('-x'));
      expect(audio, contains('mp3'));
    });
  });

  group('probe JSON parsing', () {
    test('parses title/formats and never surfaces cookies', () {
      const json = '''
{"title":"Big Buck Bunny","uploader":"Blender","duration":596,
 "thumbnail":"https://example.com/t.jpg",
 "formats":[
  {"format_id":"1","ext":"mp4","height":360,"filesize":61878609,
   "vcodec":"avc1","acodec":"mp4a","cookies":"secret-value",
   "http_headers":{"Cookie":"secret-value"}},
  {"format_id":"2","ext":"m4a","filesize":1000,"vcodec":"none","acodec":"mp4a"}
 ]}''';
      final result = parseProbeJson('https://archive.org/details/x', json);
      expect(result.title, 'Big Buck Bunny');
      expect(result.platform, 'Archive.org');
      expect(result.choices.first.label, '360p');
      expect(result.toString(), isNot(contains('secret-value')));
    });
  });

  group('error mapping', () {
    test('named states', () {
      expect(mapError('ERROR: Private video'), ErrorKind.privateOrLogin);
      expect(mapError('Sign in to confirm your age'), ErrorKind.ageGated);
      expect(
        mapError(
          'The uploader has not made this video available in your country',
        ),
        ErrorKind.regionLocked,
      );
      expect(
        mapError('ERROR: Unsupported URL: https://x'),
        ErrorKind.unsupportedSite,
      );
      expect(mapError('Video unavailable'), ErrorKind.expiredLink);
      expect(mapError('Failed to resolve host'), ErrorKind.offline);
      expect(mapError('No space left on device'), ErrorKind.lowStorage);
      expect(mapError('HTTP Error 403: Forbidden'), ErrorKind.engineOutdated);
      expect(mapError('something odd'), ErrorKind.unknown);
    });
  });

  group('formatting and filenames', () {
    test('bytes/duration/eta/speed', () {
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(42000000), '40.1 MB');
      expect(formatBytes(null), '—');
      expect(formatDuration(754), '12:34');
      expect(formatDuration(3723), '1:02:03');
      expect(formatEta(95), '1m 35s');
      expect(formatSpeed(2000000), '1.9 MB/s');
    });

    test('safe file names keep Arabic, drop hostile chars', () {
      expect(
        safeFileName('فيديو: تجريبي/جديد?', 'mp4'),
        'فيديو تجريبي جديد.mp4',
      );
      expect(safeFileName('   ', 'mp3'), 'video.mp3');
      expect(safeFileName('a' * 200, 'mp4').length, lessThan(90));
    });

    test('progress line parsing with speed', () {
      final parsed = parseProgressLine(
        '[download]  42.5% of 40.00MiB at 2.50MiB/s ETA 00:09',
      );
      expect(parsed?.percent, 42.5);
      expect(parsed?.speedBytes, closeTo(2.5 * 1024 * 1024, 1));
      expect(parseProgressLine('[youtube] Extracting URL'), isNull);
    });
  });

  test('every string key exists in Arabic and English', () {
    expect(Strings.arKeys, Strings.enKeys);
  });
}
