import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One of the big black buttons on the home grid.
///
/// Sized and spaced for a gloved, dusty thumb: the whole tile is the tap
/// target, it is square, and it never gets smaller than 44dp even on a tiny
/// screen. The label sits under the glyph rather than inside it so it stays
/// readable in Devanagari and Telugu, which need more vertical room than
/// Latin text.
class HomeTile extends StatelessWidget {
  const HomeTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Draws the glyph on a filled green disc - used for Scan & Upload, the
  /// one action the app most wants the farmer to reach for.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.tile,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: const Color(0x407ED957),
          highlightColor: const Color(0x1F7ED957),
          child: Container(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.tileBorder),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: highlighted
                        ? Container(
                            padding: const EdgeInsets.all(16),
                            decoration: const BoxDecoration(
                              color: AppColors.leafGreen,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              icon,
                              size: 54,
                              color: AppColors.tile,
                            ),
                          )
                        : Icon(
                            icon,
                            size: 86,
                            color: AppColors.leafGreen,
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
