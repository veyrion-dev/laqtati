/// Android platform bridges (Kotlin side: PlatformBridge.kt):
/// network kind, MediaStore/SAF publishing, folder picker, sharing,
/// foreground-service notification, share-intent intake.
library;

import 'package:flutter/services.dart';

enum NetworkKind { wifi, mobile, other, none }

class PublishedFile {
  const PublishedFile({required this.contentUri, required this.locationLabel});
  final String contentUri;
  final String locationLabel;
}

abstract class PlatformBridge {
  Future<NetworkKind> networkKind();

  /// Copies [path] into Downloads/Laqtati (MediaStore, API 29+) or the
  /// user-picked SAF folder. Returns null when publishing is impossible
  /// (caller keeps the app-private file and labels it honestly).
  Future<PublishedFile?> publishFile({
    required String path,
    required String fileName,
    required String mimeType,
    required bool customFolder,
    String? customFolderUri,
  });

  Future<({String uri, String name})?> pickFolder();
  Future<bool> share({
    String? contentUri,
    String? path,
    required String mimeType,
    required String title,
  });
  Future<bool> deleteUri(String contentUri);
  Future<bool> openDownloads();
  Future<String?> initialSharedText();
  Stream<String> get sharedTexts;

  /// Foreground service keeping downloads alive in the background with
  /// a progress notification. [count] 0 stops it.
  Future<void> foregroundDownloads({
    required int count,
    required String title,
    required int percent,
  });

  Future<int?> freeSpaceBytes(String path);
  Future<void> requestNotificationPermission();
}

class ChannelPlatformBridge implements PlatformBridge {
  ChannelPlatformBridge({MethodChannel? channel, EventChannel? shareChannel})
    : _channel = channel ?? const MethodChannel('dev.ahmed.laqtati/platform'),
      _shareChannel =
          shareChannel ?? const EventChannel('dev.ahmed.laqtati/share');

  final MethodChannel _channel;
  final EventChannel _shareChannel;

  @override
  Future<NetworkKind> networkKind() async {
    try {
      final value = await _channel.invokeMethod<String>('networkKind');
      return switch (value) {
        'wifi' => NetworkKind.wifi,
        'mobile' => NetworkKind.mobile,
        'other' => NetworkKind.other,
        _ => NetworkKind.none,
      };
    } catch (_) {
      return NetworkKind.other;
    }
  }

  @override
  Future<PublishedFile?> publishFile({
    required String path,
    required String fileName,
    required String mimeType,
    required bool customFolder,
    String? customFolderUri,
  }) async {
    try {
      final result = await _channel
          .invokeMapMethod<String, Object?>('publishFile', {
            'path': path,
            'fileName': fileName,
            'mimeType': mimeType,
            'customFolder': customFolder,
            'customFolderUri': customFolderUri,
          });
      final uri = result?['contentUri'] as String?;
      if (uri == null) return null;
      return PublishedFile(
        contentUri: uri,
        locationLabel:
            result?['locationLabel'] as String? ?? 'Downloads/Laqtati',
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({String uri, String name})?> pickFolder() async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'pickFolder',
      );
      final uri = result?['uri'] as String?;
      if (uri == null) return null;
      return (uri: uri, name: result?['name'] as String? ?? 'Folder');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> share({
    String? contentUri,
    String? path,
    required String mimeType,
    required String title,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('share', {
            'contentUri': contentUri,
            'path': path,
            'mimeType': mimeType,
            'title': title,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> deleteUri(String contentUri) async {
    try {
      return await _channel.invokeMethod<bool>('deleteUri', {
            'contentUri': contentUri,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openDownloads() async {
    try {
      return await _channel.invokeMethod<bool>('openDownloads') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> initialSharedText() async {
    try {
      return await _channel.invokeMethod<String>('initialSharedText');
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<String> get sharedTexts => _shareChannel
      .receiveBroadcastStream()
      .where((e) => e is String)
      .cast<String>();

  @override
  Future<void> foregroundDownloads({
    required int count,
    required String title,
    required int percent,
  }) async {
    try {
      await _channel.invokeMethod<void>('foregroundDownloads', {
        'count': count,
        'title': title,
        'percent': percent,
      });
    } catch (_) {
      // Notification is best-effort; downloads continue in-process.
    }
  }

  @override
  Future<int?> freeSpaceBytes(String path) async {
    try {
      return await _channel.invokeMethod<int>('freeSpaceBytes', {'path': path});
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> requestNotificationPermission() async {
    try {
      await _channel.invokeMethod<void>('requestNotificationPermission');
    } catch (_) {}
  }
}

String mimeTypeFor(String ext, {required bool audioOnly}) {
  return switch (ext.toLowerCase()) {
    'mp4' || 'm4v' => 'video/mp4',
    'webm' => 'video/webm',
    'mkv' => 'video/x-matroska',
    'mov' => 'video/quicktime',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'opus' => 'audio/opus',
    'ogg' => audioOnly ? 'audio/ogg' : 'video/ogg',
    'wav' => 'audio/wav',
    _ => audioOnly ? 'audio/*' : 'video/*',
  };
}
