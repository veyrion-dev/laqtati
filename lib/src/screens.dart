/// Home, Downloads, Library, Settings and the in-app player.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'controller.dart';
import 'core.dart';
import 'l10n.dart';
import 'models.dart';
import 'platform.dart';
import 'theme.dart';

Strings stringsOf(BuildContext context) =>
    Strings(Localizations.localeOf(context).languageCode == 'ar');

class Thumb extends StatelessWidget {
  const Thumb({
    super.key,
    required this.url,
    this.width = 104,
    this.audio = false,
  });

  final String? url;
  final double width;
  final bool audio;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final placeholder = Container(
      width: width,
      height: width * 9 / 16,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF33291F) : const Color(0xFFF1E4CF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        audio ? Icons.music_note_rounded : Icons.play_circle_fill_rounded,
        color: accent,
        size: 30,
      ),
    );
    if (url == null || url!.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url!,
        width: width,
        height: width * 9 / 16,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : placeholder,
      ),
    );
  }
}

String errorText(Strings s, ErrorKind kind) => switch (kind) {
  ErrorKind.invalidUrl => s.t('errInvalidUrl'),
  ErrorKind.unsupportedSite => s.t('errUnsupportedSite'),
  ErrorKind.privateOrLogin => s.t('errPrivateOrLogin'),
  ErrorKind.ageGated => s.t('errAgeGated'),
  ErrorKind.regionLocked => s.t('errRegionLocked'),
  ErrorKind.expiredLink => s.t('errExpiredLink'),
  ErrorKind.offline => s.t('errOffline'),
  ErrorKind.lowStorage => s.t('errLowStorage'),
  ErrorKind.permissionDenied => s.t('errPermissionDenied'),
  ErrorKind.engineOutdated => s.t('errEngineOutdated'),
  ErrorKind.cancelled => s.t('errCancelled'),
  ErrorKind.unknown => s.t('errUnknown'),
};

class ErrorCard extends ConsumerWidget {
  const ErrorCard({super.key, required this.kind, this.onRetry});

  final ErrorKind kind;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    final engineFixable =
        kind == ErrorKind.engineOutdated ||
        kind == ErrorKind.unsupportedSite ||
        kind == ErrorKind.unknown;
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: accentDeep, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  errorText(s, kind),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    if (onRetry != null)
                      _chipButton(s.t('recoveryRetry'), onRetry!),
                    if (engineFixable)
                      _chipButton(s.t('recoveryUpdateEngine'), () {
                        controller.setTab(4);
                      }),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipButton(String label, VoidCallback onTap) => PressScale(
    onTap: onTap,
    semanticLabel: label,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(color: accentDeep, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

// ---------------------------------------------------------------- Home

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _input = TextEditingController();
  FormatChoice? _selected;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    final result = controller.probeResult;
    if (result != null &&
        (_selected == null ||
            !result.choices.any((c) => c.id == _selected!.id))) {
      _selected = pickDefaultChoice(
        result.choices,
        controller.settings.defaultQuality,
      );
    }
    return ListView(
      physics: bouncingScroll,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
      children: [
        Row(
          children: [
            const _LogoMark(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('appName'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Text(
                    s.t('tagline'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AppCard(
          child: Column(
            children: [
              TextField(
                controller: _input,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  hintText: s.t('pasteHint'),
                  prefixIcon: const Icon(Icons.link_rounded),
                  filled: true,
                  fillColor: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF2C241B)
                      : const Color(0xFFFBF6EC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (v) => controller.probe(v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: PressScale(
                      semanticLabel: s.t('paste'),
                      onTap: () async {
                        final data = await Clipboard.getData(
                          Clipboard.kTextPlain,
                        );
                        final url = extractUrl(data?.text ?? '');
                        if (!context.mounted) return;
                        if (url == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(s.t('clipboardEmpty'))),
                          );
                          return;
                        }
                        _input.text = url;
                        await controller.probe(url);
                      },
                      child: Container(
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: teal.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.content_paste_rounded,
                              color: teal,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              s.t('paste'),
                              style: const TextStyle(
                                color: teal,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PrimaryButton(
                      label: controller.probing ? s.t('probing') : s.t('probe'),
                      icon: Icons.search_rounded,
                      enabled: !controller.probing,
                      onTap: () => controller.probe(_input.text),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (controller.probing) ...[
          const SizedBox(height: 16),
          const _ProbingCard(),
        ],
        if (controller.probeError != null) ...[
          const SizedBox(height: 16),
          ErrorCard(
            kind: controller.probeError!,
            onRetry: () => controller.probe(_input.text),
          ),
        ],
        if (result != null) ...[
          const SizedBox(height: 16),
          StaggerIn(
            index: 0,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Thumb(url: result.thumbnailUrl, width: 118),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              result.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              [
                                if (result.platform != null) result.platform!,
                                if (result.uploader != null) result.uploader!,
                                formatDuration(result.durationSeconds),
                              ].join(' • '),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.t('chooseQuality'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final choice in result.choices)
                        _ChoiceChip(
                          choice: choice,
                          selected: _selected?.id == choice.id,
                          audioLabel: s.t('audioOnly'),
                          onTap: () => setState(() => _selected = choice),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PrimaryButton(
                    label: s.t('download'),
                    icon: Icons.download_rounded,
                    onTap: _selected == null
                        ? null
                        : () {
                            controller.enqueue(_selected!);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.t('addedToQueue'))),
                            );
                            controller.setTab(2);
                          },
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                s.t('history'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (controller.history.isNotEmpty)
              PressScale(
                semanticLabel: s.t('clearHistory'),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      content: Text(s.t('clearHistoryConfirm')),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(s.t('cancel')),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(s.t('clear')),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) await controller.clearHistory();
                },
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    s.t('clearHistory'),
                    style: const TextStyle(
                      color: accentDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (controller.history.isEmpty)
          AppCard(
            child: Text(
              s.t('historyEmpty'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          )
        else
          for (var i = 0; i < controller.history.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: StaggerIn(
                index: i,
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: PressScale(
                    onTap: () {
                      _input.text = controller.history[i].url;
                      controller.probe(controller.history[i].url);
                    },
                    child: Row(
                      children: [
                        Thumb(
                          url: controller.history[i].thumbnailUrl,
                          width: 76,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                controller.history[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (controller.history[i].platform != null)
                                Text(
                                  controller.history[i].platform!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        if (controller.history[i].downloaded)
                          const Icon(Icons.check_circle_rounded, color: teal),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _LogoMark extends StatelessWidget {
  const _LogoMark();

  @override
  Widget build(BuildContext context) {
    // Miniature of the launcher icon: magnet hook catching a play
    // triangle over a tray.
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(16),
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final coral = Paint()..color = accent;
    final cream = Paint()..color = sand;
    // Magnet hook: U shape.
    final hook = Path()
      ..moveTo(w * 0.30, h * 0.16)
      ..lineTo(w * 0.30, h * 0.44)
      ..quadraticBezierTo(w * 0.30, h * 0.60, w * 0.46, h * 0.60)
      ..quadraticBezierTo(w * 0.62, h * 0.60, w * 0.62, h * 0.44)
      ..lineTo(w * 0.62, h * 0.16)
      ..lineTo(w * 0.50, h * 0.16)
      ..lineTo(w * 0.50, h * 0.42)
      ..quadraticBezierTo(w * 0.50, h * 0.48, w * 0.46, h * 0.48)
      ..quadraticBezierTo(w * 0.42, h * 0.48, w * 0.42, h * 0.42)
      ..lineTo(w * 0.42, h * 0.16)
      ..close();
    canvas.drawPath(hook, coral);
    // Play triangle being caught.
    final play = Path()
      ..moveTo(w * 0.40, h * 0.62)
      ..lineTo(w * 0.40, h * 0.78)
      ..lineTo(w * 0.55, h * 0.70)
      ..close();
    canvas.drawPath(play, cream);
    // Tray.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.82, w * 0.56, h * 0.07),
        const Radius.circular(4),
      ),
      cream,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ProbingCard extends StatelessWidget {
  const _ProbingCard();

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return AppCard(
      child: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.6, color: accent),
          ),
          const SizedBox(width: 14),
          Text(s.t('probing'), style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.choice,
    required this.selected,
    required this.audioLabel,
    required this.onTap,
  });

  final FormatChoice choice;
  final bool selected;
  final String audioLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PressScale(
      onTap: onTap,
      semanticLabel: choice.label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent
              : (dark ? const Color(0xFF2C241B) : const Color(0xFFFBF3E2)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? accent : const Color(0xFFE4D3B2),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (choice.audioOnly) ...[
                  Icon(
                    Icons.music_note_rounded,
                    size: 16,
                    color: selected ? Colors.white : teal,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  choice.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? Colors.white
                        : (dark ? Colors.white : ink),
                  ),
                ),
              ],
            ),
            Text(
              choice.audioOnly
                  ? '$audioLabel • ${formatBytes(choice.estimatedBytes)}'
                  : '${choice.ext.toUpperCase()} • ${formatBytes(choice.estimatedBytes)}',
              style: TextStyle(
                fontSize: 11.5,
                color: selected
                    ? Colors.white.withValues(alpha: 0.85)
                    : Theme.of(context).textTheme.bodySmall?.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Downloads

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    return ListView(
      physics: bouncingScroll,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
      children: [
        Text(
          s.t('tabDownloads'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        if (controller.jobs.isEmpty)
          AppCard(
            child: Column(
              children: [
                const Icon(Icons.download_rounded, size: 40, color: accent),
                const SizedBox(height: 10),
                Text(
                  s.t('downloadsEmpty'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  s.t('downloadsEmptyHint'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < controller.jobs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StaggerIn(
                index: i,
                child: _JobCard(job: controller.jobs[i]),
              ),
            ),
      ],
    );
  }
}

class _JobCard extends ConsumerWidget {
  const _JobCard({required this.job});

  final DownloadJob job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    final stateLabel = switch (job.state) {
      JobState.queued => s.t('stateQueued'),
      JobState.running => s.t('stateRunning'),
      JobState.paused => s.t('statePaused'),
      JobState.completed => s.t('stateCompleted'),
      JobState.failed => s.t('stateFailed'),
      JobState.cancelled => s.t('stateCancelled'),
      JobState.waitingWifi => s.t('stateWaitingWifi'),
    };
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Thumb(
                url: job.thumbnailUrl,
                width: 88,
                audio: job.choice.audioOnly,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${job.choice.label} • $stateLabel',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (job.state == JobState.running ||
                        job.state == JobState.paused)
                      Text(
                        '${(job.progress * 100).round()}% • '
                        '${formatSpeed(job.speedBytesPerSecond)} • '
                        'ETA ${formatEta(job.etaSeconds)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (job.isActive || job.state == JobState.paused) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: job.progress.clamp(0, 1)),
                duration: const Duration(milliseconds: 350),
                builder: (_, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  backgroundColor: accent.withValues(alpha: 0.15),
                  valueColor: const AlwaysStoppedAnimation(accent),
                ),
              ),
            ),
          ],
          if (job.state == JobState.failed && job.errorKind != null) ...[
            const SizedBox(height: 10),
            Text(
              errorText(s, job.errorKind!),
              style: const TextStyle(color: accentDeep, fontSize: 13),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              if (job.state == JobState.running || job.state == JobState.queued)
                _action(
                  Icons.pause_rounded,
                  s.t('pause'),
                  () => controller.pauseJob(job),
                ),
              if (job.state == JobState.paused)
                _action(
                  Icons.play_arrow_rounded,
                  s.t('resume'),
                  () => controller.resumeJob(job),
                ),
              if (job.state == JobState.failed ||
                  job.state == JobState.cancelled)
                _action(
                  Icons.refresh_rounded,
                  s.t('retry'),
                  () => controller.resumeJob(job),
                ),
              if (job.isActive || job.state == JobState.paused)
                _action(
                  Icons.close_rounded,
                  s.t('cancel'),
                  () => controller.cancelJob(job),
                ),
              _action(
                Icons.delete_outline_rounded,
                s.t('remove'),
                () => controller.removeJob(job),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) {
    return PressScale(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: teal.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: teal),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(color: teal, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Library

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    return ListView(
      physics: bouncingScroll,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
      children: [
        Text(
          s.t('tabLibrary'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        if (controller.library.isEmpty)
          AppCard(
            child: Column(
              children: [
                const Icon(
                  Icons.video_library_rounded,
                  size: 40,
                  color: accent,
                ),
                const SizedBox(height: 10),
                Text(
                  s.t('libraryEmpty'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  s.t('libraryEmptyHint'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < controller.library.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StaggerIn(
                index: i,
                child: _LibraryCard(item: controller.library[i]),
              ),
            ),
      ],
    );
  }
}

class _LibraryCard extends ConsumerWidget {
  const _LibraryCard({required this.item});

  final LibraryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Thumb(url: item.thumbnailUrl, width: 96, audio: item.audioOnly),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatBytes(item.sizeBytes)}'
                      '${item.platform != null ? ' • ${item.platform}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (item.locationLabel != null)
                      Text(
                        s.f('savedIn', {'place': item.locationLabel}),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              _action(Icons.play_arrow_rounded, s.t('play'), () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => PlayerScreen(item: item)),
                );
              }),
              _action(Icons.share_rounded, s.t('share'), () {
                controller.platform.share(
                  contentUri: item.contentUri,
                  path: item.localPath,
                  mimeType: mimeTypeFor(
                    item.fileName.split('.').last,
                    audioOnly: item.audioOnly,
                  ),
                  title: item.title,
                );
              }),
              _action(Icons.folder_open_rounded, s.t('openLocation'), () {
                controller.platform.openDownloads();
              }),
              _action(Icons.delete_outline_rounded, s.t('delete'), () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    content: Text(s.f('deleteConfirm', {'title': item.title})),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(s.t('cancel')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(s.t('delete')),
                      ),
                    ],
                  ),
                );
                if (ok == true) await controller.deleteLibraryItem(item);
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) {
    return PressScale(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: accentDeep),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: accentDeep,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- Player

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.item});

  final LibraryItem item;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _video;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    final controller = item.localPath != null
        ? VideoPlayerController.file(File(item.localPath!))
        : item.contentUri != null
        ? VideoPlayerController.contentUri(Uri.parse(item.contentUri!))
        : null;
    if (controller == null) {
      _failed = true;
      return;
    }
    _video = controller;
    controller
        .initialize()
        .then((_) {
          if (!mounted) return;
          setState(() {});
          controller.play();
        })
        .catchError((_) {
          if (mounted) setState(() => _failed = true);
        });
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final video = _video;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Center(
        child: _failed || video == null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  s.t('playerError'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              )
            : !video.value.isInitialized
            ? const CircularProgressIndicator(color: accent)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: video.value.aspectRatio == 0
                        ? 16 / 9
                        : video.value.aspectRatio,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        VideoPlayer(video),
                        PressScale(
                          semanticLabel: s.t('play'),
                          onTap: () => setState(() {
                            video.value.isPlaying
                                ? video.pause()
                                : video.play();
                          }),
                          child: Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              video.value.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 38,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: VideoProgressIndicator(
                      video,
                      allowScrubbing: true,
                      colors: const VideoProgressColors(
                        playedColor: accent,
                        bufferedColor: Colors.white24,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ------------------------------------------------------------- Settings

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(controllerProvider).refreshEngineVersion();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final controller = ref.watch(controllerProvider);
    final settings = controller.settings;
    return ListView(
      physics: bouncingScroll,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
      children: [
        Text(
          s.t('tabSettings'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        _section(s.t('settingsLanguage'), [
          _segmented<LanguageMode>(
            values: LanguageMode.values,
            selected: settings.languageMode,
            label: (v) => switch (v) {
              LanguageMode.auto => s.t('langAuto'),
              LanguageMode.arabic => s.t('langArabic'),
              LanguageMode.english => s.t('langEnglish'),
            },
            onChanged: (v) =>
                controller.updateSettings((st) => st.languageMode = v),
          ),
        ]),
        _section(s.t('settingsTheme'), [
          _segmented<ThemeChoice>(
            values: ThemeChoice.values,
            selected: settings.themeChoice,
            label: (v) => switch (v) {
              ThemeChoice.auto => s.t('themeAuto'),
              ThemeChoice.light => s.t('themeLight'),
              ThemeChoice.dark => s.t('themeDark'),
            },
            onChanged: (v) =>
                controller.updateSettings((st) => st.themeChoice = v),
          ),
        ]),
        _section(s.t('settingsSave'), [
          _radioRow(
            title: s.t('saveDownloads'),
            selected: settings.saveTarget == SaveTarget.downloads,
            onTap: () => controller.updateSettings(
              (st) => st.saveTarget = SaveTarget.downloads,
            ),
          ),
          _radioRow(
            title: settings.customFolderName == null
                ? s.t('saveCustom')
                : '${s.t('saveCustom')}: ${settings.customFolderName}',
            selected: settings.saveTarget == SaveTarget.customFolder,
            onTap: () async {
              final picked = await controller.platform.pickFolder();
              if (picked == null) return;
              await controller.updateSettings((st) {
                st.saveTarget = SaveTarget.customFolder;
                st.customFolderUri = picked.uri;
                st.customFolderName = picked.name;
              });
            },
          ),
        ]),
        _section(s.t('settingsQuality'), [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in const [0, 1080, 720, 480, 360])
                _qualityChip(
                  q == 0 ? s.t('qualityBest') : '${q}p',
                  settings.defaultQuality == q,
                  () =>
                      controller.updateSettings((st) => st.defaultQuality = q),
                ),
            ],
          ),
        ]),
        _section('', [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.t('settingsWifiOnly'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Switch(
                value: settings.wifiOnly,
                activeThumbColor: accent,
                onChanged: (v) =>
                    controller.updateSettings((st) => st.wifiOnly = v),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.t('settingsConcurrent'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final n in const [1, 2, 3, 4])
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: _qualityChip(
                    '$n',
                    settings.maxConcurrent == n,
                    () =>
                        controller.updateSettings((st) => st.maxConcurrent = n),
                  ),
                ),
            ],
          ),
        ]),
        _section(s.t('settingsEngine'), [
          Text(
            controller.engineVersion == null
                ? s.t('engineUnknown')
                : s.f('engineVersion', {'version': controller.engineVersion}),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: controller.engineUpdating
                ? s.t('engineUpdating')
                : s.t('engineUpdate'),
            icon: Icons.system_update_rounded,
            enabled: !controller.engineUpdating,
            onTap: () => controller.updateEngine(
              (v) => s.f('engineUpdated', {'version': v ?? '—'}),
              s.t('engineUpdateFailed'),
            ),
          ),
          if (controller.engineUpdateMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              controller.engineUpdateMessage!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ]),
        _section(s.t('about'), [
          Text(s.t('aboutBody'), style: Theme.of(context).textTheme.bodyMedium),
        ]),
        _section(s.t('licences'), [
          Text(
            s.t('licencesBody'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ]),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty) ...[
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _segmented<T>({
    required List<T> values,
    required T selected,
    required String Function(T) label,
    required ValueChanged<T> onChanged,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in values)
          _qualityChip(label(v), v == selected, () => onChanged(v)),
      ],
    );
  }

  Widget _qualityChip(String label, bool selected, VoidCallback onTap) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PressScale(
      onTap: onTap,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent
              : (dark ? const Color(0xFF2C241B) : const Color(0xFFFBF3E2)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : (dark ? Colors.white : ink),
          ),
        ),
      ),
    );
  }

  Widget _radioRow({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return PressScale(
      onTap: onTap,
      semanticLabel: title,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? accent : Colors.grey,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}
