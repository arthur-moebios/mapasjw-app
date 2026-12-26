/// Peças comuns do módulo Casa em casa: situação do cartão, miniatura do
/// traçado, "Último trabalho" e o pedido de posição do aparelho.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../data/mobile_api.dart';
import '../location/location_access.dart';
import '../location/my_location.dart';
import '../location/ui/location_help.dart';
import '../models/follow_up.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';

/// Situação de um cartão de rua nos quatro nomes do site.
enum CardSituation {
  pending('nao_trabalhado', 'Não trabalhado', AppStatusTone.gray),
  inProgress('em_andamento', 'Em andamento', AppStatusTone.amber),
  done('concluido', 'Concluído', AppStatusTone.green),
  unreachable('inatingivel', 'Inatingível', AppStatusTone.red);

  const CardSituation(this.key, this.label, this.tone);

  final String key;
  final String label;
  final AppStatusTone tone;

  /// Aceita as chaves da cobertura e as do detalhe do trabalho.
  static CardSituation fromKey(String? key) => switch (key) {
    'concluido' => CardSituation.done,
    'em_andamento' => CardSituation.inProgress,
    'inatingivel' => CardSituation.unreachable,
    _ => CardSituation.pending,
  };

  /// Situação enviada na lista; servidor antigo (sem `status`): null.
  static CardSituation? fromSummary(StreetCardSummary card) =>
      card.statusKey == null ? null : fromKey(card.statusKey);

  static CardSituation fromCoverage(CoverageState state) => switch (state) {
    CoverageState.done => CardSituation.done,
    CoverageState.inProgress => CardSituation.inProgress,
    CoverageState.pending => CardSituation.pending,
  };

  /// Cor do traçado no mapa e na miniatura.
  Color get lineColor => switch (this) {
    CardSituation.pending => AppColors.mapAvailable,
    CardSituation.inProgress => AppColors.mapInProgress,
    CardSituation.done => AppColors.mapDone,
    CardSituation.unreachable => AppColors.borderStrong,
  };
}

/// Chip de situação ("● Concluído").
class CardSituationChip extends StatelessWidget {
  const CardSituationChip(this.situation, {this.label, super.key});

  final CardSituation situation;
  final String? label;

  @override
  Widget build(BuildContext context) =>
      AppStatusChip(label ?? situation.label, situation.tone, dot: true);
}

/// "1,6 km" (vírgula decimal).
String formatKm(double km) =>
    '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

/// "2026-12-23" (ou com hora) vira "23/12/26"; [full] mantém o ano inteiro.
String? shortDate(String? iso, {bool full = false}) {
  if (iso == null || iso.length < 10) return null;
  final p = iso.substring(0, 10).split('-');
  if (p.length != 3) return null;
  return '${p[2]}/${p[1]}/${full ? p[0] : p[0].substring(2)}';
}

/// Situação, extensão e último trabalho por cartão (vem da cobertura do ano
/// de serviço, que o servidor já calcula). Sem permissão ou sem rede: vazio.
final cardSituationsProvider =
    FutureProvider.autoDispose<Map<int, CoverageCard>>((ref) async {
      try {
        final data = await ref
            .read(mobileAppControllerProvider.notifier)
            .loadCoverage();
        return {for (final card in data.cards) card.cardId: card};
      } on Object {
        return const <int, CoverageCard>{};
      }
    });

/// Detalhe do último trabalho de um cartão.
final cardWorkDetailProvider = FutureProvider.autoDispose
    .family<CardWorkDetail, int>((ref, cardId) async {
      final json = await ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.getJson(
              '/mobile/street-cards/$cardId/work-detail',
              token: token,
              congregationId: cong,
            ),
          );
      return CardWorkDetail.fromJson(json);
    });

/// Miniatura do traçado do cartão na cor da situação.
class StreetShapeThumb extends StatelessWidget {
  const StreetShapeThumb({
    required this.lines,
    required this.color,
    this.size = 64,
    super.key,
  });

  final List<List<LatLng>> lines;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.graySoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: lines.isEmpty
        ? Center(
            child: AppIcon(
              AppIcons.mapa,
              size: size * .4,
              color: AppColors.arrow,
            ),
          )
        : CustomPaint(painter: _ShapePainter(lines, color)),
  );
}

class _ShapePainter extends CustomPainter {
  _ShapePainter(this.lines, this.color);

  final List<List<LatLng>> lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final line in lines) {
      for (final p in line) {
        south = math.min(south, p.latitude);
        north = math.max(north, p.latitude);
        west = math.min(west, p.longitude);
        east = math.max(east, p.longitude);
      }
    }
    if (north < south) return;
    final k = math.cos(((north + south) / 2) * math.pi / 180);
    final w = math.max((east - west) * k, 1e-9);
    final h = math.max(north - south, 1e-9);
    const pad = 9.0;
    final scale = math.min(
      (size.width - pad * 2) / w,
      (size.height - pad * 2) / h,
    );
    final dx = (size.width - w * scale) / 2;
    final dy = (size.height - h * scale) / 2;
    Offset at(LatLng p) => Offset(
      dx + (p.longitude - west) * k * scale,
      dy + (north - p.latitude) * scale,
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final line in lines) {
      if (line.length < 2) continue;
      final path = ui.Path()..moveTo(at(line.first).dx, at(line.first).dy);
      for (final p in line.skip(1)) {
        final o = at(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_ShapePainter old) =>
      old.color != color || old.lines != lines;
}

/// "Último trabalho": quem, quando, observação, progresso e trechos parciais.
class CardWorkDetailBlock extends ConsumerWidget {
  const CardWorkDetailBlock({
    required this.cardId,
    this.flat = false,
    super.key,
  });

  final int cardId;

  /// Sem o cartão em volta (dentro de uma folha).
  final bool flat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(cardWorkDetailProvider(cardId));
    final body = async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.lines(count: 3),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                MobileApi.messageForError(e),
                style: const TextStyle(color: AppColors.inkMid, fontSize: 14),
              ),
            ),
            AppButton.quiet(
              label: 'Tentar de novo',
              onPressed: () => ref.invalidate(cardWorkDetailProvider(cardId)),
            ),
          ],
        ),
      ),
      data: (d) => _Content(detail: d, flat: flat),
    );
    if (flat) return body;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const AppCardHeader('Último trabalho'), body],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.detail, this.flat = false});

  final CardWorkDetail detail;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final last = d.last;
    final situation = CardSituation.fromKey(d.status.key);
    final who = [
      if (last?.by != null) last!.by!,
      if (last?.leader != null) 'dirigente ${last!.leader}',
    ].join(' · ');
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: AppColors.inkWeak,
        ),
      ),
    );
    return Padding(
      padding: flat
          ? const EdgeInsets.fromLTRB(0, 4, 0, 12)
          : const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CardSituationChip(situation, label: d.status.label),
              if (d.times > 0) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    d.times == 1
                        ? '1 vez trabalhado'
                        : '${d.times} vezes trabalhado',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.inkMid,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (d.status.reason != null) ...[
            const SizedBox(height: 6),
            Text(
              d.status.reason!,
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ],
          if (last?.date == null) ...[
            const SizedBox(height: 12),
            const Text(
              'Ainda não há trabalho registrado neste cartão.',
              style: TextStyle(fontSize: 14.5, color: AppColors.inkMid),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              last!.days == null
                  ? (shortDate(last.date!, full: true) ?? last.date!)
                  : '${shortDate(last.date!, full: true) ?? last.date!} · ${last.days == 0
                        ? 'hoje'
                        : last.days == 1
                        ? 'ontem'
                        : 'há ${last.days} dias'}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            if (who.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  who,
                  style: const TextStyle(fontSize: 14, color: AppColors.inkMid),
                ),
              ),
            if (last.note != null) ...[
              label('Observação'),
              Text(
                last.note!,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  color: AppColors.ink,
                ),
              ),
            ],
          ],
          if (d.progressTotal > 0) ...[
            label('Progresso do ciclo'),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: d.progress,
                minHeight: 8,
                color: AppColors.primary,
                backgroundColor: AppColors.graySoft,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              [
                '${d.progressDone} de ${d.progressTotal} ${d.progressTotal == 1 ? 'rua' : 'ruas'}',
                if (d.daysInCycle > 0)
                  '${d.daysInCycle} ${d.daysInCycle == 1 ? 'dia' : 'dias'} no ciclo',
                if (d.startedAt != null)
                  'iniciado em ${shortDate(d.startedAt, full: true)}',
              ].join(' · '),
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ],
          if (d.completedAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Concluído em ${shortDate(d.completedAt, full: true)}${d.completedBy == null ? '' : ' por ${d.completedBy}'}',
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ],
          if (d.partials.isNotEmpty) ...[
            label('Trechos parciais'),
            for (final p in d.partials)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  p.text ??
                      '${p.street}${p.meters == null ? '' : ' · ~${p.meters} m'}${p.date == null ? '' : ' em ${shortDate(p.date, full: true)}'}',
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    color: AppColors.ink,
                  ),
                ),
              ),
          ],
          if (d.lastDates.isNotEmpty) ...[
            label('Últimas datas'),
            Text(
              d.lastDates.map((e) => shortDate(e, full: true) ?? e).join(' · '),
              style: const TextStyle(fontSize: 14, color: AppColors.inkMid),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pede a posição do aparelho; se faltar permissão ou GPS, abre a ajuda do
/// app (resolve e tenta de novo). Devolve null quando não há posição.
Future<LatLng?> askMyPosition(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(myLocationProvider.notifier);
  var issue = await notifier.locate();
  if (issue != LocationIssue.none) {
    if (!context.mounted) return null;
    final solved = await showLocationHelp(context, issue);
    if (!solved) return null;
    issue = await notifier.locate();
    if (issue != LocationIssue.none) return null;
  }
  return ref.read(myLocationProvider).position;
}

/// Ícones extras do módulo (mesmo traço dos do site).
class CasaIcons {
  const CasaIcons._();

  static const enviar =
      '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path><path d="m17 8-5-5-5 5"></path><path d="M12 3v12"></path>';
  static const filtros =
      '<path d="M4 6h10"></path><path d="M18 6h2"></path><circle cx="16" cy="6" r="2"></circle><path d="M4 12h2"></path><path d="M10 12h10"></path><circle cx="8" cy="12" r="2"></circle><path d="M4 18h10"></path><path d="M18 18h2"></path><circle cx="16" cy="18" r="2"></circle>';
  static const ordem =
      '<path d="m3 16 4 4 4-4"></path><path d="M7 20V4"></path><path d="m21 8-4-4-4 4"></path><path d="M17 4v16"></path>';
  static const navegar =
      '<polygon points="3 11 22 2 13 21 11 13 3 11"></polygon>';
  static const alvo =
      '<circle cx="12" cy="12" r="10"></circle><circle cx="12" cy="12" r="6"></circle><circle cx="12" cy="12" r="2"></circle>';
}

/// Campo de busca no padrão do app (altura 48, raio 12, limpar no fim).
class CasaSearchField extends StatefulWidget {
  const CasaSearchField({
    required this.hint,
    required this.onChanged,
    this.fieldKey,
    this.compact = false,
    super.key,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;

  /// Mais baixo, para ficar em cima do mapa.
  final bool compact;

  @override
  State<CasaSearchField> createState() => _CasaSearchFieldState();
}

class _CasaSearchFieldState extends State<CasaSearchField> {
  final TextEditingController _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: widget.fieldKey,
    controller: _c,
    textInputAction: TextInputAction.search,
    onChanged: (v) {
      setState(() {});
      widget.onChanged(v);
    },
    decoration: InputDecoration(
      hintText: widget.hint,
      isDense: widget.compact,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: widget.compact ? 11 : 14,
      ),
      prefixIcon: const Padding(
        padding: EdgeInsets.only(left: 14, right: 8),
        child: AppIcon(AppIcons.busca, size: 20, color: AppColors.inkWeak),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
      suffixIcon: _c.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Limpar busca',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () {
                _c.clear();
                setState(() {});
                widget.onChanged('');
              },
              icon: const AppIcon(
                AppIcons.fechar,
                size: 18,
                color: AppColors.inkWeak,
                strokeWidth: 2.2,
              ),
            ),
    ),
  );
}

/// Botão quadrado de 48 (filtros) com contador de filtros ativos.
class CasaSquareButton extends StatelessWidget {
  const CasaSquareButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.badge = 0,
    super.key,
  });

  final String tooltip;
  final String icon;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: tooltip,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: badge > 0 ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: badge > 0 ? AppColors.primary : AppColors.borderStrong,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            AppIcon(icon, size: 22, color: AppColors.ink),
            if (badge > 0)
              Positioned(top: -6, right: -6, child: AppCountBadge(badge)),
          ],
        ),
      ),
    ),
  );
}
