import 'package:flutter/material.dart';

/// Colores del modo CLARO (fijos). Úsalos solo para construir el tema claro.
class AppColorsLight {
  // === MARCA NEGOCIOPRO ===
  // Verde esmeralda NegocioPro — elegante, confiable (modo claro)
  static const Color primary = Color(0xFF0B7A55);
  static const Color primaryLight = Color(0xFF10A372);
  static const Color primaryDark = Color(0xFF065F46);
  static const Color primarySurface = Color(0xFFE7F5EF);

  // Acento dorado — premium, prosperidad
  static const Color accent = Color(0xFFC9952B);
  static const Color accentLight = Color(0xFFE3B65A);
  static const Color accentSurface = Color(0xFFFBF5E8);

  // === FONDOS ===
  static const Color background = Color(0xFFF5F8F6);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFEFF4F1);
  static const Color cardBorder = Color(0xFFE1E9E4);

  // === TEXTOS ===
  static const Color textPrimary = Color(0xFF13231D);
  static const Color textSecondary = Color(0xFF475B53);
  static const Color textMuted = Color(0xFF8A9D95);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // === ESTADOS ===
  static const Color success = Color(0xFF16A34A);
  static const Color successSurface = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSurface = Color(0xFFFEF3C7);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerSurface = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF2563EB);
  static const Color infoSurface = Color(0xFFDBEAFE);

  // === MÓDULOS (color único por sección) ===
  static const Color colorInventario   = Color(0xFF7C5CDB);
  static const Color colorVentas       = Color(0xFF0B7A55);
  static const Color colorClientes     = Color(0xFF0E8FC9);
  static const Color colorFiado        = Color(0xFFDC2F4F);
  static const Color colorApartados    = Color(0xFFE08A12);
  static const Color colorGastos       = Color(0xFF64748B);
  static const Color colorReportes     = Color(0xFF2563EB);
  static const Color colorFidelizacion = Color(0xFFDB2777);
}
/// Paleta oscura de NegocioPro — misma identidad de marca, contraste premium.

/// Colores que CAMBIAN SOLOS entre modo claro y oscuro.
/// Toda la app usa AppColors.x; [oscuro] lo actualiza main.dart según el tema.
class AppColors {
  static bool oscuro = false;

  static Color get primary => oscuro ? AppColorsDark.primary : AppColorsLight.primary;
  static Color get primaryLight => oscuro ? AppColorsDark.primaryLight : AppColorsLight.primaryLight;
  static Color get primaryDark => oscuro ? AppColorsDark.primaryDark : AppColorsLight.primaryDark;
  static Color get primarySurface => oscuro ? AppColorsDark.primarySurface : AppColorsLight.primarySurface;
  static Color get accent => oscuro ? AppColorsDark.accent : AppColorsLight.accent;
  static Color get accentLight => oscuro ? AppColorsDark.accentLight : AppColorsLight.accentLight;
  static Color get accentSurface => oscuro ? AppColorsDark.accentSurface : AppColorsLight.accentSurface;
  static Color get background => oscuro ? AppColorsDark.background : AppColorsLight.background;
  static Color get surface => oscuro ? AppColorsDark.surface : AppColorsLight.surface;
  static Color get surfaceAlt => oscuro ? AppColorsDark.surfaceAlt : AppColorsLight.surfaceAlt;
  static Color get cardBorder => oscuro ? AppColorsDark.cardBorder : AppColorsLight.cardBorder;
  static Color get textPrimary => oscuro ? AppColorsDark.textPrimary : AppColorsLight.textPrimary;
  static Color get textSecondary => oscuro ? AppColorsDark.textSecondary : AppColorsLight.textSecondary;
  static Color get textMuted => oscuro ? AppColorsDark.textMuted : AppColorsLight.textMuted;
  static Color get textOnPrimary => oscuro ? AppColorsDark.textOnPrimary : AppColorsLight.textOnPrimary;
  static Color get success => oscuro ? AppColorsDark.success : AppColorsLight.success;
  static Color get successSurface => oscuro ? AppColorsDark.successSurface : AppColorsLight.successSurface;
  static Color get warning => oscuro ? AppColorsDark.warning : AppColorsLight.warning;
  static Color get warningSurface => oscuro ? AppColorsDark.warningSurface : AppColorsLight.warningSurface;
  static Color get danger => oscuro ? AppColorsDark.danger : AppColorsLight.danger;
  static Color get dangerSurface => oscuro ? AppColorsDark.dangerSurface : AppColorsLight.dangerSurface;
  static Color get info => oscuro ? AppColorsDark.info : AppColorsLight.info;
  static Color get infoSurface => oscuro ? AppColorsDark.infoSurface : AppColorsLight.infoSurface;
  static Color get colorInventario => oscuro ? AppColorsDark.colorInventario : AppColorsLight.colorInventario;
  static Color get colorVentas => oscuro ? AppColorsDark.colorVentas : AppColorsLight.colorVentas;
  static Color get colorClientes => oscuro ? AppColorsDark.colorClientes : AppColorsLight.colorClientes;
  static Color get colorFiado => oscuro ? AppColorsDark.colorFiado : AppColorsLight.colorFiado;
  static Color get colorApartados => oscuro ? AppColorsDark.colorApartados : AppColorsLight.colorApartados;
  static Color get colorGastos => oscuro ? AppColorsDark.colorGastos : AppColorsLight.colorGastos;
  static Color get colorReportes => oscuro ? AppColorsDark.colorReportes : AppColorsLight.colorReportes;
  static Color get colorFidelizacion => oscuro ? AppColorsDark.colorFidelizacion : AppColorsLight.colorFidelizacion;
}

class AppColorsDark {
  // === MARCA (mismos verdes/dorado, ajustados para oscuro) ===
  static const Color primary      = Color(0xFF818CF8);  // más brillante sobre fondo oscuro
  static const Color primaryLight = Color(0xFFA5B4FC);
  static const Color primaryDark  = Color(0xFF4F46E5);
  static const Color primarySurface = Color(0xFF1E1B4B); // verde muy oscuro tenue

  static const Color accent        = Color(0xFFFB923C);
  static const Color accentLight   = Color(0xFFFDBA74);
  static const Color accentSurface = Color(0xFF2A1A0E);

  // === FONDOS ===
  static const Color background  = Color(0xFF0F1020);  // negro verdoso premium
  static const Color surface     = Color(0xFF181A2E);  // tarjetas
  static const Color surfaceAlt  = Color(0xFF1F2238);  // inputs
  static const Color cardBorder  = Color(0xFF2B2E4A);

  // === TEXTOS ===
  static const Color textPrimary   = Color(0xFFECEDF7);
  static const Color textSecondary = Color(0xFFA9ADCB);
  static const Color textMuted     = Color(0xFF6B6F8E);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // === ESTADOS ===
  static const Color success        = Color(0xFF22C55E);
  static const Color successSurface = Color(0xFF0D2A1A);
  static const Color warning        = Color(0xFFF59E0B);
  static const Color warningSurface = Color(0xFF2A1F08);
  static const Color danger         = Color(0xFFEF4444);
  static const Color dangerSurface  = Color(0xFF2A1010);
  static const Color info           = Color(0xFF60A5FA);
  static const Color infoSurface    = Color(0xFF0D1A2E);

  // === MÓDULOS ===
  static const Color colorInventario   = Color(0xFFA78BFA);
  static const Color colorVentas       = Color(0xFF818CF8);
  static const Color colorClientes     = Color(0xFF38BDF8);
  static const Color colorFiado        = Color(0xFFFB7185);
  static const Color colorApartados    = Color(0xFFFB923C);
  static const Color colorGastos       = Color(0xFF94A3B8);
  static const Color colorReportes     = Color(0xFFA5B4FC);
  static const Color colorFidelizacion = Color(0xFFF472B6);
}
