/// Peças visuais comuns ao "Meu grupo" e ao "Onde foi trabalhado?": mapa de
/// ruas, legenda, cartão, linha de rua e campo de observação.
library;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../../location/ui/app_map.dart';
import '../../ui/ui.dart';
import '../street_segment/segment_math.dart';
import 'work_models.dart';

/// Uma rua a desenhar no mapa.
class WorkMapStreet {
  const WorkMapStreet({
    required this.id,
    required this.lines,
    required this.visual,
    this.segmentLines = const <StreetLine>[],
    this.segmentLinesBefore = const <StreetLine>[],
    this.name,
    this.onTap,
    this.highlighted = false,
  });

  final String id;
  final List<StreetLine> lines;
  final StreetVisual visual;

  /// Trechos feitos agora (verde sobre a rua).
  final List<StreetLine> segmentLines;

  /// Trechos feitos antes (verde mais claro sobre a rua).
  final List<StreetLine> segmentLinesBefore;
  final String? name;
  final VoidCallback? onTap;
  final bool highlighted;
}

Color workStreetColor(StreetVisual visual) => switch (visual) {
  StreetVisual.here => AppColors.mapDone,
  StreetVisual.before => AppColors.mapDone.withValues(alpha: .45),
  StreetVisual.none => AppColors.inkWeak.withValues(alpha: .85),
};

List<gm.LatLng> _pts(StreetLine line) =>
    line.map(toMap).toList(growable: false);

/// Linhas do mapa: base por estado (toque marca/desmarca) e trechos por cima.
Set<gm.Polyline> buildWorkPolylines(List<WorkMapStreet> streets) {
  final out = <gm.Polyline>{};
  for (final s in streets) {
    for (var i = 0; i < s.lines.length; i++) {
      if (s.lines[i].length < 2) continue;
      out.add(
        gm.Polyline(
          polylineId: gm.PolylineId('r-${s.id}-$i'),
          points: _pts(s.lines[i]),
          color: workStreetColor(s.visual),
          width: s.highlighted ? 10 : (s.visual == StreetVisual.here ? 8 : 5),
          zIndex: s.visual == StreetVisual.here ? 2 : 1,
          consumeTapEvents: s.onTap != null,
          onTap: s.onTap,
        ),
      );
    }
    var n = 0;
    for (final line in s.segmentLinesBefore) {
      if (line.length < 2) continue;
      out.add(
        gm.Polyline(
          polylineId: gm.PolylineId('tb-${s.id}-${n++}'),
          points: _pts(line),
          color: AppColors.mapDone.withValues(alpha: .6),
          width: 9,
          zIndex: 3,
          consumeTapEvents: s.onTap != null,
          onTap: s.onTap,
        ),
      );
    }
    for (final line in s.segmentLines) {
      if (line.length < 2) continue;
      out.add(
        gm.Polyline(
          polylineId: gm.PolylineId('tq-${s.id}-${n++}'),
          points: _pts(line),
          color: AppColors.mapDone,
          width: 9,
          zIndex: 4,
          consumeTapEvents: s.onTap != null,
          onTap: s.onTap,
        ),
      );
    }
  }
  return out;
}

/// Mapa das ruas com cantos arredondados e altura fixa.
class WorkStreetMap extends StatelessWidget {
  const WorkStreetMap({
    required this.streets,
    required this.center,
    this.fitTo = const <LatLng>[],
    this.markers = const <gm.Marker>{},
    this.controller,
    this.height = 300,
    super.key,
  });

  final List<WorkMapStreet> streets;
  final LatLng center;
  final List<LatLng> fitTo;
  final Set<gm.Marker> markers;
  final AppMapController? controller;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.graySoft,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: AppMap(
        initialTarget: center,
        fitTo: fitTo,
        controller: controller,
        polylines: buildWorkPolylines(streets),
        markers: markers,
      ),
    ),
  );
}

/// Legenda do mapa: texto pequeno com o tracinho da cor; quebra de linha.
class WorkLegend extends StatelessWidget {
  const WorkLegend({this.hereLabel = 'Nesta saída', super.key});

  final String hereLabel;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 14,
    runSpacing: 6,
    children: [
      _LegendItem(AppColors.inkWeak.withValues(alpha: .85), 'Não trabalhada'),
      _LegendItem(AppColors.mapDone, hereLabel),
      _LegendItem(AppColors.mapDone.withValues(alpha: .45), 'Trabalhada antes'),
      const _LegendItem(AppColors.mapDone, 'Só um trecho', overGray: true),
    ],
  );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem(this.color, this.label, {this.overGray = false});

  final Color color;
  final String label;
  final bool overGray;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          width: 20,
          height: 4,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: overGray ? 11 : 1,
                child: ColoredBox(color: color),
              ),
              if (overGray)
                Expanded(
                  flex: 9,
                  child: ColoredBox(
                    color: AppColors.inkWeak.withValues(alpha: .85),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.inkMid,
        ),
      ),
    ],
  );
}

/// Chip de trecho gravado ou escolhido: "Trecho ~220 m ✕".
class WorkSegmentChip {
  const WorkSegmentChip({required this.label, this.onRemove, this.tone});

  final String label;
  final VoidCallback? onRemove;
  final AppStatusTone? tone;
}

/// Caixa de marcar no estilo do app.
class WorkCheckbox extends StatelessWidget {
  const WorkCheckbox({required this.checked, this.locked = false, super.key});

  final bool checked;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final fill = checked
        ? (locked ? AppColors.arrow : AppColors.primary)
        : Colors.white;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: checked ? fill : AppColors.borderStrong,
          width: 1.8,
        ),
      ),
      alignment: Alignment.center,
      child: checked
          ? const AppIcon(
              AppIcons.check,
              size: 17,
              color: Colors.white,
              strokeWidth: 2.6,
            )
          : null,
    );
  }
}

/// Linha de rua: caixa de marcar, nome inteiro (quebra em duas linhas), situação
/// embaixo e "Só um trecho".
class WorkStreetRow extends StatelessWidget {
  const WorkStreetRow({
    required this.cardId,
    required this.index,
    required this.name,
    required this.marked,
    this.locked = false,
    this.dateLabel,
    this.infoLabel,
    this.lockedLabel,
    this.segments = const <WorkSegmentChip>[],
    this.canAddSegment = true,
    this.onToggle,
    this.onSegment,
    this.highlighted = false,
    super.key,
  });

  final int cardId;
  final int index;
  final String name;
  final bool marked;
  final bool locked;

  /// "Antes 07/12".
  final String? dateLabel;
  final String? infoLabel;
  final String? lockedLabel;
  final List<WorkSegmentChip> segments;
  final bool canAddSegment;
  final VoidCallback? onToggle;
  final VoidCallback? onSegment;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final showSegmentButton = !locked && onSegment != null && canAddSegment;
    // À direita da rua quando cabe; embaixo em tela estreita ou texto grande.
    final side =
        showSegmentButton &&
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(10) <= 11.5;
    final segmentButton = showSegmentButton
        ? _SegmentButton(
            key: ValueKey('grupo-trecho-$cardId-$index'),
            label: segments.isEmpty ? 'Só um trecho' : 'Outro trecho',
            onTap: onSegment!,
          )
        : null;
    return Semantics(
      container: true,
      child: InkWell(
        key: ValueKey('grupo-rua-$cardId-$index'),
        onTap: locked ? null : onToggle,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          color: marked
              ? AppColors.greenSoft.withValues(alpha: .55)
              : (highlighted ? AppColors.graySoft : null),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            crossAxisAlignment: side
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: WorkCheckbox(checked: marked || locked, locked: locked),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: AppColors.ink,
                      ),
                    ),
                    if (dateLabel != null ||
                        infoLabel != null ||
                        lockedLabel != null ||
                        segments.isNotEmpty ||
                        (showSegmentButton && !side))
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (dateLabel != null)
                              AppStatusChip(dateLabel!, AppStatusTone.green),
                            if (lockedLabel != null)
                              AppStatusChip(lockedLabel!, AppStatusTone.gray),
                            if (infoLabel != null)
                              AppStatusChip(infoLabel!, AppStatusTone.gray),
                            for (var i = 0; i < segments.length; i++)
                              _SegmentChip(
                                segments[i],
                                locked: locked,
                                keyValue: 'trecho-chip-$cardId-$index-$i',
                              ),
                            if (!side) ?segmentButton,
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (side) ...[const SizedBox(width: 8), ?segmentButton],
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(999),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Center(
        widthFactor: 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.borderStrong),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ),
    ),
  );
}

class _SegmentChip extends StatelessWidget {
  const _SegmentChip(this.chip, {required this.locked, required this.keyValue});

  final WorkSegmentChip chip;
  final bool locked;
  final String keyValue;

  @override
  Widget build(BuildContext context) {
    final tone = chip.tone ?? AppStatusTone.amber;
    final c = AppToneColors.of(tone);
    final removable = chip.onRemove != null && !locked;
    return InkWell(
      key: ValueKey(keyValue),
      onTap: removable ? chip.onRemove : null,
      borderRadius: BorderRadius.circular(999),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: removable ? 44 : 0),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    chip.label,
                    style: TextStyle(
                      color: c.fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (removable) ...[
                  const SizedBox(width: 6),
                  AppIcon(
                    AppIcons.fechar,
                    size: 14,
                    color: c.fg,
                    strokeWidth: 2.4,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cartão de rua: cabeçalho (código, nome, "3/5", situação), linhas e rodapé.
class WorkCardShell extends StatelessWidget {
  const WorkCardShell({
    required this.title,
    required this.rows,
    this.subtitle,
    this.countLabel,
    this.chips = const <Widget>[],
    this.onHeaderTap,
    this.footer,
    this.expanded = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? countLabel;
  final List<Widget> chips;
  final VoidCallback? onHeaderTap;
  final List<Widget> rows;
  final Widget? footer;
  final bool expanded;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
      boxShadow: AppColors.cardShadow,
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onHeaderTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        if (subtitle != null && subtitle!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.inkMid,
                              ),
                            ),
                          ),
                        if (chips.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: chips,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (countLabel != null) ...[
                    const SizedBox(width: 8),
                    AppStatusChip(countLabel!, AppStatusTone.gray),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (expanded && rows.isNotEmpty) ...[
          const Divider(height: 1, color: AppColors.border),
          for (var i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i < rows.length - 1)
              const Divider(height: 1, color: AppColors.border),
          ],
        ],
        ?(expanded ? footer : null),
      ],
    ),
  );
}

/// Observação do cartão.
class WorkNoteField extends StatelessWidget {
  const WorkNoteField({
    required this.controller,
    this.enabled = true,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    child: TextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      minLines: 1,
      maxLines: 3,
      maxLength: 500,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Observação deste cartão (opcional)',
        counterText: '',
      ),
    ),
  );
}

/// Centro e pontos de um conjunto de ruas (mapa abre enquadrado nelas).
({LatLng center, List<LatLng> points}) workBounds(
  Iterable<List<StreetLine>> streets, {
  LatLng? extra,
}) {
  final points = <LatLng>[
    for (final lines in streets)
      for (final line in lines) ...line,
    ?extra,
  ];
  if (points.isEmpty) {
    return (center: const LatLng(-22.45, -43.1), points: points);
  }
  return (center: points[points.length ~/ 2], points: points);
}

/// Marcador simples (local da saída) com o nome na bolha.
gm.Marker gmMarker(String id, LatLng at, String title) => gm.Marker(
  markerId: gm.MarkerId(id),
  position: toMap(at),
  infoWindow: gm.InfoWindow(title: title),
);
