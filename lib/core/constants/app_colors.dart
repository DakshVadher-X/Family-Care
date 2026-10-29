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

  // Backgrounds & Surfaces (Anti-Glare Clean Slate & Velvety Midnight Obsidian)
  static const Color lightBg = Color(
    0xFFF6F8FB,
  ); // Clean, airy, calming clinic slate
  static const Color darkBg = Color(0xFF0A0F1D); // Velvety Midnight Slate
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color darkCard = Color(0xFF131B2E); // Elevated Slate Card
  static const Color darkCardSubtle = Color(0xFF1A243B);

  // Text Colors
  static const Color textDark = Color(0xFF0F172A); // Slate 900
  static const Color textLight = Color(0xFFF8FAFC); // Slate 50
  static const Color textPrimaryLight = textDark;
  static const Color textPrimaryDark = textLight;
  static const Color textMutedLight = Color(0xFF64748B); // Slate 500
  static const Color textMutedDark = Color(0xFF94A3B8); // Slate 400

  // Status & Feedback
  static const Color success = Color(0xFF10B981);
  static const Color danger = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF0284C7);

  // Borders
  static const Color lightBorder = Color(
    0xFFE2E8F0,
  ); // Delicate Slate 200 (clean, subtle definition)
  static const Color darkBorder = Color(0xFF1E293B); // Slate 800

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryBlue, Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient heroCardGradient = LinearGradient(
    colors: [
      Color(0xFF1E40AF),
      Color(0xFF2563EB),
    ], // Vibrant Executive Royal Sapphire
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient emergencyGradient = LinearGradient(
    colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkBgGradient = LinearGradient(
    colors: [Color(0xFF060A14), Color(0xFF0A0F1D)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}
