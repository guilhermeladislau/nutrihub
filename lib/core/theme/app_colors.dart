import 'package:material_ui/material_ui.dart';

/// Paleta oficial "Painel Tabular de Embarque" do NutriHub.
///
/// Modo Escuro ("Concourse Slate") prioriza leitura rapida em academia/noite;
/// Modo Claro ("Daylight Aluminium") atende leitura em cozinha iluminada.
/// Cores de estado nutricional e fila offline sao estritamente nao-punitivas.
abstract final class AppColors {
  // Superficies Modo Escuro (Concourse Slate)
  static const Color darkBackground = Color(0xFF14171A);
  static const Color darkSurface = Color(0xFF1C2026);
  static const Color darkSurfaceRecessed = Color(0xFF101215);
  static const Color darkFlapTop = Color(0xFF191D23);
  static const Color darkFlapBottom = Color(0xFF0E1115);
  static const Color darkSurfaceElevated = Color(0xFF242A32);
  static const Color darkOutline = Color(0xFF2E3640);
  static const Color darkOutlineStrong = Color(0xFF424D5B);
  static const Color darkTextPrimary = Color(0xFFF5F4EF);
  static const Color darkTextSecondary = Color(0xFF9AA4B2);

  // Superficies Modo Claro (Daylight Aluminium)
  static const Color lightBackground = Color(0xFFECEBE6);
  static const Color lightSurface = Color(0xFFF7F6F2);
  static const Color lightSurfaceRecessed = Color(0xFFE2E0D8);
  static const Color lightFlapTop = Color(0xFFECEAE2);
  static const Color lightFlapBottom = Color(0xFFDDDAD0);
  static const Color lightSurfaceElevated = Color(0xFFFFFFFF);
  static const Color lightOutline = Color(0xFFCFCBC0);
  static const Color lightOutlineStrong = Color(0xFF9E998C);
  static const Color lightTextPrimary = Color(0xFF15181C);
  static const Color lightTextSecondary = Color(0xFF4B535E);

  // Acentos & Lampadas de Sinalizacao (nao-punitivas, >=4.5:1 em ambos os modos)
  static const Color balancedZone = Color(0xFF10B981);
  static const Color balancedZoneLight = Color(0xFF065F46);
  static const Color gentleAdjustment = Color(0xFFF59E0B);
  static const Color gentleAdjustmentLight = Color(0xFF92400E);
  static const Color hydrationBlue = Color(0xFF38BDF8);
  static const Color hydrationBlueLight = Color(0xFF075985);
  static const Color streakViolet = Color(0xFFA78BFA);
  static const Color streakVioletLight = Color(0xFF5B21B6);

  // Compatibilidade com referencias de cor esmeralda
  static const Color primaryEmerald = balancedZone;
  static const Color primaryEmeraldDark = balancedZoneLight;
  static const Color primaryEmeraldSoft = Color(0xFF34D399);

  // Reservado estritamente para acoes destrutivas irreversiveis (ex.: excluir conta)
  static const Color destructiveAction = Color(0xFFDC2626);
}

/// Tokens semanticos do Painel Tabular de Embarque para resolver Light/Dark.
@immutable
class ConcourseThemeTokens extends ThemeExtension<ConcourseThemeTokens> {
  const ConcourseThemeTokens({
    required this.recessedCell,
    required this.flapTop,
    required this.flapBottom,
    required this.panelSurface,
    required this.railSurface,
    required this.ruleColor,
    required this.strongRuleColor,
    required this.signalEmerald,
    required this.signalAmber,
    required this.signalCyan,
    required this.hingeLine,
  });

  final Color recessedCell;
  final Color flapTop;
  final Color flapBottom;
  final Color panelSurface;
  final Color railSurface;
  final Color ruleColor;
  final Color strongRuleColor;
  final Color signalEmerald;
  final Color signalAmber;
  final Color signalCyan;
  final Color hingeLine;

  static const ConcourseThemeTokens dark = ConcourseThemeTokens(
    recessedCell: AppColors.darkSurfaceRecessed,
    flapTop: AppColors.darkFlapTop,
    flapBottom: AppColors.darkFlapBottom,
    panelSurface: AppColors.darkSurface,
    railSurface: AppColors.darkSurfaceRecessed,
    ruleColor: AppColors.darkOutline,
    strongRuleColor: AppColors.darkOutlineStrong,
    signalEmerald: AppColors.balancedZone,
    signalAmber: AppColors.gentleAdjustment,
    signalCyan: AppColors.hydrationBlue,
    hingeLine: Color(0xFF060708),
  );

  static const ConcourseThemeTokens light = ConcourseThemeTokens(
    recessedCell: AppColors.lightSurfaceRecessed,
    flapTop: AppColors.lightFlapTop,
    flapBottom: AppColors.lightFlapBottom,
    panelSurface: AppColors.lightSurface,
    railSurface: AppColors.lightSurfaceElevated,
    ruleColor: AppColors.lightOutline,
    strongRuleColor: AppColors.lightOutlineStrong,
    signalEmerald: AppColors.balancedZoneLight,
    signalAmber: AppColors.gentleAdjustmentLight,
    signalCyan: AppColors.hydrationBlueLight,
    hingeLine: Color(0xFF8C877A),
  );

  static ConcourseThemeTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<ConcourseThemeTokens>();
    if (ext != null) {
      return ext;
    }
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  ConcourseThemeTokens copyWith({
    Color? recessedCell,
    Color? flapTop,
    Color? flapBottom,
    Color? panelSurface,
    Color? railSurface,
    Color? ruleColor,
    Color? strongRuleColor,
    Color? signalEmerald,
    Color? signalAmber,
    Color? signalCyan,
    Color? hingeLine,
  }) {
    return ConcourseThemeTokens(
      recessedCell: recessedCell ?? this.recessedCell,
      flapTop: flapTop ?? this.flapTop,
      flapBottom: flapBottom ?? this.flapBottom,
      panelSurface: panelSurface ?? this.panelSurface,
      railSurface: railSurface ?? this.railSurface,
      ruleColor: ruleColor ?? this.ruleColor,
      strongRuleColor: strongRuleColor ?? this.strongRuleColor,
      signalEmerald: signalEmerald ?? this.signalEmerald,
      signalAmber: signalAmber ?? this.signalAmber,
      signalCyan: signalCyan ?? this.signalCyan,
      hingeLine: hingeLine ?? this.hingeLine,
    );
  }

  @override
  ConcourseThemeTokens lerp(
    covariant ThemeExtension<ConcourseThemeTokens>? other,
    double t,
  ) {
    if (other is! ConcourseThemeTokens) {
      return this;
    }
    return ConcourseThemeTokens(
      recessedCell: Color.lerp(recessedCell, other.recessedCell, t)!,
      flapTop: Color.lerp(flapTop, other.flapTop, t)!,
      flapBottom: Color.lerp(flapBottom, other.flapBottom, t)!,
      panelSurface: Color.lerp(panelSurface, other.panelSurface, t)!,
      railSurface: Color.lerp(railSurface, other.railSurface, t)!,
      ruleColor: Color.lerp(ruleColor, other.ruleColor, t)!,
      strongRuleColor: Color.lerp(strongRuleColor, other.strongRuleColor, t)!,
      signalEmerald: Color.lerp(signalEmerald, other.signalEmerald, t)!,
      signalAmber: Color.lerp(signalAmber, other.signalAmber, t)!,
      signalCyan: Color.lerp(signalCyan, other.signalCyan, t)!,
      hingeLine: Color.lerp(hingeLine, other.hingeLine, t)!,
    );
  }
}
