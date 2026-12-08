import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ── Primary Palette — Deep Navy ──────────────────────────────────────────
  static const Color primary = Color(0xFF1A3C6E);
  static const Color primaryLight = Color(0xFF2A5BA8);
  static const Color primaryDark = Color(0xFF0D2244);
  static const Color primarySurface = Color(0xFFEEF2F9);

  // ── Secondary Palette — Teal/Cyan ────────────────────────────────────────
  static const Color secondary = Color(0xFF00BCD4);
  static const Color secondaryLight = Color(0xFF4DD0E1);
  static const Color secondaryDark = Color(0xFF0097A7);

  // ── PapiBot AI accent ────────────────────────────────────────────────────
  static const Color papibotAccent = Color(0xFF00E5FF);
  static const Color papibotBg = Color(0xFFE0F7FA);

  // ── Neutral ──────────────────────────────────────────────────────────────
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color grey50 = Color(0xFFFAFAFA);
  static const Color grey100 = Color(0xFFF5F5F5);
  static const Color grey200 = Color(0xFFEEEEEE);
  static const Color grey300 = Color(0xFFE0E0E0);
  static const Color grey400 = Color(0xFFBDBDBD);
  static const Color grey500 = Color(0xFF9E9E9E);
  static const Color grey600 = Color(0xFF757575);
  static const Color grey700 = Color(0xFF616161);
  static const Color grey800 = Color(0xFF424242);
  static const Color grey900 = Color(0xFF212121);

  // ── Semantic ─────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF43A047);
  static const Color successLight = Color(0xFFE8F5E9);
  static const Color warning = Color(0xFFFFC107);
  static const Color warningLight = Color(0xFFFFF8E1);
  static const Color error = Color(0xFFF44336);
  static const Color errorLight = Color(0xFFFFEBEE);
  static const Color info = Color(0xFF2196F3);
  static const Color infoLight = Color(0xFFE3F2FD);

  // ── Background & Surface ─────────────────────────────────────────────────
  static const Color scaffold = Color(0xFFF8F9FB);
  static const Color cardBg = Color(0xFFFFFFFF);
  static const Color inputBg = Color(0xFFF1F3F8);

  // ── Ticket / Status ───────────────────────────────────────────────────────
  static const Color statusPending = Color(0xFFFFC107);
  static const Color statusPendingBg = Color(0xFFFFF8E1);
  static const Color statusInProgress = Color(0xFF2196F3);
  static const Color statusInProgressBg = Color(0xFFE3F2FD);
  static const Color statusDone = Color(0xFF43A047);
  static const Color statusDoneBg = Color(0xFFE8F5E9);

  // ── Kost type (previously hardcoded in catalog/detail/management) ────────
  static const Color kostTypePutra = Color(0xFF1565C0);
  static const Color kostTypePutraBg = Color(0xFFE3F2FD);
  static const Color kostTypePutri = Color(0xFFAD1457);
  static const Color kostTypePutriBg = Color(0xFFFCE4EC);
  static const Color kostTypeCampur = Color(0xFF2E7D32);
  static const Color kostTypeCampurBg = Color(0xFFE8F5E9);

  // ── Ticket category (previously hardcoded in ticket pages) ───────────────
  static const Color catListrik = Color(0xFFF57F17);
  static const Color catListrikBg = Color(0xFFFFF8E1);
  static const Color catAir = Color(0xFF0288D1);
  static const Color catAirBg = Color(0xFFE1F5FE);
  static const Color catMebel = Color(0xFF6D4C41);
  static const Color catMebelBg = Color(0xFFEFEBE9);
  static const Color catStruktur = Color(0xFF37474F);
  static const Color catStrukturBg = Color(0xFFECEFF1);
  static const Color catLainnya = Color(0xFF7B1FA2);
  static const Color catLainnyaBg = Color(0xFFF3E5F5);

  // ── Star / rating ─────────────────────────────────────────────────────────
  static const Color star = Color(0xFFFFB300);

  // ── Success gradient (reservation success page) ───────────────────────────
  static const Color successGradientStart = Color(0xFF43A047);
  static const Color successGradientEnd = Color(0xFF66BB6A);

  // ── Gradients ────────────────────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryLight, primary],
  );

  static const LinearGradient primaryGradientVertical = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [primaryLight, primary],
  );

  static const LinearGradient papibotGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [secondary, papibotAccent],
  );

  static const LinearGradient successGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [successGradientStart, successGradientEnd],
  );

  // ── Splash-specific gradient (deep navy background) ──────────────────────
  static const Color splashBg = Color(0xFF0D1B3E);
  static const Color splashBgMid = Color(0xFF0F2347);
  static const Color splashBgLight = Color(0xFF132C55);
  static const Color splashBgLighter = Color(0xFF1A3C6E);
}
