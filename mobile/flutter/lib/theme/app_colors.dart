/// Paleta e peças visuais do app, na mesma linguagem do site (visual novo).
///
/// Situação: preenchido é neutro, "pede ação" é âmbar, vazio é cinza e o
/// vermelho fica só para erro e ação destrutiva.
library;

import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF10514F);
  static const Color background = Color(0xFFF4F6F5);
  static const Color card = Colors.white;
  static const Color border = Color(0xFFE2E8E6);
  static const Color ink = Color(0xFF1B2826);
  static const Color muted = Color(0xFF5E6E6A);

  /// Pede ação (vaga, conferir, em andamento).
  static const Color amber = Color(0xFF8A5A00);
  static const Color amberSoft = Color(0xFFFBEFD9);
  static const Color amberLine = Color(0xFFE2B866);

  /// Vazio / sem informação.
  static const Color gray = Color(0xFF6B7773);
  static const Color graySoft = Color(0xFFECEFEE);
  static const Color grayLine = Color(0xFFC9D1CE);

  /// Só para erro e ação destrutiva.
  static const Color danger = Color(0xFFB3261E);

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

  /// Preenchido: neutro (tinta escura sobre fundo suave).
  static const Color doneSoft = Color(0xFFE3EEEC);
}

/// Pílula de situação.
enum AppChipTone { neutral, amber, gray, primary }

class AppChip extends StatelessWidget {
  const AppChip(
    this.label, {
    super.key,
    this.tone = AppChipTone.neutral,
    this.dashed = false,
    this.icon,
  });

  final String label;
  final AppChipTone tone;
  final bool dashed;
  final IconData? icon;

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
        AppColors.doneSoft,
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
          if (icon != null) ...[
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

/// Tema do app (Material 3) na linguagem do site.
ThemeData buildAppTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
        surface: AppColors.card,
      ).copyWith(
        primary: AppColors.primary,
        primaryContainer: AppColors.doneSoft,
        onPrimaryContainer: AppColors.primary,
        error: AppColors.danger,
      );
  final pill = StadiumBorder(side: BorderSide(color: AppColors.border));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: AppColors.ink,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      side: const BorderSide(color: AppColors.border),
      backgroundColor: Colors.white,
      selectedColor: AppColors.doneSoft,
      checkmarkColor: AppColors.primary,
      labelStyle: const TextStyle(
        color: AppColors.ink,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.doneSoft,
      elevation: 2,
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
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
  );
}
