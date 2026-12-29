import 'package:flutter/material.dart';

import 'zc.dart';

ThemeData buildZcTheme({bool minimal = false}) {
  const scheme = ColorScheme.dark(
    primary: Zc.accent,
    onPrimary: Colors.white,
    secondary: Zc.accent2,
    onSecondary: Colors.white,
    surface: Zc.surf,
    onSurface: Zc.text,
    error: Zc.danger,
    onError: Colors.white,
    outline: Zc.lineHi,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Zc.bg0,
    canvasColor: Zc.bg0,
    splashFactory: minimal ? NoSplash.splashFactory : InkRipple.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Zc.text,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Zc.text,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        shadows: [Shadow(color: Color(0x556F8BFF), blurRadius: 12)],
      ),
    ),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
          fontSize: 26, fontWeight: FontWeight.w700, color: Zc.text,
          letterSpacing: -0.5, height: 1.25),
      titleLarge: TextStyle(
          fontSize: 19, fontWeight: FontWeight.w600, color: Zc.text,
          height: 1.3),
      titleMedium: TextStyle(
          fontSize: 15, fontWeight: FontWeight.w600, color: Zc.text),
      bodyMedium: TextStyle(fontSize: 14, height: 1.65, color: Zc.text),
      bodySmall: TextStyle(fontSize: 12, height: 1.55, color: Zc.text2),
      labelSmall: TextStyle(
          fontSize: 11, color: Zc.text3, letterSpacing: 0.2),
    ),
    dividerTheme: const DividerThemeData(
        color: Zc.line, thickness: 1, space: 1),
  );
}
