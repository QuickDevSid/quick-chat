import 'package:material_ui/material_ui.dart';

/// Colours the Material theme has no slot for.
class ChatColors extends ThemeExtension<ChatColors> {
  const ChatColors({
    required this.wallpaper,
    required this.doodle,
    required this.mine,
    required this.theirs,
    required this.chip,
    required this.field,
    required this.muted,
    required this.accent,
    required this.accentSoft,
  });

  final Color wallpaper, doodle, mine, theirs, chip, field, muted, accent, accentSoft;

  /// CityLink ERP palette (same values as the web chat in `build/css/chat.css`).
  static const erpPrimary = Color(0xFF276868);
  static const erpPrimaryDark = Color(0xFF1D5050);
  static const erpAccent = Color(0xFF1ABB9C);
  static const erpTint = Color(0xFFEEF6F5);
  static const erpBorder = Color(0xFFE4ECEC);
  static const erpText = Color(0xFF1F2D2D);
  static const erpMuted = Color(0xFF7B8A8A);

  static const read = Color(0xFF53BDEB);

  static const light = ChatColors(
    wallpaper: Color(0xFFEEF6F5),
    doodle: Color(0xFFDCEAE8),
    mine: Color(0xFFCFE8E3),
    theirs: Colors.white,
    chip: Colors.white,
    field: Color(0xFFF1F6F6),
    muted: erpMuted,
    accent: erpPrimary,
    accentSoft: Color(0xFFDDEEEB),
  );

  static const dark = ChatColors(
    wallpaper: Color(0xFF0A1414),
    doodle: Color(0xFF122120),
    mine: Color(0xFF1D5050),
    theirs: Color(0xFF1A2828),
    chip: Color(0xFF152222),
    field: Color(0xFF1A2828),
    muted: Color(0xFF8FA3A3),
    accent: erpAccent,
    accentSoft: Color(0xFF133634),
  );

  @override
  ChatColors copyWith() => this;

  @override
  ChatColors lerp(ChatColors? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension ChatTheme on BuildContext {
  ChatColors get chat => Theme.of(this).extension<ChatColors>()!;
  ColorScheme get scheme => Theme.of(this).colorScheme;
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? ChatColors.dark : ChatColors.light;
  final surface = dark ? const Color(0xFF0D1717) : Colors.white;
  final text = dark ? const Color(0xFFE6EEEE) : ChatColors.erpText;

  final scheme = ColorScheme.fromSeed(seedColor: ChatColors.erpPrimary, brightness: brightness).copyWith(
    primary: colors.accent,
    onPrimary: dark ? const Color(0xFF0A1414) : Colors.white,
    surface: surface,
    onSurface: text,
    onSurfaceVariant: colors.muted,
    surfaceContainer: dark ? const Color(0xFF111C1C) : Colors.white,
    secondaryContainer: colors.accentSoft,
    onSecondaryContainer: dark ? const Color(0xFFD6F3EE) : ChatColors.erpPrimaryDark,
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.accent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.onPrimary : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? colors.accent : null),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: colors.accent, selectionHandleColor: colors.accent),
    extensions: [colors],
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: text),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: colors.accentSoft,
      height: 72,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: text)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colors.accent,
      foregroundColor: scheme.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: text.withValues(alpha: 0.08), thickness: 1, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
