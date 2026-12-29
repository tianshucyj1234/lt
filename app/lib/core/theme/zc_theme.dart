import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../settings/app_settings.dart';
import '../ui/galaxy_background.dart';
import 'zc.dart';

ThemeData buildZcTheme({bool minimal = false}) {
  const scheme = ColorScheme.light(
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
    brightness: Brightness.light,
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
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      titleTextStyle: TextStyle(
        color: Zc.text,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Zc.inputFill,
      hintStyle: const TextStyle(color: Zc.text3, fontSize: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Zc.radiusBtn),
        borderSide: const BorderSide(color: Zc.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Zc.radiusBtn),
        borderSide: const BorderSide(color: Zc.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Zc.radiusBtn),
        borderSide: const BorderSide(color: Zc.accent, width: 1.2),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Zc.text,
      contentTextStyle: TextStyle(color: Colors.white, fontSize: 12.5),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Zc.surf,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
          color: Zc.text, fontSize: 15, fontWeight: FontWeight.w600),
      contentTextStyle: TextStyle(color: Zc.text2, fontSize: 13, height: 1.5),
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
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _ZyPageTransitionsBuilder(),
        TargetPlatform.iOS: _ZyPageTransitionsBuilder(),
        TargetPlatform.linux: _ZyPageTransitionsBuilder(),
        TargetPlatform.macOS: _ZyPageTransitionsBuilder(),
        TargetPlatform.windows: _ZyPageTransitionsBuilder(),
        TargetPlatform.fuchsia: _ZyPageTransitionsBuilder(),
      },
    ),
  );
}

/// 页面转场：仅滑入 + 不透明玻璃背景，避免透明页面互相“串层”
class _ZyPageTransitionsBuilder extends PageTransitionsBuilder {
  const _ZyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
      Animation<double> animation, Animation<double> secondaryAnimation,
      Widget child) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final page = route.isFirst
        ? child
        : ColoredBox(
            color: Zc.bg0,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const GalaxyBackground(animate: false),
                child,
              ],
            ),
          );
    if (AppSettings.instance.minimalTheme ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      return page;
    }
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.045, 0),
        end: Offset.zero,
      ).animate(curved),
      child: page,
    );
  }
}
