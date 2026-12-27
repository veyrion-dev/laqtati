/// App shell: locale/theme from settings, floating glass bottom bar
/// with a sliding spring indicator over the five destinations.
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'browser.dart';
import 'controller.dart';
import 'models.dart';
import 'screens.dart';
import 'theme.dart';

class LaqtatiApp extends ConsumerWidget {
  const LaqtatiApp({super.key, this.browserWebViewBuilder});

  /// Screenshot seam forwarded to the browser tab.
  final Widget Function(BuildContext context)? browserWebViewBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(controllerProvider);
    final settings = controller.settings;
    final locale = switch (settings.languageMode) {
      LanguageMode.auto => null,
      LanguageMode.arabic => const Locale('ar'),
      LanguageMode.english => const Locale('en'),
    };
    final themeMode = switch (settings.themeChoice) {
      ThemeChoice.auto => ThemeMode.system,
      ThemeChoice.light => ThemeMode.light,
      ThemeChoice.dark => ThemeMode.dark,
    };
    return MaterialApp(
      title: 'لقطتي',
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: laqtatiTheme(Brightness.light),
      darkTheme: laqtatiTheme(Brightness.dark),
      themeMode: themeMode,
      home: _Shell(browserWebViewBuilder: browserWebViewBuilder),
    );
  }
}

class _Shell extends ConsumerWidget {
  const _Shell({this.browserWebViewBuilder});

  final Widget Function(BuildContext context)? browserWebViewBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(controllerProvider);
    final s = stringsOf(context);
    final index = controller.tabIndex.clamp(0, 4);
    final pages = [
      const HomeScreen(),
      BrowserScreen(webViewBuilder: browserWebViewBuilder),
      const DownloadsScreen(),
      const LibraryScreen(),
      const SettingsScreen(),
    ];
    final tabs = <(IconData, String)>[
      (Icons.home_rounded, s.t('tabHome')),
      (Icons.public_rounded, s.t('tabBrowser')),
      (Icons.download_rounded, s.t('tabDownloads')),
      (Icons.video_library_rounded, s.t('tabLibrary')),
      (Icons.settings_rounded, s.t('tabSettings')),
    ];
    final activeDownloads = controller.jobs.where((j) => j.isActive).length;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: IndexedStack(index: index, children: pages),
            ),
            PositionedDirectional(
              start: 14,
              end: 14,
              bottom: 16,
              child: GlassBar(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final itemWidth = constraints.maxWidth / tabs.length;
                      final rtl =
                          Directionality.of(context) == TextDirection.rtl;
                      return Stack(
                        children: [
                          AnimatedPositionedDirectional(
                            duration: const Duration(milliseconds: 420),
                            curve: Curves.easeOutBack,
                            start: itemWidth * index,
                            top: 0,
                            bottom: 0,
                            width: itemWidth,
                            child: Container(
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(22),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              for (var i = 0; i < tabs.length; i++)
                                SizedBox(
                                  width: itemWidth,
                                  child: PressScale(
                                    semanticLabel: tabs[i].$2,
                                    onTap: () => controller.setTab(i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              Icon(
                                                tabs[i].$1,
                                                size: 24,
                                                color: i == index
                                                    ? accentDeep
                                                    : Theme.of(context)
                                                          .textTheme
                                                          .bodySmall
                                                          ?.color,
                                              ),
                                              if (i == 2 && activeDownloads > 0)
                                                PositionedDirectional(
                                                  end: rtl ? null : -10,
                                                  start: rtl ? -10 : null,
                                                  top: -6,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 5,
                                                          vertical: 1,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: accent,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            999,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '$activeDownloads',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              tabs[i].$2,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: i == index
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: i == index
                                                    ? accentDeep
                                                    : Theme.of(context)
                                                          .textTheme
                                                          .bodySmall
                                                          ?.color,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
