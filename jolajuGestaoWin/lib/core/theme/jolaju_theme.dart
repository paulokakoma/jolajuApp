// -----------------------------------------------------------------------------
// Jolaju Design System — Material 3
// Versão 1.0 · 2026-12-07
//
// Como usar:
//   MaterialApp(
//     theme: JolajuTheme.light(),
//     darkTheme: JolajuTheme.dark(),
//     themeMode: ThemeMode.system,
//   )
//
// Windows (densidade compacta):
//   theme: JolajuTheme.desktopDensity(JolajuTheme.light()),
//   darkTheme: JolajuTheme.desktopDensity(JolajuTheme.dark()),
//
// Sem dependências externas. Requer Flutter 3.27+ (WidgetStateProperty,
// ColorScheme com surfaceContainer*, CardThemeData, DialogThemeData).
// Se o projeto importar `package:material_ui/material_ui.dart`, trocar o import
// abaixo por esse pacote; as APIs usadas são as mesmas.
// -----------------------------------------------------------------------------

import 'package:material_ui/material_ui.dart';

/// Cores primitivas e de marca da Jolaju.
/// Extraídas do logo oficial; ver docs/design/README.md.
abstract final class JolajuColors {
  // Marca
  static const Color primary = Color(0xFF0B63E5);
  static const Color primaryHover = Color(0xFF0A57CC);
  static const Color primaryPressed = Color(0xFF084BB3);
  static const Color primaryContainer = Color(0xFFE3EDFF);
  static const Color onPrimaryContainer = Color(0xFF08245C);
  static const Color brandDeep = Color(0xFF071C4A);
  static const Color brandDeepAlt = Color(0xFF0A2A78);
  static const Color aqua = Color(0xFF06C0FA);
  static const Color aquaInk = Color(0xFF0A739C);
  static const Color aquaContainer = Color(0xFFDDF4FC);
  static const Color onAquaContainer = Color(0xFF063B4E);

  // Superfícies claras
  static const Color canvas = Color(0xFFF5F8FC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFFAFCFF);
  static const Color surfaceSunken = Color(0xFFEEF3F9);
  static const Color surfaceContainer = Color(0xFFE9F0F8);
  static const Color surfaceContainerHigh = Color(0xFFDFE9F4);
  static const Color surfaceContainerHighest = Color(0xFFD4E1F0);

  // Bordas
  static const Color borderSubtle = Color(0xFFE1E9F2);
  static const Color borderDefault = Color(0xFFC9D6E5);
  static const Color borderStrong = Color(0xFFA9BACE);

  // Texto
  static const Color textStrong = Color(0xFF0B1B33);
  static const Color textBody = Color(0xFF334155);
  static const Color textMuted = Color(0xFF5A6B82);
  static const Color textDisabled = Color(0xFF8A99AB);
  static const Color textLink = Color(0xFF0A57CC);

  // Semântica clara
  static const Color success = Color(0xFF15803D);
  static const Color successContainer = Color(0xFFDCFCE7);
  static const Color successBorder = Color(0xFFA7E3BC);
  static const Color successStrong = Color(0xFF14532D);

  static const Color warning = Color(0xFFB45309);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color warningBorder = Color(0xFFF5D48A);
  static const Color warningStrong = Color(0xFF78350F);

  static const Color danger = Color(0xFFB91C1C);
  static const Color dangerContainer = Color(0xFFFEE2E2);
  static const Color dangerBorder = Color(0xFFF5B5B5);
  static const Color dangerStrong = Color(0xFF7F1D1D);

  static const Color info = Color(0xFF0369A1);
  static const Color infoContainer = Color(0xFFE0F2FE);
  static const Color infoBorder = Color(0xFFA8D8F5);
  static const Color infoStrong = Color(0xFF0C4A6E);

  static const Color neutral = Color(0xFF475569);
  static const Color neutralContainer = Color(0xFFEEF2F7);
  static const Color neutralBorder = Color(0xFFCBD5E1);
  static const Color neutralStrong = Color(0xFF1E293B);

  // Semântica escura
  static const Color darkPrimary = Color(0xFF6EA8FF);
  static const Color darkPrimaryHover = Color(0xFF8AB8FF);
  static const Color darkPrimaryPressed = Color(0xFF5B96E8);
  static const Color darkOnPrimary = Color(0xFF06122A);
  static const Color darkPrimaryContainer = Color(0xFF14366E);
  static const Color darkOnPrimaryContainer = Color(0xFFD6E4FF);
  static const Color darkAqua = Color(0xFF4FD1F0);
  static const Color darkAquaContainer = Color(0xFF0B3A48);
  static const Color darkOnAquaContainer = Color(0xFFC8F3FF);

  static const Color darkCanvas = Color(0xFF080D17);
  static const Color darkSurface = Color(0xFF0E1526);
  static const Color darkSurfaceSubtle = Color(0xFF121B2D);
  static const Color darkSurfaceSunken = Color(0xFF0A1120);
  static const Color darkSurfaceContainer = Color(0xFF162238);
  static const Color darkSurfaceContainerHigh = Color(0xFF1C2A42);
  static const Color darkSurfaceContainerHighest = Color(0xFF223350);

  static const Color darkBorderSubtle = Color(0xFF24334A);
  static const Color darkBorderDefault = Color(0xFF34455F);
  static const Color darkBorderStrong = Color(0xFF4A5D78);

  static const Color darkTextStrong = Color(0xFFE6EDF7);
  static const Color darkTextBody = Color(0xFFC3D0E2);
  static const Color darkTextMuted = Color(0xFF93A4BC);
  static const Color darkTextDisabled = Color(0xFF617187);

  static const Color darkSuccess = Color(0xFF4ADE80);
  static const Color darkSuccessContainer = Color(0xFF0F3320);
  static const Color darkSuccessBorder = Color(0xFF1F6B3C);
  static const Color darkSuccessStrong = Color(0xFFBBF7D0);

  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color darkWarningContainer = Color(0xFF3A2A08);
  static const Color darkWarningBorder = Color(0xFF7A5A12);
  static const Color darkWarningStrong = Color(0xFFFEF3C7);

  static const Color darkDanger = Color(0xFFF87171);
  static const Color darkDangerContainer = Color(0xFF3B1215);
  static const Color darkDangerBorder = Color(0xFF7A2A2E);
  static const Color darkDangerStrong = Color(0xFFFEE2E2);

  static const Color darkInfo = Color(0xFF60A5FA);
  static const Color darkInfoContainer = Color(0xFF102A4C);
  static const Color darkInfoBorder = Color(0xFF24538C);
  static const Color darkInfoStrong = Color(0xFFDBEAFE);

  static const Color darkNeutral = Color(0xFFA9BACF);
  static const Color darkNeutralContainer = Color(0xFF1C2A42);
  static const Color darkNeutralBorder = Color(0xFF3A4A62);
  static const Color darkNeutralStrong = Color(0xFFE2E8F0);

  /// Gradiente de marca. Usar apenas em hero de login/dashboard.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandDeep, brandDeepAlt, primary],
    stops: [0.0, 0.48, 1.0],
  );

  static const LinearGradient brandGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF050B16), Color(0xFF0A1B3D), Color(0xFF14366E)],
    stops: [0.0, 0.48, 1.0],
  );
}

/// Escala de espaçamento (px / dp).
abstract final class JolajuSpacing {
  static const double x0 = 0;
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x10 = 40;
  static const double x12 = 48;
  static const double x16 = 64;
  static const double x20 = 80;
}

/// Raios de canto.
abstract final class JolajuRadius {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double pill = 999;

  static const BorderRadius allXs = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius allSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius allMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius allLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius allXl = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius allXxl = BorderRadius.all(Radius.circular(xxl));
  static const BorderRadius allPill = BorderRadius.all(Radius.circular(pill));
}

/// Tamanhos de componentes e layout.
abstract final class JolajuSizes {
  static const double sidebarExpanded = 248;
  static const double sidebarCollapsed = 80;
  static const double rail = 80;
  static const double topbar = 64;
  static const double appbarMobile = 56;
  static const double bottomNav = 80;
  static const double actionBar = 56;
  static const double filterBar = 56;
  static const double contentMax = 1440;

  /// Menor área útil suportada (portáteis de 1280×720 / 1366×768).
  /// Igual ao limite nativo da janela (macOS e Windows).
  static const double minWindowWidth = 1024;
  static const double minWindowHeight = 640;

  /// Abaixo desta largura a barra lateral fica recolhida automaticamente.
  static const double sidebarAutoCollapse = 1200;
  static const double formMax = 640;
  static const double formTwoColumnMax = 960;
  static const double proseMax = 680;
  static const double dialogSm = 400;
  static const double dialogMd = 560;
  static const double dialogLg = 720;

  static const double tableRow = 48;
  static const double tableRowDense = 44;
  static const double listItemDesktop = 56;
  static const double listItemMobile = 68;
  static const double controlDesktop = 40;
  static const double controlMobile = 52;
  static const double minTouchAndroid = 48;
  static const double minTouchWindows = 32;
  static const double logoLockupMin = 120;
}

/// Sombras com tinta azul. Não usar preto puro.
abstract final class JolajuShadows {
  static const List<BoxShadow> level1 = [
    BoxShadow(color: Color(0x0F0B1B33), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0A0B1B33), blurRadius: 3, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> level2 = [
    BoxShadow(color: Color(0x140B1B33), blurRadius: 4, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x0F0B1B33), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static const List<BoxShadow> level3 = [
    BoxShadow(color: Color(0x1F0B1B33), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x140B1B33), blurRadius: 6, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> level4 = [
    BoxShadow(color: Color(0x2E0B1B33), blurRadius: 48, offset: Offset(0, 16)),
  ];
}

/// Famílias tipográficas. A fonte de texto é a do sistema; os códigos
/// legíveis (`CLI-000214`, `ENT-000414`) usam mono.
abstract final class JolajuTypography {
  static const String monoFamily = 'Consolas';
  static const List<String> monoFallback = [
    'Roboto Mono',
    'SF Mono',
    'Menlo',
    'monospace',
  ];

  /// Estilo `mono` (13/20, 500) sobre [base].
  static TextStyle? code(TextStyle? base) => base?.copyWith(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 13,
    height: 20 / 13,
    fontWeight: FontWeight.w500,
  );
}

/// Cores semânticas que não cabem no ColorScheme.
/// Ler com `JolajuTokens.of(context)`.
@immutable
class JolajuTokens extends ThemeExtension<JolajuTokens> {
  const JolajuTokens({
    required this.primaryHover,
    required this.primaryPressed,
    required this.aqua,
    required this.aquaInk,
    required this.aquaContainer,
    required this.onAquaContainer,
    required this.canvas,
    required this.surfaceSunken,
    required this.surfaceSubtle,
    required this.surfaceContainerHigh,
    required this.borderSubtle,
    required this.borderDefault,
    required this.borderStrong,
    required this.textStrong,
    required this.textBody,
    required this.textMuted,
    required this.textDisabled,
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.danger,
    required this.onDanger,
    required this.dangerContainer,
    required this.onDangerContainer,
    required this.info,
    required this.onInfo,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.neutral,
    required this.neutralContainer,
    required this.focusRing,
    required this.shadow,
  });

  final Color primaryHover;
  final Color primaryPressed;
  final Color aqua;
  final Color aquaInk;
  final Color aquaContainer;
  final Color onAquaContainer;

  final Color canvas;
  final Color surfaceSunken;
  final Color surfaceSubtle;
  final Color surfaceContainerHigh;

  final Color borderSubtle;
  final Color borderDefault;
  final Color borderStrong;

  final Color textStrong;
  final Color textBody;
  final Color textMuted;
  final Color textDisabled;

  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;

  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  final Color danger;
  final Color onDanger;
  final Color dangerContainer;
  final Color onDangerContainer;

  final Color info;
  final Color onInfo;
  final Color infoContainer;
  final Color onInfoContainer;

  final Color neutral;
  final Color neutralContainer;

  final Color focusRing;
  final Color shadow;

  static JolajuTokens of(BuildContext context) {
    final tokens = Theme.of(context).extension<JolajuTokens>();
    assert(tokens != null, 'JolajuTokens não está registado no ThemeData.');
    return tokens!;
  }

  @override
  JolajuTokens copyWith({
    Color? primaryHover,
    Color? primaryPressed,
    Color? aqua,
    Color? aquaInk,
    Color? aquaContainer,
    Color? onAquaContainer,
    Color? canvas,
    Color? surfaceSunken,
    Color? surfaceSubtle,
    Color? surfaceContainerHigh,
    Color? borderSubtle,
    Color? borderDefault,
    Color? borderStrong,
    Color? textStrong,
    Color? textBody,
    Color? textMuted,
    Color? textDisabled,
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? danger,
    Color? onDanger,
    Color? dangerContainer,
    Color? onDangerContainer,
    Color? info,
    Color? onInfo,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? neutral,
    Color? neutralContainer,
    Color? focusRing,
    Color? shadow,
  }) {
    return JolajuTokens(
      primaryHover: primaryHover ?? this.primaryHover,
      primaryPressed: primaryPressed ?? this.primaryPressed,
      aqua: aqua ?? this.aqua,
      aquaInk: aquaInk ?? this.aquaInk,
      aquaContainer: aquaContainer ?? this.aquaContainer,
      onAquaContainer: onAquaContainer ?? this.onAquaContainer,
      canvas: canvas ?? this.canvas,
      surfaceSunken: surfaceSunken ?? this.surfaceSunken,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceContainerHigh: surfaceContainerHigh ?? this.surfaceContainerHigh,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderDefault: borderDefault ?? this.borderDefault,
      borderStrong: borderStrong ?? this.borderStrong,
      textStrong: textStrong ?? this.textStrong,
      textBody: textBody ?? this.textBody,
      textMuted: textMuted ?? this.textMuted,
      textDisabled: textDisabled ?? this.textDisabled,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      onDangerContainer: onDangerContainer ?? this.onDangerContainer,
      info: info ?? this.info,
      onInfo: onInfo ?? this.onInfo,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      neutral: neutral ?? this.neutral,
      neutralContainer: neutralContainer ?? this.neutralContainer,
      focusRing: focusRing ?? this.focusRing,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  JolajuTokens lerp(ThemeExtension<JolajuTokens>? other, double t) {
    if (other is! JolajuTokens) return this;
    return JolajuTokens(
      primaryHover: Color.lerp(primaryHover, other.primaryHover, t)!,
      primaryPressed: Color.lerp(primaryPressed, other.primaryPressed, t)!,
      aqua: Color.lerp(aqua, other.aqua, t)!,
      aquaInk: Color.lerp(aquaInk, other.aquaInk, t)!,
      aquaContainer: Color.lerp(aquaContainer, other.aquaContainer, t)!,
      onAquaContainer: Color.lerp(onAquaContainer, other.onAquaContainer, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, other.surfaceSunken, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfaceContainerHigh: Color.lerp(
        surfaceContainerHigh,
        other.surfaceContainerHigh,
        t,
      )!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderDefault: Color.lerp(borderDefault, other.borderDefault, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textStrong: Color.lerp(textStrong, other.textStrong, t)!,
      textBody: Color.lerp(textBody, other.textBody, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer: Color.lerp(
        successContainer,
        other.successContainer,
        t,
      )!,
      onSuccessContainer: Color.lerp(
        onSuccessContainer,
        other.onSuccessContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      onWarningContainer: Color.lerp(
        onWarningContainer,
        other.onWarningContainer,
        t,
      )!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      onDangerContainer: Color.lerp(
        onDangerContainer,
        other.onDangerContainer,
        t,
      )!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      onInfoContainer: Color.lerp(onInfoContainer, other.onInfoContainer, t)!,
      neutral: Color.lerp(neutral, other.neutral, t)!,
      neutralContainer: Color.lerp(
        neutralContainer,
        other.neutralContainer,
        t,
      )!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}

/// Tema oficial da Jolaju.
abstract final class JolajuTheme {
  // ---------------------------------------------------------------------------
  // ColorScheme
  // ---------------------------------------------------------------------------

  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: JolajuColors.primary,
    onPrimary: Colors.white,
    primaryContainer: JolajuColors.primaryContainer,
    onPrimaryContainer: JolajuColors.onPrimaryContainer,
    secondary: JolajuColors.aquaInk,
    onSecondary: Colors.white,
    secondaryContainer: JolajuColors.aquaContainer,
    onSecondaryContainer: JolajuColors.onAquaContainer,
    tertiary: Color(0xFF4F46E5),
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xFFE7E9FF),
    onTertiaryContainer: Color(0xFF1E1B4B),
    error: JolajuColors.danger,
    onError: Colors.white,
    errorContainer: JolajuColors.dangerContainer,
    onErrorContainer: JolajuColors.dangerStrong,
    surface: JolajuColors.surface,
    onSurface: JolajuColors.textStrong,
    surfaceContainerLowest: JolajuColors.surfaceSubtle,
    surfaceContainerLow: JolajuColors.surfaceSunken,
    surfaceContainer: JolajuColors.surfaceContainer,
    surfaceContainerHigh: JolajuColors.surfaceContainerHigh,
    surfaceContainerHighest: JolajuColors.surfaceContainerHighest,
    onSurfaceVariant: JolajuColors.textBody,
    outline: JolajuColors.borderStrong,
    outlineVariant: JolajuColors.borderSubtle,
    shadow: JolajuColors.textStrong,
    scrim: Color(0x7A071428),
    inverseSurface: JolajuColors.textStrong,
    onInverseSurface: JolajuColors.canvas,
    inversePrimary: Color(0xFF8AB8FF),
    surfaceTint: Colors.transparent,
  );

  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: JolajuColors.darkPrimary,
    onPrimary: JolajuColors.darkOnPrimary,
    primaryContainer: JolajuColors.darkPrimaryContainer,
    onPrimaryContainer: JolajuColors.darkOnPrimaryContainer,
    secondary: JolajuColors.darkAqua,
    onSecondary: Color(0xFF04212B),
    secondaryContainer: JolajuColors.darkAquaContainer,
    onSecondaryContainer: JolajuColors.darkOnAquaContainer,
    tertiary: Color(0xFFA5B4FC),
    onTertiary: Color(0xFF1E1B4B),
    tertiaryContainer: Color(0xFF2E2A68),
    onTertiaryContainer: Color(0xFFE7E9FF),
    error: JolajuColors.darkDanger,
    onError: Color(0xFF2A0606),
    errorContainer: JolajuColors.darkDangerContainer,
    onErrorContainer: JolajuColors.darkDangerStrong,
    surface: JolajuColors.darkSurface,
    onSurface: JolajuColors.darkTextStrong,
    surfaceContainerLowest: JolajuColors.darkSurfaceSunken,
    surfaceContainerLow: JolajuColors.darkSurfaceSubtle,
    surfaceContainer: JolajuColors.darkSurfaceContainer,
    surfaceContainerHigh: JolajuColors.darkSurfaceContainerHigh,
    surfaceContainerHighest: JolajuColors.darkSurfaceContainerHighest,
    onSurfaceVariant: JolajuColors.darkTextBody,
    outline: JolajuColors.darkBorderStrong,
    outlineVariant: JolajuColors.darkBorderSubtle,
    shadow: Colors.black,
    scrim: Color(0xA3000000),
    inverseSurface: JolajuColors.darkTextStrong,
    onInverseSurface: JolajuColors.darkOnPrimary,
    inversePrimary: JolajuColors.primary,
    surfaceTint: Colors.transparent,
  );

  static const JolajuTokens lightTokens = JolajuTokens(
    primaryHover: JolajuColors.primaryHover,
    primaryPressed: JolajuColors.primaryPressed,
    aqua: JolajuColors.aqua,
    aquaInk: JolajuColors.aquaInk,
    aquaContainer: JolajuColors.aquaContainer,
    onAquaContainer: JolajuColors.onAquaContainer,
    canvas: JolajuColors.canvas,
    surfaceSunken: JolajuColors.surfaceSunken,
    surfaceSubtle: JolajuColors.surfaceSubtle,
    surfaceContainerHigh: JolajuColors.surfaceContainerHigh,
    borderSubtle: JolajuColors.borderSubtle,
    borderDefault: JolajuColors.borderDefault,
    borderStrong: JolajuColors.borderStrong,
    textStrong: JolajuColors.textStrong,
    textBody: JolajuColors.textBody,
    textMuted: JolajuColors.textMuted,
    textDisabled: JolajuColors.textDisabled,
    success: JolajuColors.success,
    onSuccess: Colors.white,
    successContainer: JolajuColors.successContainer,
    onSuccessContainer: JolajuColors.successStrong,
    warning: JolajuColors.warning,
    onWarning: Colors.white,
    warningContainer: JolajuColors.warningContainer,
    onWarningContainer: JolajuColors.warningStrong,
    danger: JolajuColors.danger,
    onDanger: Colors.white,
    dangerContainer: JolajuColors.dangerContainer,
    onDangerContainer: JolajuColors.dangerStrong,
    info: JolajuColors.info,
    onInfo: Colors.white,
    infoContainer: JolajuColors.infoContainer,
    onInfoContainer: JolajuColors.infoStrong,
    neutral: JolajuColors.neutral,
    neutralContainer: JolajuColors.neutralContainer,
    focusRing: JolajuColors.primary,
    shadow: JolajuColors.textStrong,
  );

  static const JolajuTokens darkTokens = JolajuTokens(
    primaryHover: JolajuColors.darkPrimaryHover,
    primaryPressed: JolajuColors.darkPrimaryPressed,
    aqua: JolajuColors.darkAqua,
    aquaInk: JolajuColors.darkAqua,
    aquaContainer: JolajuColors.darkAquaContainer,
    onAquaContainer: JolajuColors.darkOnAquaContainer,
    canvas: JolajuColors.darkCanvas,
    surfaceSunken: JolajuColors.darkSurfaceSunken,
    surfaceSubtle: JolajuColors.darkSurfaceSubtle,
    surfaceContainerHigh: JolajuColors.darkSurfaceContainerHigh,
    borderSubtle: JolajuColors.darkBorderSubtle,
    borderDefault: JolajuColors.darkBorderDefault,
    borderStrong: JolajuColors.darkBorderStrong,
    textStrong: JolajuColors.darkTextStrong,
    textBody: JolajuColors.darkTextBody,
    textMuted: JolajuColors.darkTextMuted,
    textDisabled: JolajuColors.darkTextDisabled,
    success: JolajuColors.darkSuccess,
    onSuccess: Color(0xFF052E16),
    successContainer: JolajuColors.darkSuccessContainer,
    onSuccessContainer: JolajuColors.darkSuccessStrong,
    warning: JolajuColors.darkWarning,
    onWarning: Color(0xFF3A2A08),
    warningContainer: JolajuColors.darkWarningContainer,
    onWarningContainer: JolajuColors.darkWarningStrong,
    danger: JolajuColors.darkDanger,
    onDanger: Color(0xFF3B1215),
    dangerContainer: JolajuColors.darkDangerContainer,
    onDangerContainer: JolajuColors.darkDangerStrong,
    info: JolajuColors.darkInfo,
    onInfo: Color(0xFF102A4C),
    infoContainer: JolajuColors.darkInfoContainer,
    onInfoContainer: JolajuColors.darkInfoStrong,
    neutral: JolajuColors.darkNeutral,
    neutralContainer: JolajuColors.darkNeutralContainer,
    focusRing: JolajuColors.darkPrimary,
    shadow: Colors.black,
  );

  // ---------------------------------------------------------------------------
  // API pública
  // ---------------------------------------------------------------------------

  static ThemeData light() => _build(lightScheme, lightTokens);

  static ThemeData dark() => _build(darkScheme, darkTokens);

  /// Densidade para Windows: controlos mais baixos, topbar 64, foco visível.
  static ThemeData desktopDensity(ThemeData base) {
    final compact = base.copyWith(
      visualDensity: VisualDensity.compact,
      appBarTheme: base.appBarTheme.copyWith(toolbarHeight: JolajuSizes.topbar),
      iconButtonTheme: IconButtonThemeData(
        style: base.iconButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(32, 32)),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        constraints: const BoxConstraints(minHeight: 40),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x2 + 2,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: JolajuSpacing.x4),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: base.elevatedButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(48, 36)),
        ),
      ),
      listTileTheme: base.listTileTheme.copyWith(
        minVerticalPadding: JolajuSpacing.x1,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x1,
        ),
      ),
      // Linhas de 48 px (`row`); o cabeçalho fica em 44 px (`row-dense`).
      dataTableTheme: base.dataTableTheme.copyWith(
        headingRowHeight: JolajuSizes.tableRowDense,
        dataRowMinHeight: JolajuSizes.tableRowDense,
        dataRowMaxHeight: JolajuSizes.tableRow,
      ),
    );
    return compact;
  }

  // ---------------------------------------------------------------------------
  // Construção
  // ---------------------------------------------------------------------------

  static ThemeData _build(ColorScheme scheme, JolajuTokens tokens) {
    final isDark = scheme.brightness == Brightness.dark;
    final textTheme = _textTheme(scheme, tokens);
    final focusColor = tokens.focusRing;

    OutlineInputBorder inputBorder(Color color, double width) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.md),
          borderSide: BorderSide(color: color, width: width),
        );

    final buttonTextStyle = textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.canvas,
      canvasColor: tokens.canvas,
      dividerColor: tokens.borderSubtle,
      disabledColor: tokens.textDisabled,
      primaryColor: scheme.primary,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: <ThemeExtension<dynamic>>[tokens],
      textTheme: textTheme,
      iconTheme: IconThemeData(color: tokens.textMuted, size: 24),
      primaryIconTheme: IconThemeData(color: scheme.onPrimary, size: 24),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: tokens.textStrong,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: JolajuSpacing.x4,
        toolbarHeight: JolajuSizes.appbarMobile,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: tokens.textStrong,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: tokens.textBody, size: 24),
        actionsIconTheme: IconThemeData(color: tokens.textBody, size: 24),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: tokens.shadow,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.lg),
          side: BorderSide(color: tokens.borderSubtle),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? tokens.surfaceSunken : scheme.surface,
        isDense: false,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x3 + 2,
        ),
        border: inputBorder(tokens.borderDefault, 1),
        enabledBorder: inputBorder(tokens.borderDefault, 1),
        focusedBorder: inputBorder(focusColor, 2),
        errorBorder: inputBorder(tokens.danger, 1.4),
        focusedErrorBorder: inputBorder(tokens.danger, 2),
        disabledBorder: inputBorder(tokens.borderSubtle, 1),
        labelStyle: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        floatingLabelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.primary,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.textMuted.withValues(alpha: 0.8),
        ),
        errorStyle: textTheme.bodySmall?.copyWith(
          color: tokens.danger,
          fontWeight: FontWeight.w500,
        ),
        helperStyle: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        prefixIconColor: tokens.textMuted,
        suffixIconColor: tokens.textMuted,
        iconColor: tokens.textMuted,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              disabledBackgroundColor: scheme.primary.withValues(alpha: 0.38),
              disabledForegroundColor: scheme.onPrimary.withValues(alpha: 0.72),
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(
                horizontal: JolajuSpacing.x5,
                vertical: JolajuSpacing.x3,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(JolajuRadius.md),
              ),
              textStyle: buttonTextStyle,
              tapTargetSize: MaterialTapTargetSize.padded,
            ).copyWith(
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return scheme.onPrimary.withValues(alpha: 0.16);
                }
                if (states.contains(WidgetState.hovered)) {
                  return scheme.onPrimary.withValues(alpha: 0.08);
                }
                return null;
              }),
            ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.primary.withValues(alpha: 0.38),
          disabledForegroundColor: scheme.onPrimary.withValues(alpha: 0.72),
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: JolajuSpacing.x5,
            vertical: JolajuSpacing.x3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JolajuRadius.md),
          ),
          textStyle: buttonTextStyle,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              foregroundColor: scheme.primary,
              disabledForegroundColor: tokens.textDisabled,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(
                horizontal: JolajuSpacing.x5,
                vertical: JolajuSpacing.x3,
              ),
              side: BorderSide(color: tokens.borderDefault),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(JolajuRadius.md),
              ),
              textStyle: buttonTextStyle,
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: focusColor, width: 2);
                }
                if (states.contains(WidgetState.disabled)) {
                  return BorderSide(color: tokens.borderSubtle);
                }
                return BorderSide(color: tokens.borderDefault);
              }),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          disabledForegroundColor: tokens.textDisabled,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(
            horizontal: JolajuSpacing.x3,
            vertical: JolajuSpacing.x2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JolajuRadius.sm),
          ),
          textStyle: buttonTextStyle,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: tokens.textBody,
          disabledForegroundColor: tokens.textDisabled,
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.all(JolajuSpacing.x2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JolajuRadius.sm),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        highlightElevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.lg),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceSunken,
        selectedColor: scheme.primaryContainer,
        disabledColor: tokens.surfaceSunken.withValues(alpha: 0.6),
        labelStyle: textTheme.labelMedium?.copyWith(color: tokens.textBody),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onPrimaryContainer,
        ),
        side: BorderSide(color: tokens.borderSubtle),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x2,
          vertical: JolajuSpacing.x1,
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x1),
        showCheckmark: true,
        checkmarkColor: scheme.primary,
        elevation: 0,
        pressElevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: tokens.shadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.xl),
          side: BorderSide(color: tokens.borderSubtle),
        ),
        titleTextStyle: textTheme.headlineSmall?.copyWith(
          color: tokens.textStrong,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.textBody,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          JolajuSpacing.x5,
          0,
          JolajuSpacing.x5,
          JolajuSpacing.x4,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        actionTextColor: scheme.inversePrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.md),
        ),
        insetPadding: const EdgeInsets.all(JolajuSpacing.x4),
        showCloseIcon: false,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: scheme.surface,
        modalBarrierColor: scheme.scrim,
        elevation: 0,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(JolajuRadius.xl),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        dragHandleColor: tokens.borderStrong,
        dragHandleSize: const Size(32, 4),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: JolajuSizes.bottomNav,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.lg),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.primary, size: 24);
          }
          return IconThemeData(color: tokens.textMuted, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            color: selected ? scheme.primary : tokens.textMuted,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        elevation: 0,
        minWidth: JolajuSizes.rail,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.md),
        ),
        useIndicator: true,
        selectedIconTheme: IconThemeData(color: scheme.primary, size: 24),
        unselectedIconTheme: IconThemeData(color: tokens.textMuted, size: 24),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: tokens.textMuted,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: tokens.textMuted,
        textColor: tokens.textStrong,
        titleTextStyle: textTheme.titleSmall?.copyWith(
          color: tokens.textStrong,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: tokens.textMuted,
        ),
        leadingAndTrailingTextStyle: textTheme.bodySmall?.copyWith(
          color: tokens.textMuted,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x2,
        ),
        minVerticalPadding: JolajuSpacing.x2,
        minLeadingWidth: 24,
        horizontalTitleGap: JolajuSpacing.x3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.md),
        ),
        selectedColor: scheme.primary,
        selectedTileColor: scheme.primaryContainer,
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(
          isDark ? tokens.surfaceContainerHigh : scheme.surfaceContainerLow,
        ),
        dataRowColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primaryContainer;
          }
          if (states.contains(WidgetState.hovered)) {
            return tokens.surfaceContainerHigh;
          }
          return scheme.surface;
        }),
        headingTextStyle: textTheme.labelSmall?.copyWith(
          color: tokens.textMuted,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
        dataTextStyle: textTheme.bodyMedium?.copyWith(color: tokens.textBody),
        dividerThickness: 1,
        horizontalMargin: JolajuSpacing.x4,
        columnSpacing: JolajuSpacing.x6,
        headingRowHeight: 44,
        dataRowMinHeight: JolajuSizes.tableRowDense,
        dataRowMaxHeight: JolajuSizes.tableRow,
        checkboxHorizontalMargin: JolajuSpacing.x4,
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: tokens.borderSubtle),
          borderRadius: BorderRadius.circular(JolajuRadius.lg),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: tokens.textMuted,
        labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: textTheme.labelLarge,
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: tokens.borderSubtle,
        overlayColor: WidgetStatePropertyAll(
          scheme.primary.withValues(alpha: 0.06),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(JolajuRadius.sm),
        ),
        textStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onInverseSurface,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x2,
          vertical: JolajuSpacing.x1 + 2,
        ),
        waitDuration: const Duration(milliseconds: 500),
        showDuration: const Duration(seconds: 4),
        preferBelow: true,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: tokens.borderSubtle,
        circularTrackColor: tokens.borderSubtle,
        linearMinHeight: 6,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.textDisabled;
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return tokens.borderStrong;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.surfaceSunken;
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return tokens.surfaceContainerHigh;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return tokens.borderDefault;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.surfaceSunken;
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
        side: BorderSide(color: tokens.borderStrong, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.xs),
        ),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: textTheme.bodyMedium?.copyWith(color: tokens.textStrong),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: isDark ? tokens.surfaceSunken : scheme.surface,
          border: inputBorder(tokens.borderDefault, 1),
          enabledBorder: inputBorder(tokens.borderDefault, 1),
          focusedBorder: inputBorder(focusColor, 2),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(tokens.surfaceSunken),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        textStyle: WidgetStatePropertyAll(
          textTheme.bodyMedium?.copyWith(color: tokens.textStrong),
        ),
        hintStyle: WidgetStatePropertyAll(
          textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        ),
        constraints: const BoxConstraints(minHeight: 48, maxHeight: 56),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: JolajuSpacing.x4),
        ),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: focusColor, width: 2);
          }
          return BorderSide(color: tokens.borderSubtle);
        }),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JolajuRadius.md),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shadowColor: tokens.shadow,
        textStyle: textTheme.bodyMedium?.copyWith(color: tokens.textStrong),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.md),
          side: BorderSide(color: tokens.borderSubtle),
        ),
      ),
      bannerTheme: MaterialBannerThemeData(
        backgroundColor: tokens.infoContainer,
        surfaceTintColor: Colors.transparent,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.onInfoContainer,
        ),
        leadingPadding: const EdgeInsets.only(
          left: JolajuSpacing.x4,
          right: JolajuSpacing.x3,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x3,
        ),
        dividerColor: Colors.transparent,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.primary,
        textColor: scheme.onPrimary,
        textStyle: textTheme.labelSmall?.copyWith(
          color: scheme.onPrimary,
          fontWeight: FontWeight.w700,
        ),
        smallSize: 8,
        largeSize: 20,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.24),
        selectionHandleColor: scheme.primary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          tokens.borderStrong.withValues(alpha: 0.9),
        ),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
        thickness: const WidgetStatePropertyAll(8),
        radius: const Radius.circular(4),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
        thumbVisibility: const WidgetStatePropertyAll(false),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JolajuRadius.xl),
          side: BorderSide(color: tokens.borderSubtle),
        ),
        headerBackgroundColor: scheme.primaryContainer,
        headerForegroundColor: scheme.onPrimaryContainer,
        todayForegroundColor: WidgetStatePropertyAll(scheme.primary),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          if (states.contains(WidgetState.disabled)) {
            return tokens.textDisabled;
          }
          return tokens.textBody;
        }),
        yearForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return tokens.textBody;
        }),
      ),
      hoverColor: scheme.primary.withValues(alpha: 0.06),
      focusColor: scheme.primary.withValues(alpha: 0.12),
      highlightColor: scheme.primary.withValues(alpha: 0.08),
      splashColor: scheme.primary.withValues(alpha: 0.10),
    );
  }

  // ---------------------------------------------------------------------------
  // Tipografia
  // ---------------------------------------------------------------------------

  static TextTheme _textTheme(ColorScheme scheme, JolajuTokens tokens) {
    final strong = tokens.textStrong;
    final body = tokens.textBody;
    final muted = tokens.textMuted;

    return TextTheme(
      displayLarge: TextStyle(
        fontSize: 40,
        height: 1.2,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        color: strong,
      ),
      displayMedium: TextStyle(
        fontSize: 36,
        height: 1.22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: strong,
      ),
      displaySmall: TextStyle(
        fontSize: 32,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: strong,
      ),
      headlineLarge: TextStyle(
        fontSize: 32,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: strong,
      ),
      headlineMedium: TextStyle(
        fontSize: 28,
        height: 1.29,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: strong,
      ),
      headlineSmall: TextStyle(
        fontSize: 24,
        height: 1.33,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
        color: strong,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.4,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: strong,
      ),
      titleMedium: TextStyle(
        fontSize: 18,
        height: 1.44,
        fontWeight: FontWeight.w600,
        color: strong,
      ),
      titleSmall: TextStyle(
        fontSize: 16,
        height: 1.5,
        fontWeight: FontWeight.w600,
        color: strong,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.5,
        fontWeight: FontWeight.w400,
        color: body,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.57,
        fontWeight: FontWeight.w400,
        color: body,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.33,
        fontWeight: FontWeight.w400,
        color: muted,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 1.43,
        fontWeight: FontWeight.w600,
        color: strong,
      ),
      labelMedium: TextStyle(
        fontSize: 13,
        height: 1.38,
        fontWeight: FontWeight.w600,
        color: body,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.27,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: muted,
      ),
    );
  }
}
