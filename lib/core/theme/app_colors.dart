import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  // Surfaces & Canvas (Court Emerald Green — Soft Bento)
  static const Color canvas = Color(0xFFF7F8F9);
  static const Color card = Color(0xFFFFFFFF);
  static const Color slotEmpty = Color(0xFFF8FAFC);

  // Brand Hero & Primary Accent
  static const Color heroStart = Color(0xFF145C3E);
  static const Color heroEnd = Color(0xFF0A2E1F);
  static const Color primary = Color(0xFF145C3E);
  static const Color primaryPressed = Color(0xFF0F4730);
  static const Color primarySoft = Color(0xFFECFDF5);
  static const Color primaryActiveBorder = Color(0xFFA7F3D0);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heroStart, heroEnd],
  );

  // Borders
  static const Color borderSubtle = Color(0xFFE2E5E9);
  static const Color borderDashed = Color(0xFFCBD5E1);

  // Text Hierarchy (WCAG 2.1 AA)
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF4B5563);
  static const Color textMuted = Color(0xFF6B7280);
  static const Color onHeroPrimary = Color(0xFFFFFFFF);
  static const Color onHeroSecondary = Color(0xFFD1FAE5);

  // Status Badges
  static const Color lunasBg = Color(0xFFDCFCE7);
  static const Color lunasText = Color(0xFF14532D);

  static const Color dpBg = Color(0xFFFEF3C7);
  static const Color dpText = Color(0xFF92400E);

  static const Color belumBg = Color(0xFFFEE2E2);
  static const Color belumText = Color(0xFF991B1B);

  // Semantic accents
  static const Color danger = Color(0xFF991B1B);
  static const Color dangerSoft = Color(0xFFFEE2E2);
  static const Color dangerBorder = Color(0xFFFCA5A5);
}
