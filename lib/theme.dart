import 'package:flutter/material.dart';

import 'services/store.dart';

class ColorSlot {
  const ColorSlot(this.key, this.light, this.dark);
  final String key; // also the translation key is 'c_$key'
  final Color light;
  final Color dark;
}

/// Every interface color that the user can change separately.
const colorSlots = <ColorSlot>[
  ColorSlot('primary', Color(0xFF2E6F6B), Color(0xFF7FCBC4)),
  ColorSlot('background', Color(0xFFF6F8F7), Color(0xFF101514)),
  ColorSlot('appbar', Color(0xFFE3EFEE), Color(0xFF1B2423)),
  ColorSlot('appbar_text', Color(0xFF1B1F1E), Color(0xFFE6ECEB)),
  ColorSlot('text', Color(0xFF1B1F1E), Color(0xFFE6ECEB)),
  ColorSlot('text2', Color(0xFF5C6664), Color(0xFFA9B4B2)),
  ColorSlot('nav', Color(0xFFE3EFEE), Color(0xFF1B2423)),
  ColorSlot('fab', Color(0xFF2E6F6B), Color(0xFF7FCBC4)),
  ColorSlot('fab_text', Color(0xFFFFFFFF), Color(0xFF00201E)),
  ColorSlot('progress', Color(0xFF2E6F6B), Color(0xFF7FCBC4)),
  ColorSlot('card', Color(0xFFFFFFFF), Color(0xFF1D2625)),
  ColorSlot('card_title', Color(0xFF1B1F1E), Color(0xFFE6ECEB)),
  ColorSlot('card_author', Color(0xFF2E6F6B), Color(0xFF7FCBC4)),
  ColorSlot('card_meta', Color(0xFF5C6664), Color(0xFFA9B4B2)),
  ColorSlot('dash_all', Color(0xFFBBDEFB), Color(0xFF2B4A63)),
  ColorSlot('dash_owned', Color(0xFFC8E6C9), Color(0xFF2F5A3A)),
  ColorSlot('dash_wishlist', Color(0xFFF8BBD0), Color(0xFF633045)),
  ColorSlot('dash_not_owned', Color(0xFFFFE0B2), Color(0xFF6B4A22)),
  ColorSlot('dash_text', Color(0xFF1B1F1E), Color(0xFFF2F2F2)),
];

/// The color for [key] in the current brightness, honoring user changes.
Color uiColor(BuildContext context, String key) =>
    store.color(key, Theme.of(context).brightness);

ThemeData buildTheme(Brightness b) {
  Color c(String k) => store.color(k, b);
  final primary = c('primary');
  final scheme = ColorScheme.fromSeed(seedColor: primary, brightness: b)
      .copyWith(
    primary: primary,
    onSurface: c('text'),
    onSurfaceVariant: c('text2'),
    surface: c('background'),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: c('background'),
    appBarTheme: AppBarTheme(
      backgroundColor: c('appbar'),
      foregroundColor: c('appbar_text'),
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: c('appbar_text'),
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c('nav'),
      surfaceTintColor: Colors.transparent,
      indicatorColor: primary.withValues(alpha: 0.25),
    ),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: c('nav')),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c('fab'),
      foregroundColor: c('fab_text'),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c('progress')),
    textTheme: base.textTheme.apply(bodyColor: c('text'), displayColor: c('text')),
  );
}
