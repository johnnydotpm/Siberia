part of '../app_shell.dart';

// The app on a computer: a sidebar instead of the tabs, and pages laid out
// for a wide window. What is laid out where lives with the pages; how it
// looks, its colours, corners and type, is worked out here, so another look
// can take this one's place without moving anything.

/// Whether the app runs on a computer, where a wide window gets the
/// desktop layout. Phones and tablets keep theirs, however wide.
bool get _onComputer =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => true,
      _ => false,
    };

/// Marks the pages of the desktop layout.
class _DesktopScope extends InheritedWidget {
  const _DesktopScope({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DesktopScope>() != null;

  @override
  bool updateShouldNotify(_DesktopScope oldWidget) => false;
}

/// How the desktop layout looks: for now, the glass design's colours on
/// flat surfaces, without glass, which a computer's window does not need.
class _DesktopLook {
  _DesktopLook._(this.theme);

  factory _DesktopLook.of(BuildContext context) =>
      _DesktopLook._(Theme.of(context));

  final ThemeData theme;

  ColorScheme get colors => theme.colorScheme;
  bool get dark => theme.brightness == Brightness.dark;

  /// The pure black of the AMOLED mode, which takes the page.
  bool get black => theme.scaffoldBackgroundColor == Colors.black;

  /// Behind the pages.
  Color get page => theme.scaffoldBackgroundColor;

  /// The sidebar, a shade off the page.
  Color get side => black
      ? colors.surfaceContainerLowest
      : dark
      ? const Color(0xFF151819)
      : const Color(0xFFECF0F3);

  /// The line between the sidebar and the page, and above the profile.
  Color get sideLine => black
      ? colors.surfaceContainerHigh
      : dark
      ? const Color(0xFF22272B)
      : const Color(0xFFDEE3E7);

  /// Cards on the page: the glass design's, as [_glassCardColor] has them.
  Color get card => theme.cardTheme.color ?? colors.surfaceContainerLowest;

  /// Hairlines on cards and the outline of quiet buttons.
  Color get line => black
      ? colors.surfaceContainerHighest
      : dark
      ? const Color(0xFF2A3237)
      : const Color(0xFFE4E8EB);

  /// Placeholders while the first sync loads.
  Color get skeleton => black
      ? colors.surfaceContainerHigh
      : dark
      ? const Color(0xFF252D32)
      : const Color(0xFFECEFF1);

  Color get text => colors.onSurface;
  Color get text2 => colors.onSurfaceVariant;

  /// The quietest text: counts, notes, the sidebar's group titles.
  Color get text3 => dark ? const Color(0xFF8C9398) : const Color(0xFF646B70);
  Color get primary => colors.primary;

  /// The filled capsule of a page's main action.
  Color get capsule => black
      ? colors.primary.withValues(alpha: 0.18)
      : dark
      ? const Color(0xFF1F3442)
      : const Color(0xFFDCEFFB);

  /// The open page in the sidebar.
  Color get navOn => black
      ? colors.primary.withValues(alpha: 0.16)
      : dark
      ? const Color(0xFF1E2D37)
      : const Color(0xFFD6E7F2);

  /// The count of unread messages.
  Color get badge => colors.error;
  Color get onBadge => colors.onError;

  /// What is late or due soon, and no connection.
  Color get due => colors.error;

  double get sidebarWidth => 240;
  double get sidebarCollapsedWidth => 64;
  double get navRow => 36;
  double get navRadius => 10;
  double get heroRadius => 20;
  double get cardRadius => 16;
  double get badgeRadius => 6;
  double get cardHeader => 44;
  double get cardRow => 52;
  double get dayRow => 40;
  double get tileHeight => 104;
  double get gap => 16;
  double get railWidth => 320;

  /// The widest the page's content grows; wider windows centre it.
  double get maxContent => 1520;
  EdgeInsets get pagePadding => const EdgeInsets.fromLTRB(28, 20, 28, 32);

  TextStyle get body => TextStyle(fontSize: 14, height: 20 / 14, color: text);

  TextStyle get pageTitle => TextStyle(
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    color: text,
  );

  TextStyle get cardTitle => TextStyle(
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w700,
    color: text,
  );

  TextStyle get note => TextStyle(fontSize: 13, height: 18 / 13, color: text3);

  TextStyle get groupTitle => TextStyle(
    fontSize: 11,
    height: 16 / 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
    color: text3,
  );
}
