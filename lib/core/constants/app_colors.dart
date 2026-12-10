import 'package:flutter/material.dart';

class AppColors {
  // Rich Royal Sapphire & Medical Slate Palette (Executive Anti-Glare)
  static const Color primaryBlue = Color(0xFF2563EB); // Royal Medical Sapphire
  static const Color primaryBlueDark = Color(
    0xFF60A5FA,
  ); // Luminous Sapphire Accent
  static const Color primaryHover = Color(0xFF1D4ED8); // Deep Cobalt Hover

  // Secondary Palette (Calming Healing Teal & Mineral)
  static const Color secondaryTeal = Color(0xFF0D9488); // Deep Calming Teal
  static const Color secondaryTealDark = Color(0xFF2DD4BF); // Soft Mint Seafoam
  static const Color secondaryHover = Color(0xFF0F766E);
  static const Color softTeal = Color(0xFF134E4A); // Rich Mineral Teal
  static const Color softBlue = Color(0xFF1E3A8A); // Deep Slate Blue Tint

  // Backgrounds & Surfaces (Warm Anti-Glare Cream & Velvety Midnight Obsidian)
  static const Color lightBg = Color(
    0xFFF3EDE2,
  ); // Soft warm cream canvas for zero harsh white glare
  static const Color darkBg = Color(0xFF070B14); // Deep OLED Midnight Slate
  static const Color lightCard = Color(0xFFFCF9F2); // Warm Ivory Cream Card
  static const Color lightCardSubtle = Color(0xFFEAE1D2); // Warm Oat / Almond Surface
  static const Color darkCard = Color(0xFF101726); // Crisp Elevated Slate Card
  static const Color darkCardSubtle = Color(0xFF162033); // Nested / Chip Surface

  // Text Colors (WCAG AA/AAA Contrast on Warm Cream & Dark Slate)
  static const Color textDark = Color(0xFF16202A); // Deep Slate Charcoal
  static const Color textLight = Color(0xFFF8FAFC); // Slate 50
  static const Color textPrimaryLight = textDark;
  static const Color textPrimaryDark = textLight;
  static const Color textMutedLight = Color(0xFF4B5563); // Warm Slate 600
  static const Color textMutedDark = Color(0xFF94A3B8); // Slate 400

  // Status & Feedback
  static const Color success = Color(0xFF10B981);
  static const Color danger = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF0284C7);

  // Borders
  static const Color lightBorder = Color(
    0xFFD9CEBC,
  ); // Crisp Warm Sand Hairline (clear card separation on cream)
  static const Color darkBorder = Color(0xFF1F2B42); // Crisp Dark Slate Hairline

  // Chat Theme Tokens (Adaptive Light & Dark Mode)
  static const Color chatBgDark = Color(0xFF070B14);
  static const Color chatBgLight = Color(0xFFF0E9DC);
  static const Color chatIncomingDark = Color(0xFF162033);
  static const Color chatIncomingLight = Color(0xFFFCF9F2);
  static const Color chatIncomingBorderDark = Color(0xFF24324B);
  static const Color chatComposerDark = Color(0xFF0D1422);
  static const Color chatComposerLight = Color(0xFFF7F2E8);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryBlue, Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient heroCardGradient = LinearGradient(
    colors: [
      Color(0xFF1E3A8A),
      Color(0xFF2563EB),
      Color(0xFF0D9488),
    ], // Executive Sapphire -> Healing Teal
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient chatBubbleMeGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF0D9488)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient emergencyGradient = LinearGradient(
    colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkBgGradient = LinearGradient(
    colors: [Color(0xFF050811), Color(0xFF070B14)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}
