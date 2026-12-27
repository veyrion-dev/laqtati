/// Arabic + English strings. Every key exists in both languages;
/// a test enforces that.
library;

class Strings {
  const Strings(this.arabic);
  final bool arabic;

  String t(String key) => (arabic ? _ar : _en)[key] ?? _en[key] ?? key;

  String f(String key, Map<String, Object?> values) {
    var s = t(key);
    values.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  static Set<String> get enKeys => _en.keys.toSet();
  static Set<String> get arKeys => _ar.keys.toSet();
}

const _en = <String, String>{
  'appName': 'Laqtati',
  'tagline': 'Catch any video — paste a link or browse inside',
  'tabHome': 'Home',
  'tabBrowser': 'Browser',
  'tabDownloads': 'Downloads',
  'tabLibrary': 'Library',
  'tabSettings': 'Settings',
  'pasteHint': 'Paste a video link…',
  'paste': 'Paste',
  'probe': 'Fetch',
  'probing': 'Fetching video info…',
  'clipboardEmpty': 'Clipboard has no link',
  'chooseQuality': 'Choose quality',
  'audioOnly': 'Audio only',
  'download': 'Download',
  'addedToQueue': 'Added to downloads',
  'history': 'History',
  'historyEmpty': 'Links you fetch will appear here',
  'clearHistory': 'Clear history',
  'clearHistoryConfirm': 'Clear all history?',
  'cancel': 'Cancel',
  'clear': 'Clear',
  'downloadsEmpty': 'No downloads yet',
  'downloadsEmptyHint':
      'Fetch a link on Home, or browse and tap the download button',
  'stateQueued': 'Queued',
  'stateRunning': 'Downloading',
  'statePaused': 'Paused',
  'stateCompleted': 'Done',
  'stateFailed': 'Failed',
  'stateCancelled': 'Cancelled',
  'stateWaitingWifi': 'Waiting for Wi-Fi',
  'pause': 'Pause',
  'resume': 'Resume',
  'retry': 'Retry',
  'remove': 'Remove',
  'libraryEmpty': 'Nothing downloaded yet',
  'libraryEmptyHint': 'Finished downloads live here and in Downloads/Laqtati',
  'play': 'Play',
  'share': 'Share',
  'delete': 'Delete',
  'deleteConfirm': 'Delete “{title}” from the phone?',
  'openLocation': 'Open location',
  'savedIn': 'Saved in {place}',
  'browserHint': 'Search or type an address',
  'browserDownload': 'Download this video',
  'browserNoVideo': 'Open a video page, then tap download',
  'browserLoginWall':
      'This page needs sign-in. Laqtati does not extract cookies or bypass login walls — public links only.',
  'shortcuts': 'Shortcuts',
  'settingsLanguage': 'Language',
  'langAuto': 'Auto (device)',
  'langArabic': 'العربية',
  'langEnglish': 'English',
  'settingsTheme': 'Theme',
  'themeAuto': 'Auto',
  'themeLight': 'Light',
  'themeDark': 'Dark',
  'settingsSave': 'Save to',
  'saveDownloads': 'Downloads/Laqtati',
  'saveCustom': 'Chosen folder',
  'chooseFolder': 'Choose folder…',
  'settingsQuality': 'Default quality',
  'qualityBest': 'Best available',
  'settingsWifiOnly': 'Download on Wi-Fi only',
  'settingsConcurrent': 'Downloads at once',
  'settingsEngine': 'Download engine',
  'engineVersion': 'yt-dlp {version}',
  'engineUnknown': 'yt-dlp (version unknown until first use)',
  'engineUpdate': 'Update engine',
  'engineUpdating': 'Updating…',
  'engineUpdated': 'Engine is up to date ({version})',
  'engineUpdateFailed': 'Update failed — check connection and retry',
  'about': 'About & limits',
  'aboutBody':
      'Laqtati downloads public videos for your personal use with the '
      'open-source yt-dlp engine and FFmpeg, entirely on this phone. '
      'No account, no ads, nothing uploaded.\n\n'
      'Limits: private, paid, login-walled or DRM-protected content is '
      'not bypassed. Sites change often; when one breaks, update the '
      'engine in Settings. Respect the rights of video owners and each '
      'site’s terms.',
  'licences': 'Open-source licences',
  'licencesBody':
      'yt-dlp — Unlicense.\n'
      'youtubedl-android and FFmpeg — GPL-3.0. Because Laqtati ships '
      'them, the app as distributed is under GPL-3.0 and its source '
      'must be available to recipients.\n'
      'Flutter, Riverpod, webview_flutter, video_player, path_provider '
      '— BSD-3-Clause.',
  'errInvalidUrl': 'That is not a valid link. Paste the full video link.',
  'errUnsupportedSite':
      'This site is not supported by the engine yet. Try another link, or update the engine.',
  'errPrivateOrLogin':
      'This video is private or needs sign-in. Laqtati only downloads public videos.',
  'errAgeGated': 'This video is age-restricted and needs a signed-in account.',
  'errRegionLocked': 'This video is blocked in your region.',
  'errExpiredLink': 'This link is expired or the video was removed.',
  'errOffline': 'No connection. Check the internet and retry.',
  'errLowStorage': 'Not enough free space on the phone.',
  'errPermissionDenied': 'Permission denied. Allow it and retry.',
  'errEngineOutdated':
      'The site changed or is blocking the engine. Update the engine in Settings, then retry.',
  'errUnknown': 'Something went wrong. Retry, or update the engine.',
  'errCancelled': 'Cancelled.',
  'recoveryRetry': 'Retry',
  'recoveryUpdateEngine': 'Update engine',
  'recoveryOpenSettings': 'Open Settings',
  'notifDownloading': 'Downloading {count} video(s)',
  'playerError':
      'This file cannot be played inside the app. Try sharing it to a player.',
  'sizeUnknown': 'size unknown',
};

const _ar = <String, String>{
  'appName': 'لقطتي',
  'tagline': 'القط أي فيديو — الصق رابط أو تصفح من جوّه',
  'tabHome': 'الرئيسية',
  'tabBrowser': 'المتصفح',
  'tabDownloads': 'التنزيلات',
  'tabLibrary': 'المكتبة',
  'tabSettings': 'الإعدادات',
  'pasteHint': 'الصق رابط الفيديو…',
  'paste': 'لصق',
  'probe': 'جلب',
  'probing': 'بنجيب بيانات الفيديو…',
  'clipboardEmpty': 'مفيش رابط في الحافظة',
  'chooseQuality': 'اختار الجودة',
  'audioOnly': 'صوت بس',
  'download': 'تنزيل',
  'addedToQueue': 'اتضاف للتنزيلات',
  'history': 'السجل',
  'historyEmpty': 'الروابط اللي تجلبها هتظهر هنا',
  'clearHistory': 'مسح السجل',
  'clearHistoryConfirm': 'تمسح السجل كله؟',
  'cancel': 'إلغاء',
  'clear': 'مسح',
  'downloadsEmpty': 'مفيش تنزيلات لسه',
  'downloadsEmptyHint': 'اجلب رابط من الرئيسية، أو تصفح واضغط زر التنزيل',
  'stateQueued': 'في الانتظار',
  'stateRunning': 'بينزّل',
  'statePaused': 'موقوف',
  'stateCompleted': 'خلص',
  'stateFailed': 'فشل',
  'stateCancelled': 'اتلغى',
  'stateWaitingWifi': 'مستني الواي فاي',
  'pause': 'إيقاف',
  'resume': 'استكمال',
  'retry': 'إعادة',
  'remove': 'حذف من القائمة',
  'libraryEmpty': 'لسه مفيش حاجة اتنزّلت',
  'libraryEmptyHint': 'التنزيلات اللي تخلص هتلاقيها هنا وفي Downloads/Laqtati',
  'play': 'تشغيل',
  'share': 'مشاركة',
  'delete': 'حذف',
  'deleteConfirm': 'تحذف «{title}» من الموبايل؟',
  'openLocation': 'فتح المكان',
  'savedIn': 'محفوظ في {place}',
  'browserHint': 'ابحث أو اكتب عنوان',
  'browserDownload': 'نزّل الفيديو ده',
  'browserNoVideo': 'افتح صفحة فيديو وبعدين اضغط تنزيل',
  'browserLoginWall':
      'الصفحة دي محتاجة تسجيل دخول. لقطتي مش بيستخرج كوكيز ولا بيعدّي جدران الدخول — روابط عامة بس.',
  'shortcuts': 'اختصارات',
  'settingsLanguage': 'اللغة',
  'langAuto': 'تلقائي (الجهاز)',
  'langArabic': 'العربية',
  'langEnglish': 'English',
  'settingsTheme': 'المظهر',
  'themeAuto': 'تلقائي',
  'themeLight': 'فاتح',
  'themeDark': 'داكن',
  'settingsSave': 'الحفظ في',
  'saveDownloads': 'Downloads/Laqtati',
  'saveCustom': 'مجلد مختار',
  'chooseFolder': 'اختار مجلد…',
  'settingsQuality': 'الجودة الافتراضية',
  'qualityBest': 'أعلى جودة',
  'settingsWifiOnly': 'التنزيل على الواي فاي بس',
  'settingsConcurrent': 'تنزيلات في نفس الوقت',
  'settingsEngine': 'محرك التنزيل',
  'engineVersion': 'yt-dlp {version}',
  'engineUnknown': 'yt-dlp (النسخة هتظهر بعد أول استخدام)',
  'engineUpdate': 'تحديث المحرك',
  'engineUpdating': 'بيتحدّث…',
  'engineUpdated': 'المحرك محدّث ({version})',
  'engineUpdateFailed': 'التحديث فشل — اتأكد من النت وحاول تاني',
  'about': 'عن التطبيق وحدوده',
  'aboutBody':
      'لقطتي بينزّل الفيديوهات العامة لاستخدامك الشخصي بمحرك yt-dlp '
      'مفتوح المصدر وFFmpeg، كله على الموبايل ده. مفيش حساب ولا '
      'إعلانات ولا حاجة بتترفع.\n\n'
      'الحدود: المحتوى الخاص أو المدفوع أو اللي ورا تسجيل دخول أو '
      'المحمي بـDRM مش بنعدّيه. المواقع بتتغير كتير؛ لو موقع وقف، '
      'حدّث المحرك من الإعدادات. احترم حقوق أصحاب الفيديوهات وشروط كل موقع.',
  'licences': 'تراخيص المصادر المفتوحة',
  'licencesBody':
      'yt-dlp — Unlicense.\n'
      'youtubedl-android وFFmpeg — GPL-3.0. ولأن لقطتي بيوزّعهم، '
      'التطبيق كله عند التوزيع بيكون تحت GPL-3.0 ومصدره لازم يكون '
      'متاح للي يستلمه.\n'
      'Flutter وRiverpod وwebview_flutter وvideo_player وpath_provider '
      '— BSD-3-Clause.',
  'errInvalidUrl': 'ده مش رابط صحيح. الصق رابط الفيديو كامل.',
  'errUnsupportedSite':
      'الموقع ده المحرك مش بيدعمه لسه. جرّب رابط تاني أو حدّث المحرك.',
  'errPrivateOrLogin':
      'الفيديو ده خاص أو محتاج تسجيل دخول. لقطتي بينزّل الفيديوهات العامة بس.',
  'errAgeGated': 'الفيديو ده مقيد بالعمر ومحتاج حساب مسجل دخول.',
  'errRegionLocked': 'الفيديو ده محجوب في منطقتك.',
  'errExpiredLink': 'الرابط ده منتهي أو الفيديو اتشال.',
  'errOffline': 'مفيش نت. اتأكد من الاتصال وحاول تاني.',
  'errLowStorage': 'مفيش مساحة فاضية كفاية على الموبايل.',
  'errPermissionDenied': 'الإذن اترفض. اسمح بيه وحاول تاني.',
  'errEngineOutdated':
      'الموقع اتغيّر أو بيحجب المحرك. حدّث المحرك من الإعدادات وحاول تاني.',
  'errUnknown': 'حصلت مشكلة. حاول تاني أو حدّث المحرك.',
  'errCancelled': 'اتلغى.',
  'recoveryRetry': 'إعادة المحاولة',
  'recoveryUpdateEngine': 'تحديث المحرك',
  'recoveryOpenSettings': 'فتح الإعدادات',
  'notifDownloading': 'بينزّل {count} فيديو',
  'playerError': 'الملف ده مش بيشتغل جوه التطبيق. جرّب تشاركه لمشغّل تاني.',
  'sizeUnknown': 'الحجم غير معروف',
};
