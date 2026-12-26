/// Paleta e peças visuais do app, na mesma linguagem do site (casca nova).
///
/// Situação: verde = em dia, âmbar = pede ação, vermelho = erro ou ação
/// destrutiva, azul = informação, cinza = vazio, marca = destaque do app.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/app_icon.dart';

class AppColors {
  const AppColors._();

  // Marca e superfícies.
  static const Color primary = Color(0xFF10514F);
  static const Color primaryPressed = Color(0xFF0B3D3B);
  static const Color background = Color(0xFFF4F6F8);
  static const Color card = Color(0xFFFFFFFF);

  // Tintas.
  static const Color ink = Color(0xFF0F1B26);
  static const Color inkMid = Color(0xFF3B4A5A);
  static const Color inkWeak = Color(0xFF566474);

  /// Texto de apoio (tinta fraca).
  static const Color muted = inkWeak;

  // Linhas.
  static const Color border = Color(0xFFD3DAE2);
  static const Color borderStrong = Color(0xFFAAB7C4);

  /// Seta de lista (chevron).
  static const Color arrow = Color(0xFF9AA9A6);

  /// Pede ação (vaga, conferir, em andamento).
  static const Color amber = Color(0xFF8A4B08);
  static const Color amberSoft = Color(0xFFFDF0D9);
  static const Color amberLine = Color(0xFFE2B866);

  /// Em dia.
  static const Color green = Color(0xFF14693F);
  static const Color greenSoft = Color(0xFFDCF2E5);

  /// Informação.
  static const Color blue = Color(0xFF17508F);
  static const Color blueSoft = Color(0xFFE2EEFA);

  /// Vazio / sem informação.
  static const Color gray = Color(0xFF3B4A5A);
  static const Color graySoft = Color(0xFFE8EDF2);
  static const Color grayLine = borderStrong;

  /// Só para erro e ação destrutiva (contador também).
  static const Color danger = Color(0xFFA8201A);
  static const Color dangerSoft = Color(0xFFFCE6E4);

  /// Barras e anéis de progresso (âmbar mais forte para ler em gráfico).
  static const Color amberStrong = Color(0xFFD98A00);

  /// Cores dos territórios no mapa e nas listas de território (significado
  /// próprio do mapa; não são cores de situação do app).
  static const Color mapAvailable = Color(0xFF156082);
  static const Color mapInProgress = Color(0xFFB4531F);
  static const Color mapDone = Color(0xFF196B24);

  /// Um tom por dia da semana (domingo a sábado): identificação, não situação.
  static const List<Color> weekdays = <Color>[
    Color(0xFFC2410C),
    Color(0xFF2563EB),
    Color(0xFF059669),
    Color(0xFF7C3AED),
    Color(0xFFD97706),
    Color(0xFFDB2777),
    Color(0xFF0E7490),
  ];

  /// Fundo suave da marca.
  static const Color primarySoft = Color(0xFFE0F0EE);
  static const Color doneSoft = primarySoft;

  /// Sombra de cartão do site.
  static const List<BoxShadow> cardShadow = <BoxShadow>[
    BoxShadow(color: Color(0x12000000), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0A0F1B26), blurRadius: 8, offset: Offset(0, 2)),
  ];
}

/// Tons de situação do app.
enum AppStatusTone { green, amber, red, blue, gray, brand }

/// Texto, fundo e linha de cada tom.
class AppToneColors {
  const AppToneColors(this.fg, this.bg, this.line);

  final Color fg;
  final Color bg;
  final Color line;

  static AppToneColors of(AppStatusTone tone) => switch (tone) {
    AppStatusTone.green => const AppToneColors(
      AppColors.green,
      AppColors.greenSoft,
      Color(0xFFA9D9BD),
    ),
    AppStatusTone.amber => const AppToneColors(
      AppColors.amber,
      AppColors.amberSoft,
      AppColors.amberLine,
    ),
    AppStatusTone.red => const AppToneColors(
      AppColors.danger,
      AppColors.dangerSoft,
      Color(0xFFEDB1AD),
    ),
    AppStatusTone.blue => const AppToneColors(
      AppColors.blue,
      AppColors.blueSoft,
      Color(0xFFAFCBEA),
    ),
    AppStatusTone.gray => const AppToneColors(
      AppColors.gray,
      AppColors.graySoft,
      AppColors.borderStrong,
    ),
    AppStatusTone.brand => const AppToneColors(
      AppColors.primary,
      AppColors.primarySoft,
      Color(0xFFA9CFCB),
    ),
  };
}

/// Pílula de situação (versão antiga; usa os mesmos tons de [AppStatusChip]).
enum AppChipTone { neutral, amber, gray, primary }

class AppChip extends StatelessWidget {
  const AppChip(
    this.label, {
    super.key,
    this.tone = AppChipTone.neutral,
    this.dashed = false,
    this.icon,
    this.svgIcon,
  });

  final String label;
  final AppChipTone tone;
  final bool dashed;
  final IconData? icon;

  /// Ícone do kit ([AppIcons]); tem preferência sobre [icon].
  final String? svgIcon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, line) = switch (tone) {
      AppChipTone.amber => (
        AppColors.amberSoft,
        AppColors.amber,
        AppColors.amberLine,
      ),
      AppChipTone.gray => (
        Colors.transparent,
        AppColors.gray,
        AppColors.grayLine,
      ),
      AppChipTone.primary => (
        AppColors.primarySoft,
        AppColors.primary,
        Colors.transparent,
      ),
      AppChipTone.neutral => (
        AppColors.graySoft,
        AppColors.ink,
        Colors.transparent,
      ),
    };
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: dashed ? null : Border.all(color: line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (svgIcon != null) ...[
            AppIcon(svgIcon!, size: 13, color: fg, strokeWidth: 2),
            const SizedBox(width: 4),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
    if (!dashed) return content;
    return CustomPaint(painter: _DashedPill(line), child: content);
  }
}

class _DashedPill extends CustomPainter {
  _DashedPill(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          Radius.circular(size.height / 2),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) => old.color != color;
}

/// Posição de cada ponto (id -> índice) na lista `spots` do calendário, a mesma
/// ordem do site. Sem o mapa, vale a ordem de aparição.
Map<int, int> spotOrderOf(Iterable<int> idsInOrder) {
  final order = <int, int>{};
  for (final id in idsInOrder) {
    order.putIfAbsent(id, () => order.length);
  }
  return order;
}

/// Índice do selo de um ponto (0 se desconhecido).
int spotBadgeIndex(Map<int, int>? order, int? spotId) =>
    spotId == null ? 0 : (order?[spotId] ?? 0);

/// Selo do ponto: forma + cor (a cor sozinha não distingue os pontos).
class SpotBadge extends StatelessWidget {
  const SpotBadge({super.key, required this.index, this.size = 18});

  /// Posição do ponto na lista de pontos da congregação.
  final int index;
  final double size;

  static const _colors = <Color>[
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFF0E7490),
    Color(0xFFB45309),
    Color(0xFFBE185D),
    Color(0xFF4D7C0F),
  ];
  static const _shapes = <IconData>[
    Icons.circle,
    Icons.change_history_rounded,
    Icons.square_rounded,
    Icons.diamond_rounded,
    Icons.hexagon_rounded,
    Icons.star_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final i = index < 0 ? 0 : index % _colors.length;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _colors[i],
        borderRadius: BorderRadius.circular(size * .3),
      ),
      alignment: Alignment.center,
      child: Icon(_shapes[i], size: size * .56, color: Colors.white),
    );
  }
}

/// Avatar de iniciais.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.initials, {super.key, this.size = 40});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.doneSoft,
      shape: BoxShape.circle,
    ),
    child: Text(
      initials,
      style: TextStyle(
        color: AppColors.primary,
        fontWeight: FontWeight.w800,
        fontSize: size * .34,
      ),
    ),
  );
}

/// Botão "?" que abre a ajuda sob demanda numa folha.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Ajuda',
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    icon: const Icon(Icons.help_outline_rounded),
    onPressed: () => showHelpSheet(context, title: title, message: message),
  );
}

Future<void> showHelpSheet(
  BuildContext context, {
  required String title,
  required String message,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(message, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendi'),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// Tema do app (Material 3) na linguagem do site. Só tema claro.
/// Sem o espaçamento extra do Material: as letras ficam como no site.
TextTheme _tight(TextTheme theme) {
  TextStyle zero(TextStyle? style) =>
      (style ?? const TextStyle()).copyWith(letterSpacing: 0);
  return TextTheme(
    displayLarge: zero(theme.displayLarge),
    displayMedium: zero(theme.displayMedium),
    displaySmall: zero(theme.displaySmall),
    headlineLarge: zero(theme.headlineLarge),
    headlineMedium: zero(theme.headlineMedium),
    headlineSmall: zero(theme.headlineSmall),
    titleLarge: zero(theme.titleLarge),
    titleMedium: zero(theme.titleMedium),
    titleSmall: zero(theme.titleSmall),
    bodyLarge: zero(theme.bodyLarge),
    bodyMedium: zero(theme.bodyMedium),
    bodySmall: zero(theme.bodySmall),
    labelLarge: zero(theme.labelLarge),
    labelMedium: zero(theme.labelMedium),
    labelSmall: zero(theme.labelSmall),
  );
}

ThemeData buildAppTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
        surface: AppColors.card,
      ).copyWith(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        primaryContainer: AppColors.primarySoft,
        onPrimaryContainer: AppColors.primary,
        surface: AppColors.card,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.inkWeak,
        outline: AppColors.borderStrong,
        outlineVariant: AppColors.border,
        error: AppColors.danger,
        onError: Colors.white,
        errorContainer: AppColors.dangerSoft,
        onErrorContainer: AppColors.danger,
        surfaceTint: Colors.transparent,
      );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme
      .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink)
      .copyWith(
        headlineSmall: const TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: AppColors.ink,
        ),
        titleLarge: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
        titleSmall: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
        bodyLarge: const TextStyle(
          fontSize: 16,
          height: 1.35,
          color: AppColors.ink,
        ),
        bodyMedium: const TextStyle(
          fontSize: 14,
          height: 1.35,
          color: AppColors.ink,
        ),
        bodySmall: const TextStyle(
          fontSize: 13,
          height: 1.3,
          color: AppColors.inkWeak,
        ),
        labelLarge: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      );
  final radius12 = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );
  final buttonText = text.labelLarge!.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );
  return base.copyWith(
    textTheme: _tight(text),
    scaffoldBackgroundColor: AppColors.background,
    dividerColor: AppColors.border,
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: Colors.white,
      foregroundColor: AppColors.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      toolbarHeight: 52,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      titleTextStyle: TextStyle(
        color: AppColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      side: const BorderSide(color: AppColors.borderStrong),
      backgroundColor: Colors.white,
      selectedColor: AppColors.primary,
      checkmarkColor: Colors.white,
      labelStyle: const TextStyle(
        color: AppColors.ink,
        fontWeight: FontWeight.w700,
      ),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.primarySoft,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        textStyle: buttonText,
        shape: radius12,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        textStyle: buttonText,
        elevation: 0,
        shape: radius12,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: AppColors.ink,
        backgroundColor: Colors.white,
        textStyle: buttonText,
        side: const BorderSide(color: AppColors.borderStrong),
        shape: radius12,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 44),
        foregroundColor: AppColors.primary,
        textStyle: buttonText,
        shape: radius12,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: AppColors.inkWeak),
      border: field(AppColors.borderStrong),
      enabledBorder: field(AppColors.borderStrong),
      focusedBorder: field(AppColors.primary, 2),
      errorBorder: field(AppColors.danger),
      focusedErrorBorder: field(AppColors.danger, 2),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titleTextStyle: const TextStyle(
        color: AppColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14.5),
      actionTextColor: const Color(0xFF9FE0D6),
      shape: radius12,
    ),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.inkMid),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
    ),
  );
}
