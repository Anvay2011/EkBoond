import 'package:flutter/material.dart';

/// The app's card surface.
///
/// A Material, not a Container with a BoxDecoration. That distinction is
/// load-bearing: ListTile paints its background and ink splashes onto the
/// nearest Material ancestor, so a DecoratedBox sitting in between hides
/// them, and Flutter asserts at runtime:
///
///   "ListTile background color or ink splashes may be invisible.
///    The ListTile is wrapped in a DecoratedBox that has a background
///    color."
///
/// Using Material with a shape gives the same rounded, bordered, white
/// surface while leaving the ink effects somewhere to draw.
///
/// It is written here rather than configured through ThemeData.cardTheme
/// because the type of that theme slot changed between Flutter versions
/// (CardTheme -> CardThemeData), and setting it pins the project to one
/// narrow range of Flutter.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE2E2DA)),
      ),
      child: child,
    );
  }
}
