import 'package:flutter/material.dart';

/// Dark Theme & Zinc Neon Cyberpunk color palette matching PC Controller desktop app.
class AppColors {
  // Zinc Grayscale Shades (matching Electron PC desktop app)
  static const Color zinc950 = Color(0xFF09090B); // Canvas Background (#09090b)
  static const Color zinc900 = Color(0xFF151518); // Elevated Card Surface (#151518)
  static const Color zinc850 = Color(0xFF121215); // Header & Bar Surface (#121215)
  static const Color zinc800 = Color(0xFF27272A); // Border & Separators (#27272a)
  static const Color zinc750 = Color(0xFF1F1F23); // Inner Slot Surface (#1f1f23)
  static const Color zinc700 = Color(0xFF3F3F46); // Hover / Muted Border (#3f3f46)
  static const Color zinc600 = Color(0xFF52525B); // Inactive Icons / Subtle Text
  static const Color zinc500 = Color(0xFF71717A); // Subtext / Secondary Icons
  static const Color zinc400 = Color(0xFFA1A1AA); // Muted Labels & Descriptions
  static const Color zinc300 = Color(0xFFD4D4D8); // Bright Secondary Text
  static const Color zinc200 = Color(0xFFE4E4E7); // High-contrast Text
  static const Color zinc100 = Color(0xFFF4F4F5); // Light Accent
  static const Color zinc50 = Color(0xFFFAFAFA);  // Primary High-Contrast Text
  static const Color darkSlot = Color(0xFF0C0C0E); // Deep Inset Box (#0c0c0e)

  // Electric Neon Accents (matching PC App Theme)
  static const Color neonCyan = Color(0xFF06B6D4);    // Primary Brand Accent (Cyan 500)
  static const Color neonCyanGlow = Color(0xFF38BDF8);// Light Cyan (Sky 400)
  static const Color neonCyanDark = Color(0xFF0891B2);// Deep Cyan (Cyan 600)
  static const Color neonBlue = Color(0xFF0284C7);    // Blue Accent (Sky 600)
  static const Color neonEmerald = Color(0xFF10B981); // Online / Connected / Authorized (#10b981)
  static const Color neonEmeraldGlow = Color(0xFF34D399); // Light Emerald
  static const Color neonEmeraldDark = Color(0xFF064E3B); // Dark Emerald Tint (Emerald 950)
  static const Color neonCrimson = Color(0xFFF43F5E); // Power / Danger / Disconnect (Rose 500)
  static const Color neonCrimsonDark = Color(0xFF4C0519); // Dark Rose Tint (Rose 950)
  static const Color neonAmber = Color(0xFFF59E0B);   // Sleep / Standby / Timer (Amber 500)
  static const Color neonPurple = Color(0xFF8B5CF6);  // Audio / Media Control (Violet 500)

  // Functional Semantic Aliases
  static const Color background = zinc950;
  static const Color card = zinc900;
  static const Color cardHeader = zinc850;
  static const Color border = zinc800;
  static const Color textPrimary = zinc50;
  static const Color textSecondary = zinc400;
  static const Color textMuted = zinc500;
  static const Color surfacePrimary = zinc950;
  static const Color accent = neonCyan;
}
