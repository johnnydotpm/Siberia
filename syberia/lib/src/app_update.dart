import 'dart:ffi' show Abi;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where downloading a release to install it has got to.
enum UpdateStage { idle, downloading, failed }

/// A release's Android APK, as GitHub lists it.
@immutable
class UpdateApk {
  const UpdateApk({
    required this.name,
    required this.url,
    required this.size,
    this.sha256,
  });

  final String name;
  final String url;

  /// Its size in bytes.
  final int size;

  /// Its SHA-256 in lowercase hex, when GitHub gives one.
  final String? sha256;
}

/// Where every file of a release of the app is downloaded from.
const updateDownloads =
    'https://github.com/johnnydotpm/Siberia/releases/download/';

/// The APK in a release's [assets] for this phone: the smaller one for
/// 64-bit ARM when [arm64] and the release has it, else the universal one.
/// Only an APK of this app's releases on GitHub counts.
UpdateApk? pickUpdateApk(Object? assets, {required bool arm64}) {
  if (assets is! List) return null;
  UpdateApk? find(String suffix) {
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = asset['name'];
      final url = asset['browser_download_url'];
      final size = asset['size'];
      if (name is! String || url is! String || size is! int || size <= 0) {
        continue;
      }
      if (!name.startsWith('SiberiaGB-') ||
          !name.endsWith(suffix) ||
          name.contains('/') ||
          !url.startsWith(updateDownloads)) {
        continue;
      }
      final digest = asset['digest'];
      final sha256 =
          digest is String &&
              RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)
          ? digest.substring(7).toLowerCase()
          : null;
      return UpdateApk(name: name, url: url, size: size, sha256: sha256);
    }
    return null;
  }

  return (arm64 ? find('-Android-arm64.apk') : null) ?? find('-Android.apk');
}

/// Installs a downloaded release over the app. Only the Android app can:
/// an iPhone installs from its stores, and the Preview app is an app of its
/// own, which a release would not update.
abstract final class AppUpdater {
  static const _channel = MethodChannel('app.syberia.client/update');

  /// Whether this app can install a release itself; tests answer for it.
  @visibleForTesting
  static Future<bool> Function() supportedCheck = _supported;

  /// Opens the system installer on an APK; tests answer for it.
  @visibleForTesting
  static Future<bool> Function(String path) installer = _install;

  static Future<bool> supported() => supportedCheck();

  /// Gives false when the installer could not be opened.
  static Future<bool> install(String path) => installer(path);

  /// Whether the app runs as 64-bit ARM, which the smaller APK is built for.
  static bool get arm64 => Abi.current() == Abi.androidArm64;

  static Future<bool> _supported() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('supported') ?? false;
    } on Object {
      return false;
    }
  }

  static Future<bool> _install(String path) async {
    try {
      return await _channel.invokeMethod<bool>('install', {'path': path}) ??
          false;
    } on Object {
      return false;
    }
  }
}
