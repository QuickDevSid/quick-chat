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

  static const read = Color(0xFF53BDEB);

  static const light = ChatColors(
    wallpaper: Color(0xFFF5F1EB),
    doodle: Color(0xFFE7DFD3),
    mine: Color(0xFFD9FDD3),
    theirs: Colors.white,
    chip: Colors.white,
    field: Color(0xFFF6F5F3),
    muted: Color(0xFF667781),
    accent: Color(0xFF1B8755),
    accentSoft: Color(0xFFD8FDD2),
  );

  static const dark = ChatColors(
    wallpaper: Color(0xFF0B141A),
    doodle: Color(0xFF15212A),
    mine: Color(0xFF144D37),
    theirs: Color(0xFF1F2C34),
    chip: Color(0xFF182229),
    field: Color(0xFF1F272A),
    muted: Color(0xFF8D9598),
    accent: Color(0xFF21C063),
    accentSoft: Color(0xFF103529),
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
  final surface = dark ? const Color(0xFF0B1014) : Colors.white;
  final text = dark ? const Color(0xFFE9EDEF) : const Color(0xFF0A0A0A);

  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1B8755), brightness: brightness).copyWith(
    primary: colors.accent,
    onPrimary: dark ? const Color(0xFF0B1014) : Colors.white,
    surface: surface,
    onSurface: text,
    onSurfaceVariant: colors.muted,
    surfaceContainer: dark ? const Color(0xFF12181C) : Colors.white,
    secondaryContainer: colors.accentSoft,
    onSecondaryContainer: dark ? const Color(0xFFD8FDD2) : const Color(0xFF15603E),
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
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
