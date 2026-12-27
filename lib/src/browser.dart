/// Built-in browser (Ahmed's approved extra): shortcuts, address/search
/// bar, back/forward/reload, loading progress, and a prominent download
/// button that probes the current page URL through the same flow as a
/// pasted link. Cookies stay inside the WebView — never extracted.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'controller.dart';
import 'core.dart';
import 'screens.dart' show stringsOf;
import 'theme.dart';

const browserShortcuts = <(String, String, IconData)>[
  ('YouTube', 'https://www.youtube.com', Icons.play_circle_fill_rounded),
  ('Facebook', 'https://www.facebook.com', Icons.facebook_rounded),
  ('Instagram', 'https://www.instagram.com', Icons.camera_alt_rounded),
  ('TikTok', 'https://www.tiktok.com', Icons.music_note_rounded),
  ('X', 'https://x.com', Icons.alternate_email_rounded),
  ('Vimeo', 'https://vimeo.com', Icons.movie_rounded),
];

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key, this.webViewBuilder});

  /// Test/screenshot seam: replaces the platform WebView with a plain
  /// widget. Null in the real app.
  final Widget Function(BuildContext context)? webViewBuilder;

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  WebViewController? _web;
  final _address = TextEditingController();
  String _currentUrl = '';
  int _progress = 0;
  bool _canBack = false;
  bool _canForward = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (widget.webViewBuilder == null) {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (p) => setState(() => _progress = p),
            onPageStarted: (url) => _onUrl(url),
            onPageFinished: (url) async {
              _onUrl(url);
              final back = await _web?.canGoBack() ?? false;
              final forward = await _web?.canGoForward() ?? false;
              if (mounted) {
                setState(() {
                  _canBack = back;
                  _canForward = forward;
                  _progress = 100;
                });
              }
            },
            onUrlChange: (change) {
              if (change.url != null) _onUrl(change.url!);
            },
          ),
        );
    }
  }

  void _onUrl(String url) {
    if (!mounted) return;
    setState(() {
      _currentUrl = url;
      _started = true;
      if (_address.text != url) _address.text = url;
    });
  }

  void _go(String input) {
    final url = browserInputToUrl(input);
    _web?.loadRequest(Uri.parse(url));
    setState(() {
      _currentUrl = url;
      _started = true;
    });
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isVideo = _currentUrl.isNotEmpty && looksLikeVideoPage(_currentUrl);
    final loginWall = _currentUrl.isNotEmpty && looksLikeLoginPage(_currentUrl);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: GlassBar(
            radius: 24,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: [
                  _navButton(
                    Icons.arrow_back_ios_new_rounded,
                    _canBack,
                    () => _web?.goBack(),
                  ),
                  _navButton(
                    Icons.arrow_forward_ios_rounded,
                    _canForward,
                    () => _web?.goForward(),
                  ),
                  _navButton(
                    Icons.refresh_rounded,
                    _started,
                    () => _web?.reload(),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _address,
                      keyboardType: TextInputType.url,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.go,
                      decoration: InputDecoration(
                        hintText: s.t('browserHint'),
                        isDense: true,
                        filled: true,
                        fillColor: dark
                            ? Colors.black.withValues(alpha: 0.25)
                            : Colors.white.withValues(alpha: 0.65),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: _go,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_progress > 0 && _progress < 100)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: _progress / 100,
                minHeight: 4,
                backgroundColor: accent.withValues(alpha: 0.15),
                valueColor: const AlwaysStoppedAnimation(accent),
              ),
            ),
          ),
        if (loginWall)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded, color: accentDeep),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.t('browserLoginWall'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: !_started
              ? _Shortcuts(onOpen: _go)
              : widget.webViewBuilder?.call(context) ??
                    WebViewWidget(controller: _web!),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 104),
          child: Column(
            children: [
              PrimaryButton(
                label: s.t('browserDownload'),
                icon: Icons.download_rounded,
                enabled: isVideo && !loginWall,
                onTap: () => controller.handleSharedText(_currentUrl),
              ),
              if (!isVideo && _started) ...[
                const SizedBox(height: 6),
                Text(
                  s.t('browserNoVideo'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _navButton(IconData icon, bool enabled, VoidCallback onTap) {
    return PressScale(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? accentDeep : Colors.grey.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.onOpen});

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return ListView(
      physics: bouncingScroll,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
      children: [
        Text(s.t('shortcuts'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          children: [
            for (var i = 0; i < browserShortcuts.length; i++)
              StaggerIn(
                index: i,
                child: PressScale(
                  semanticLabel: browserShortcuts[i].$1,
                  onTap: () => onOpen(browserShortcuts[i].$2),
                  child: AppCard(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(browserShortcuts[i].$3, size: 34, color: accent),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            browserShortcuts[i].$1,
                            maxLines: 1,
                            style: Theme.of(context).textTheme.titleMedium,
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
  }
}
