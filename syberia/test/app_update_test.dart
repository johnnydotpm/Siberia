import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/app_update.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';

const _tag = 'v99.0.0';
const _armName = 'SiberiaGB-99.0.0-Android-arm64.apk';
const _allName = 'SiberiaGB-99.0.0-Android.apk';
const _armUrl = '$updateDownloads$_tag/$_armName';
const _allUrl = '$updateDownloads$_tag/$_allName';

Map<String, Object?> _asset(
  String name,
  String url,
  List<int> bytes, {
  String? digest,
}) => {
  'name': name,
  'browser_download_url': url,
  'size': bytes.length,
  'digest': digest ?? 'sha256:${sha256.convert(bytes)}',
};

/// GitHub as the updater sees it: the release's listing and its files.
class _GitHub implements HttpClientAdapter {
  _GitHub({required this.assets, required this.files});

  final List<Map<String, Object?>> assets;
  final Map<String, List<int>> files;
  final downloads = <String>[];

  /// When set, a download waits for it before it answers.
  Completer<void>? hold;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    if (url.startsWith(
      'https://api.github.com/repos/johnnydotpm/Siberia/releases/tags/',
    )) {
      return ResponseBody.fromString(
        jsonEncode({'tag_name': _tag, 'assets': assets}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    final bytes = files[url];
    if (bytes == null) return ResponseBody.fromString('', 404);
    downloads.add(url);
    if (hold case final hold?) {
      var cancelled = false;
      await Future.any([
        hold.future,
        if (cancelFuture != null) cancelFuture.then((_) => cancelled = true),
      ]);
      if (cancelled) {
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'cancelled',
        );
      }
    }
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentLengthHeader: ['${bytes.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AppSnapshot _data() => AppSnapshot(
  profile: const StudentProfile(
    id: 'student',
    name: 'Student',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: const [],
  grades: const [],
  events: const [],
  messages: const [],
  attendance: const [],
  announcements: const [],
  notices: const [],
  luckyNumbers: const [],
  lastSync: clock.now(),
);

/// A repository whose update is a file in [folder], downloaded on demand.
class _Repository extends AppRepository {
  _Repository(this.folder);
  final Directory folder;
  Completer<File?>? download;
  final arm64Asked = <bool>[];
  int cancels = 0;

  @override
  Future<AppSnapshot> load() async => _data();

  @override
  Future<String?> fetchLatestReleaseVersion() async => _tag;

  @override
  Future<File?> downloadUpdate(
    String tag, {
    required bool arm64,
    void Function(int received, int total)? onProgress,
  }) {
    arm64Asked.add(arm64);
    onProgress?.call(25, 100);
    return (download = Completer<File?>()).future;
  }

  @override
  void cancelUpdateDownload() {
    if (download case final pending? when !pending.isCompleted) {
      cancels++;
      pending.complete(null);
    }
  }

  @override
  Future<void> clearUpdateDownloads() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDown(() {
    AppUpdater.supportedCheck = () async => false;
    AppUpdater.installer = (_) async => false;
  });

  group('the APK picked from a release', () {
    final bytes = utf8.encode('apk');
    final arm = _asset(_armName, _armUrl, bytes);
    final all = _asset(_allName, _allUrl, bytes);

    test('is the 64-bit ARM one on such a phone, else the universal', () {
      expect(pickUpdateApk([all, arm], arm64: true)?.name, _armName);
      expect(pickUpdateApk([arm, all], arm64: false)?.name, _allName);
      expect(pickUpdateApk([all], arm64: true)?.name, _allName);
      expect(pickUpdateApk([arm], arm64: false), isNull);
    });

    test('comes only from this app\'s releases, and has a size', () {
      expect(
        pickUpdateApk([
          {...all, 'browser_download_url': 'https://example.com/$_allName'},
        ], arm64: false),
        isNull,
      );
      expect(
        pickUpdateApk([
          {...all, 'name': 'Other-99.0.0-Android.apk'},
        ], arm64: false),
        isNull,
      );
      expect(
        pickUpdateApk([
          {...all, 'size': 0},
        ], arm64: false),
        isNull,
      );
      expect(pickUpdateApk('not a list', arm64: false), isNull);
    });

    test('keeps the checksum GitHub gives, and only a SHA-256 one', () {
      expect(
        pickUpdateApk([all], arm64: false)?.sha256,
        '${sha256.convert(bytes)}',
      );
      expect(
        pickUpdateApk([
          {...all, 'digest': 'md5:abc'},
        ], arm64: false)?.sha256,
        isNull,
      );
      expect(
        pickUpdateApk([
          {...all, 'digest': null},
        ], arm64: false)?.sha256,
        isNull,
      );
    });
  });

  group('downloading the update', () {
    late Directory cache;
    setUp(() async {
      cache = await Directory.systemTemp.createTemp('siberia-update-');
    });
    tearDown(() async {
      if (await cache.exists()) await cache.delete(recursive: true);
    });

    test(
      'gives the APK whole, says how far it got, and downloads it once',
      () async {
        final bytes = List<int>.generate(4096, (i) => i % 251);
        final github = _GitHub(
          assets: [
            _asset(_allName, _allUrl, bytes),
            _asset(_armName, _armUrl, bytes),
          ],
          files: {_armUrl: bytes, _allUrl: bytes},
        );
        final updates = AppRepository(
          githubClient: Dio()..httpClientAdapter = github,
          updateCache: () async => cache,
        );
        final progress = <int>[];
        final file = await updates.downloadUpdate(
          _tag,
          arm64: true,
          onProgress: (received, total) {
            expect(total, bytes.length);
            progress.add(received);
          },
        );
        expect(file?.path, '${cache.path}/updates/$_armName');
        expect(await file!.readAsBytes(), bytes);
        expect(progress.last, bytes.length);
        expect(github.downloads, [_armUrl]);

        final again = await updates.downloadUpdate(_tag, arm64: true);
        expect(again?.path, file.path);
        expect(github.downloads, [_armUrl]);

        await updates.clearUpdateDownloads();
        expect(await Directory('${cache.path}/updates').exists(), isFalse);
      },
    );

    test('refuses a file that is not the one the release lists', () async {
      final bytes = utf8.encode('the real apk');
      final changed = utf8.encode('a changed apk');
      final github = _GitHub(
        assets: [_asset(_allName, _allUrl, bytes)],
        files: {_allUrl: changed},
      );
      final updates = AppRepository(
        githubClient: Dio()..httpClientAdapter = github,
        updateCache: () async => cache,
      );
      expect(await updates.downloadUpdate(_tag, arm64: false), isNull);
      expect(await File('${cache.path}/updates/$_allName').exists(), isFalse);

      // The same size, another file: the checksum tells.
      final same = List<int>.filled(bytes.length, 7);
      github.files[_allUrl] = same;
      expect(await updates.downloadUpdate(_tag, arm64: false), isNull);
      expect(await File('${cache.path}/updates/$_allName').exists(), isFalse);
    });

    test('stops when cancelled and gives nothing', () async {
      final bytes = utf8.encode('apk');
      final github = _GitHub(
        assets: [_asset(_allName, _allUrl, bytes)],
        files: {_allUrl: bytes},
      )..hold = Completer<void>();
      final updates = AppRepository(
        githubClient: Dio()..httpClientAdapter = github,
        updateCache: () async => cache,
      );
      final pending = updates.downloadUpdate(_tag, arm64: false);
      while (github.downloads.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      updates.cancelUpdateDownload();
      expect(await pending, isNull);
    });
  });

  group('installing the update', () {
    late Directory cache;
    setUp(() async {
      cache = await Directory.systemTemp.createTemp('siberia-update-');
    });
    tearDown(() async {
      if (await cache.exists()) await cache.delete(recursive: true);
    });

    test('downloads it and opens the installer on the file', () async {
      final installed = <String>[];
      AppUpdater.supportedCheck = () async => true;
      AppUpdater.installer = (path) async {
        installed.add(path);
        return true;
      };
      final repository = _Repository(cache);
      final controller = AppController(repository, updatesEnabled: false);
      await controller.bootstrap();
      await controller.checkForUpdateNow();
      expect(controller.canSelfUpdate, isTrue);
      expect(controller.updateAvailable, isTrue);

      final done = controller.installUpdate();
      expect(controller.updateStage, UpdateStage.downloading);
      expect(controller.updateProgress, 0.25);
      final file = File('${cache.path}/$_allName');
      repository.download!.complete(file);
      await done;
      expect(installed, [file.path]);
      expect(controller.updateStage, UpdateStage.idle);
      expect(controller.updateProgress, isNull);
      controller.dispose();
    });

    test('says so when it could not be downloaded or installed', () async {
      AppUpdater.supportedCheck = () async => true;
      var opens = true;
      AppUpdater.installer = (_) async => opens;
      final repository = _Repository(cache);
      final controller = AppController(repository, updatesEnabled: false);
      await controller.bootstrap();
      await controller.checkForUpdateNow();

      var done = controller.installUpdate();
      repository.download!.complete(null);
      await done;
      expect(controller.updateStage, UpdateStage.failed);

      opens = false;
      done = controller.installUpdate();
      expect(controller.updateStage, UpdateStage.downloading);
      repository.download!.complete(File('${cache.path}/$_allName'));
      await done;
      expect(controller.updateStage, UpdateStage.failed);
      controller.dispose();
    });

    test(
      'cancelling stops the download and the banner offers it again',
      () async {
        AppUpdater.supportedCheck = () async => true;
        final installed = <String>[];
        AppUpdater.installer = (path) async {
          installed.add(path);
          return true;
        };
        final repository = _Repository(cache);
        final controller = AppController(repository, updatesEnabled: false);
        await controller.bootstrap();
        await controller.checkForUpdateNow();

        final done = controller.installUpdate();
        // A second tap while it downloads starts nothing more.
        await controller.installUpdate();
        expect(repository.arm64Asked, hasLength(1));
        controller.cancelUpdate();
        await done;
        expect(repository.cancels, 1);
        expect(installed, isEmpty);
        expect(controller.updateStage, UpdateStage.idle);
        expect(controller.updateAvailable, isTrue);
        controller.dispose();
      },
    );

    testWidgets('a download that ends while the app is away opens the '
        'installer when it is back', (tester) async {
      AppUpdater.supportedCheck = () async => true;
      final installed = <String>[];
      AppUpdater.installer = (path) async {
        installed.add(path);
        return true;
      };
      final repository = _Repository(cache);
      final controller = AppController(repository, updatesEnabled: false);
      await controller.bootstrap();
      await controller.checkForUpdateNow();
      final done = controller.installUpdate();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final file = File('${cache.path}/$_allName');
      repository.download!.complete(file);
      await tester.pump();
      expect(installed, isEmpty);
      expect(controller.updateStage, UpdateStage.downloading);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await done;
      expect(installed, [file.path]);
      expect(controller.updateStage, UpdateStage.idle);
      controller.dispose();
    });

    test('the app that cannot install releases itself opens nothing', () async {
      AppUpdater.supportedCheck = () async => false;
      final repository = _Repository(cache);
      final controller = AppController(repository, updatesEnabled: false);
      await controller.bootstrap();
      await controller.checkForUpdateNow();
      expect(controller.canSelfUpdate, isFalse);
      await controller.installUpdate();
      expect(repository.arm64Asked, isEmpty);
      expect(controller.updateStage, UpdateStage.idle);
      controller.dispose();
    });

    testWidgets('the banner on Today downloads it, shows how far it got and '
        'can stop it', (tester) async {
      AppUpdater.supportedCheck = () async => true;
      final installed = <String>[];
      AppUpdater.installer = (path) async {
        installed.add(path);
        return true;
      };
      final repository = _Repository(Directory.systemTemp);
      final controller = AppController(repository, updatesEnabled: false);
      await controller.bootstrap();
      await controller.checkForUpdate();
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();

      final banner = find.byKey(const ValueKey('update-banner'));
      expect(
        find.descendant(
          of: banner,
          matching: find.textContaining('Tap to download and install it'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('This version of SiberiaGB is outdated'));
      await tester.pump();
      expect(find.text('Downloading the update… 25%'), findsOneWidget);
      expect(find.byKey(const ValueKey('update-progress')), findsOneWidget);
      expect(find.byTooltip('Cancel'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('update-banner-close')));
      await tester.pumpAndSettle();
      expect(repository.cancels, 1);
      expect(find.byKey(const ValueKey('update-progress')), findsNothing);
      expect(banner, findsOneWidget);
      expect(installed, isEmpty);

      await tester.tap(find.text('This version of SiberiaGB is outdated'));
      await tester.pump();
      repository.download!.complete(File('${Directory.systemTemp.path}/x.apk'));
      await tester.pumpAndSettle();
      expect(installed, ['${Directory.systemTemp.path}/x.apk']);
      expect(find.byKey(const ValueKey('update-progress')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  });
}
