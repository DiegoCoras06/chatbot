import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

const stageBlue = Color(0xFFACCBF1);
const night = Color(0xFF050A14);

extension SocratesColors on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get typography => Theme.of(this).textTheme;
}

ThemeData agoraTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF327ACD),
        brightness: brightness,
      ).copyWith(
        primary: dark ? stageBlue : const Color(0xFF284C82),
        onPrimary: dark ? const Color(0xFF05172A) : Colors.white,
        secondary: dark ? const Color(0xFFAE96FF) : const Color(0xFF6350A6),
        surface: dark ? night : const Color(0xFFEFF3F9),
        onSurface: dark ? const Color(0xFFE2E8F0) : const Color(0xFF192A44),
        surfaceContainer: dark ? const Color(0xFF0D1727) : Colors.white,
        surfaceContainerHigh: dark
            ? const Color(0xFF152338)
            : const Color(0xFFE8EEF7),
        onSurfaceVariant: dark
            ? const Color(0xFFB2C1DB)
            : const Color(0xFF495775),
        outline: dark ? const Color(0xFF7E8EA9) : const Color(0xFF526486),
        outlineVariant: dark
            ? const Color(0xFF283A51)
            : const Color(0xFFCDD9EB),
        primaryContainer: dark
            ? const Color(0xFF1C3D63)
            : const Color(0xFFD5E5FF),
        onPrimaryContainer: dark
            ? const Color(0xFFE3F3FF)
            : const Color(0xFF153968),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    textTheme: TextTheme(
      displaySmall: TextStyle(
        fontSize: 54,
        fontWeight: FontWeight.w800,
        height: 1.01,
        letterSpacing: -2.5,
        color: scheme.onSurface,
      ),
      headlineSmall: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        height: 1.16,
        letterSpacing: -.6,
        color: scheme.onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      bodyMedium: TextStyle(
        fontSize: 15,
        height: 1.45,
        color: scheme.onSurface,
      ),
    ),
    dividerColor: scheme.outlineVariant,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
    ),
  );
}

List<BoxShadow> pearlShadows(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return dark
      ? const [
          BoxShadow(
            color: Color(0x50000816),
            offset: Offset(0, 16),
            blurRadius: 30,
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x608A9EBE),
            offset: Offset(11, 16),
            blurRadius: 35,
          ),
          BoxShadow(
            color: Color(0xCDFFFFFF),
            offset: Offset(-7, -8),
            blurRadius: 23,
          ),
        ];
}

class PearlBackdrop extends StatelessWidget {
  const PearlBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(-.70, -.75),
        radius: 1.15,
        colors: Theme.of(context).brightness == Brightness.dark
            ? const [Color(0xFF2B3C5D), Color(0xFF142034), night]
            : const [Color(0xFFFDFEFF), Color(0xFFEFF4FC), Color(0xFFD8E3F3)],
      ),
    ),
    child: child,
  );
}

class FrostedPanel extends StatelessWidget {
  const FrostedPanel({super.key, required this.child, this.radius = 25});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: pearlShadows(context),
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  context.colors.surfaceContainer.withValues(alpha: .92),
                  context.colors.surfaceContainerHigh.withValues(alpha: .80),
                ],
              ),
              borderRadius: shape,
              border: Border.all(
                color: context.colors.surfaceContainer.withValues(alpha: .9),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class MenthiaMark extends StatelessWidget {
  const MenthiaMark({super.key, this.size = 39});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * .30),
      child: Image.asset(
        'assets/images/menthia-mark.png',
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => ColoredBox(
          color: context.colors.primaryContainer,
          child: Icon(
            Icons.forum_outlined,
            color: context.colors.onPrimaryContainer,
            size: size * .50,
          ),
        ),
      ),
    ),
  );
}
