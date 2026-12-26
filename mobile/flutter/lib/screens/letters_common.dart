/// Peças compartilhadas do módulo Cartas: situação do condomínio, anel de
/// progresso, distância até a pessoa e pedido da posição.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../location/distance.dart';
import '../location/my_location.dart';
import '../location/ui/location_help.dart';
import '../models/mobile_models.dart';
import '../ui/ui.dart';

/// Ícones do módulo que o kit ainda não tem (mesmo traço do site).
class LetterIcons {
  const LetterIcons._();

  static const String predio =
      '<path d="M4 21V5a1 1 0 0 1 1-1h8a1 1 0 0 1 1 1v16"></path>'
      '<path d="M14 10h5a1 1 0 0 1 1 1v10"></path><path d="M3 21h18"></path>'
      '<path d="M8 8h2"></path><path d="M8 12h2"></path><path d="M8 16h2"></path>';
  static const String cadeado =
      '<rect x="5" y="11" width="14" height="10" rx="2"></rect>'
      '<path d="M8 11V7a4 4 0 0 1 8 0v4"></path>';
  static const String ordenar =
      '<path d="M7 4v16"></path><path d="m3 16 4 4 4-4"></path>'
      '<path d="M17 20V4"></path><path d="m13 8 4-4 4 4"></path>';
  static const String campanha =
      '<path d="m3 11 18-5v12L3 14v-3z"></path>'
      '<path d="M11.6 16.8a3 3 0 1 1-5.8-1.6"></path>';
}

extension CondominiumSituationView on CondominiumSituation {
  String get label => switch (this) {
    CondominiumSituation.notStarted => 'Não iniciado',
    CondominiumSituation.inProgress => 'Em andamento',
    CondominiumSituation.done => 'Concluído',
    CondominiumSituation.blocked => 'Bloqueado',
  };

  AppStatusTone get tone => switch (this) {
    CondominiumSituation.notStarted => AppStatusTone.gray,
    CondominiumSituation.inProgress => AppStatusTone.amber,
    CondominiumSituation.done => AppStatusTone.green,
    CondominiumSituation.blocked => AppStatusTone.red,
  };

  /// Cor do anel, da barra e do marcador (mesma regra do mapa do site).
  Color get color => switch (this) {
    CondominiumSituation.notStarted => AppColors.inkWeak,
    CondominiumSituation.inProgress => AppColors.mapInProgress,
    CondominiumSituation.done => AppColors.mapDone,
    CondominiumSituation.blocked => AppColors.danger,
  };
}

/// Quantos condomínios há em cada situação.
Map<CondominiumSituation, int> countBySituation(
  Iterable<CondominiumSummary> items,
) {
  final counts = {for (final s in CondominiumSituation.values) s: 0};
  for (final item in items) {
    counts[item.situation] = counts[item.situation]! + 1;
  }
  return counts;
}

/// Comparação "natural": 2 vem antes de 10 e 12.001 antes de 12.010.
int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final pb = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < math.min(pa.length, pb.length); i++) {
    final x = pa[i];
    final y = pb[i];
    final nx = int.tryParse(x);
    final ny = int.tryParse(y);
    final c = nx != null && ny != null ? nx.compareTo(ny) : x.compareTo(y);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// Mesma cor de situação, escurecida o bastante para ler texto sobre o tom
/// claro do apartamento.
Color readableOnTint(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness(math.min(hsl.lightness, .27)).toColor();
}

String normalizeLetterSearch(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[áàâãä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[íìîï]'), 'i')
    .replaceAll(RegExp('[óòôõö]'), 'o')
    .replaceAll(RegExp('[úùûü]'), 'u')
    .replaceAll('ç', 'c')
    .trim();

/// Anel de progresso com a porcentagem no meio.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    required this.percent,
    required this.color,
    this.size = 56,
    super.key,
  });

  final int? percent;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final value = ((percent ?? 0).clamp(0, 100)) / 100;
    return Semantics(
      label: percent == null ? 'Sem progresso' : '$percent por cento',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(value, color),
          child: Center(
            child: Text(
              percent == null ? '—' : '$percent%',
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.graySoft;
    canvas.drawCircle(arc.center, arc.width / 2, track);
    if (value <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(arc, -math.pi / 2, 2 * math.pi * value, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

/// Barra fina de progresso (raio total, fundo cinza).
class ProgressBar extends StatelessWidget {
  const ProgressBar({required this.value, required this.color, super.key});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: LinearProgressIndicator(
      value: value.clamp(0, 1).toDouble(),
      minHeight: 8,
      color: color,
      backgroundColor: AppColors.graySoft,
    ),
  );
}

/// Distância em texto curto ("350 m"), ou null sem posição.
String? shortDistance(LatLng? me, LatLng? to) {
  if (me == null || to == null) return null;
  return formatDistance(distanceBetween(me, to));
}

/// Pede a posição da pessoa (a folha de ajuda cuida de permissão e GPS).
/// Devolve a posição ou null.
Future<LatLng?> askMyLocation(BuildContext context, WidgetRef ref) async {
  if (!await ensureLocation(context, ref)) return null;
  await ref.read(myLocationProvider.notifier).locate();
  return ref.read(myLocationProvider).position;
}

/// Campo de busca do módulo: branco, raio 12, linha forte, lupa e limpar.
class LetterSearchField extends StatelessWidget {
  const LetterSearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 15.5, color: AppColors.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 15, color: AppColors.inkWeak),
        filled: true,
        fillColor: Colors.white,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: const Padding(
          padding: EdgeInsets.all(13),
          child: AppIcon(AppIcons.busca, size: 20, color: AppColors.inkWeak),
        ),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Limpar busca',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                  icon: const AppIcon(
                    AppIcons.fechar,
                    size: 18,
                    color: AppColors.inkWeak,
                  ),
                ),
        ),
        border: border(AppColors.borderStrong),
        enabledBorder: border(AppColors.borderStrong),
        focusedBorder: border(AppColors.primary, 1.6),
      ),
    );
  }
}
