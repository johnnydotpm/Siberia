import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'domain/models.dart';
import 'l10n/app_localizations.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';
import 'ui/app_shell.dart';
import 'ui/brand/brand_events.dart';
import 'ui/expressive/expressive_style.dart';
import 'ui/glass/glass_platform.dart';
import 'ui/glass/glass_quality.dart';
import 'ui/screen_transitions.dart';

class SyberiaApp extends StatefulWidget {
  const SyberiaApp({required this.controller, super.key});

  final AppController controller;

  @override
  State<SyberiaApp> createState() => _SyberiaAppState();
}

class _SyberiaAppState extends State<SyberiaApp> with WidgetsBindingObserver {
  bool _wasBackgrounded = false;

  /// True while a new theme spreads in a circle: the theme then changes at
  /// once beneath it rather than fading on its own.
  final _revealing = ValueNotifier(false);

  /// Takes the glass Flutter draws down a tier on a phone that cannot keep
  /// up with it.
  late final _quality = GlassQualityMonitor(
    tier: () => widget.controller.glassTier,
    drawn: () =>
        GlassPlatform.backend == GlassBackend.rendered &&
        widget.controller.design == AppDesign.glass &&
        !widget.controller.glassSolid,
    onLower: (tier) => unawaited(widget.controller.setGlassTier(tier)),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (GlassPlatform.backend == GlassBackend.rendered) _quality.start();
  }

  @override
  void dispose() {
    _quality.stop();
    WidgetsBinding.instance.removeObserver(this);
    _revealing.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasBackgrounded = true;
    } else if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      // The background check may have found news for another profile.
      unawaited(widget.controller.refreshProfiles());
      // And a new wallpaper brings new colours.
      unawaited(widget.controller.refreshWallpaperColors());
      // iOS starts the lesson Live Activity only while the app is shown.
      widget.controller.refreshLiveActivity();
      if (widget.controller.autoSyncOnOpen) unawaited(widget.controller.sync());
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final glass =
          GlassPlatform.supported && controller.design == AppDesign.glass;
      // Where Flutter draws the glass, the design is a copy of the iPhone's
      // and brings the iPhone's look and manners with it.
      final likeIos = glass && GlassPlatform.backend == GlassBackend.rendered;
      final expressive = controller.design == AppDesign.expressive;
      final amoled = controller.colorMode == AppColorMode.amoled;
      ThemeData expressiveTheme(Brightness brightness) {
        unawaited(AppTheme.loadExpressiveFont());
        return AppTheme.expressive(
          brightness,
          wallpaper: controller.themeWallpaperColors,
          amoled: amoled && brightness == Brightness.dark,
          latinFont: AppTheme.expressiveFontDraws(
            controller.locale ?? PlatformDispatcher.instance.locale,
          ),
        );
      }

      // The glass design follows iOS, where a long press on a button shows
      // no tip: the label stays for VoiceOver and TalkBack.
      ThemeData quiet(ThemeData theme) => glass
          ? theme.copyWith(
              tooltipTheme: theme.tooltipTheme.copyWith(
                triggerMode: TooltipTriggerMode.manual,
              ),
            )
          : theme;

      return ValueListenableBuilder(
        valueListenable: _revealing,
        builder: (context, revealing, _) => BrandEventScope(
          // The day's logo: on a holiday, or on 1 September, its own.
          event: BrandEvents.today(),
          child: MaterialApp(
            title: 'SiberiaGB',
            debugShowCheckedModeBanner: false,
            theme: expressive
                ? expressiveTheme(Brightness.light)
                : quiet(AppTheme.light(likeIos: likeIos)),
            darkTheme: expressive
                ? expressiveTheme(Brightness.dark)
                : quiet(
                    amoled
                        ? AppTheme.amoled(likeIos: likeIos)
                        : AppTheme.dark(likeIos: likeIos),
                  ),
            themeAnimationDuration: revealing
                ? Duration.zero
                : kThemeAnimationDuration,
            themeMode: switch (widget.controller.colorMode) {
              AppColorMode.system => ThemeMode.system,
              AppColorMode.light => ThemeMode.light,
              AppColorMode.dark || AppColorMode.amoled => ThemeMode.dark,
            },
            locale: widget.controller.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            // Above the navigator, so sheets and dialogs follow the design too,
            // and a change of the whole screen covers them as well. UIKit's own
            // glass views would be missing from a picture of the screen.
            builder: (context, child) => ScreenTransitions(
              // Where UIKit can draw glass, it takes the picture, which has
              // its views in it: under the glass design and on the way to
              // it, whose bars would otherwise appear over Flutter's picture.
              enabled: GlassPlatform.backend != GlassBackend.uikit,
              revealing: _revealing,
              cover: GlassPlatform.coverScreen,
              uncover: (kind, duration, origin) => GlassPlatform.uncoverScreen(
                kind: kind.name,
                duration: duration,
                origin: origin,
              ),
              child: ValueListenableBuilder(
                valueListenable: widget.controller.glassDensity,
                builder: (context, density, child) => GlassStyle(
                  enabled: glass,
                  density: density,
                  solid: widget.controller.glassSolid,
                  tier: widget.controller.glassTier,
                  child: child!,
                ),
                child: ExpressiveStyle(enabled: expressive, child: child!),
              ),
            ),
            home: _SystemNavigationStyle(
              child: AppShell(controller: widget.controller),
            ),
          ),
        ),
      );
    },
  );
}

class _SystemNavigationStyle extends StatelessWidget {
  const _SystemNavigationStyle({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness:
          Theme.of(context).brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
    ),
    child: child,
  );
}
