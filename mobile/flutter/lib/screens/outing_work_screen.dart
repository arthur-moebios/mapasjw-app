import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../features/street_segment/segment_math.dart';
import '../features/street_segment/street_segment_screen.dart';
import '../features/street_work/work_models.dart';
import '../features/street_work/work_widgets.dart';
import '../location/ui/app_map.dart';
import '../models/outing_work.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _dateLabel(String key) {
  final p = key.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : key;
}

/// "Onde foi trabalhado?" depois da saída: mapa com as ruas coloridas por
/// cartão e seleção POR RUA. Todas as ruas de um cartão concluem o cartão;
/// marcar só algumas registra o dia e deixa o cartão em andamento.
/// Retorna true quando algo foi salvo.
Future<bool?> showOutingWorkScreen(
  BuildContext context, {
  required int outingId,
  required String month,
  required bool canSave,
}) => Navigator.of(context).push<bool>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) =>
        OutingWorkScreen(outingId: outingId, month: month, canSave: canSave),
  ),
);

/// Registro rápido de trabalho direto num cartão de rua em aberto (sem saída):
/// a mesma tela de mapa do "Onde foi trabalhado?", alimentada por outra fonte.
/// Retorna true quando algo foi salvo.
Future<bool?> showCardWorkScreen(
  BuildContext context, {
  required int cardId,
  required bool canSave,
}) => Navigator.of(context).push<bool>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => OutingWorkScreen(
      outingId: 0,
      month: '',
      canSave: canSave,
      title: 'Registrar trabalho',
      loader: (ref) => ref
          .read(mobileAppControllerProvider.notifier)
          .loadCardWorkCandidates(cardId),
      saver: (ref, payload) => ref
          .read(mobileAppControllerProvider.notifier)
          .saveCardWork(cardId, payload),
    ),
  ),
);

class OutingWorkScreen extends ConsumerStatefulWidget {
  const OutingWorkScreen({
    required this.outingId,
    required this.month,
    required this.canSave,
    this.title = 'Onde foi trabalhado?',
    this.loader,
    this.saver,
    super.key,
  });

  final int outingId;
  final String month;
  final bool canSave;
  final String title;

  /// Fonte alternativa dos candidatos (padrão: a saída `outingId`).
  final Future<OutingWorkData> Function(WidgetRef ref)? loader;

  /// Gravação alternativa (padrão: o registro da saída `outingId`).
  final Future<OutingWorkResult> Function(
    WidgetRef ref,
    Map<String, Object?> payload,
  )?
  saver;

  @override
  ConsumerState<OutingWorkScreen> createState() => _OutingWorkScreenState();
}

class _OutingWorkScreenState extends ConsumerState<OutingWorkScreen> {
  OutingWorkData? _data;
  OutingWorkSelection? _selection;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  String _date = _dateKey(DateTime.now());
  int? _focusedCardId;
  final _collapsed = <int>{};
  final _expandedByUser = <int>{};
  final _notes = <int, TextEditingController>{};
  final _map = AppMapController();

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_load);
  }

  @override
  void dispose() {
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loader = widget.loader;
      final data = loader != null
          ? await loader(ref)
          : await ref
                .read(mobileAppControllerProvider.notifier)
                .loadOutingWorkCandidates(widget.outingId);
      if (!mounted) return;
      final today = _dateKey(DateTime.now());
      final selection = OutingWorkSelection(data.candidates);
      for (final c in _notes.values) {
        c.dispose();
      }
      _notes.clear();
      for (final card in data.candidates) {
        _notes[card.cardId] = TextEditingController(
          text: selection.noteOf(card),
        );
      }
      setState(() {
        _data = data;
        _selection = selection;
        // O servidor recusa data futura: usa a da saída só se já passou.
        _date = data.date.isNotEmpty && data.date.compareTo(today) <= 0
            ? data.date
            : today;
        // Cartão concluído: a nova volta começa no dia seguinte ao fechamento.
        final min = data.minDate;
        if (min != null && min.isNotEmpty && _date.compareTo(min) < 0) {
          _date = min.compareTo(today) <= 0 ? min : today;
        }
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = MobileApi.messageForError(error);
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = DateTime.tryParse(_date) ?? now;
    final min = DateTime.tryParse(_data?.minDate ?? '');
    var first = DateTime(now.year - 1);
    if (min != null && min.isAfter(first)) first = min;
    if (first.isAfter(now)) {
      showAppToast(
        context,
        'Só dá para registrar a partir de ${_dateLabel(_dateKey(first))}.',
      );
      return;
    }
    final initial = current.isAfter(now)
        ? now
        : (current.isBefore(first) ? first : current);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _date = _dateKey(picked));
  }

  Future<void> _addSegment(
    OutingWorkCandidate card,
    OutingWorkStreet street,
  ) async {
    final selection = _selection!;
    if (!selection.canAddSegment(card, street)) {
      showAppToast(
        context,
        'Cada rua aceita até $maxSegmentsPerStreet trechos.',
        tone: AppStatusTone.amber,
      );
      return;
    }
    final others = <StreetLine>[
      for (final t in street.segments.where((t) => !t.here)) ...t.lines,
      for (final t in selection.segmentsOf(card, street))
        ...t.drawLines(street.lines),
    ];
    final choice = await showStreetSegmentScreen(
      context,
      title: 'Trecho de ${street.name} · ${card.code}',
      lines: street.lines,
      others: others,
    );
    if (choice == null || !mounted) return;
    setState(
      () => selection.addSegment(
        card,
        street,
        WorkSegment(a: choice.a, b: choice.b, meters: choice.meters),
      ),
    );
  }

  Future<bool> _askLeave() => AppDialog.confirm(
    context,
    title: 'Sair sem salvar?',
    message: 'O que você marcou ainda não foi salvo e vai se perder.',
    confirmLabel: 'Sair sem salvar',
    cancelLabel: 'Continuar aqui',
    destructive: true,
  );

  Future<void> _save() async {
    final data = _data;
    final selection = _selection;
    if (data == null || selection == null || _saving) return;
    final payload = selection.payload(defaultDate: _date);
    if (payload.isEmpty) return;
    final completing = data.candidates
        .where(selection.willComplete)
        .toList(growable: false);
    final reopening = data.candidates
        .where(selection.willReopen)
        .toList(growable: false);
    final lines = <String>[
      if (completing.isNotEmpty) ...[
        'Estes cartões serão CONCLUÍDOS (todas as ruas marcadas):',
        for (final card in completing) '• ${card.title}',
        '',
      ],
      if (reopening.isNotEmpty) ...[
        'Estes cartões serão reabertos:',
        for (final card in reopening) '• ${card.title}',
        '',
      ],
      if (completing.isEmpty && reopening.isEmpty)
        'Será registrado só o dia. Nenhum cartão será concluído.',
    ];
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Salvar onde foi trabalhado?',
      message: lines.join('\n').trim(),
      confirmLabel: 'Salvar',
      cancelLabel: 'Voltar',
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    try {
      final saver = widget.saver;
      final result = saver != null
          ? await saver(ref, payload)
          : await ref
                .read(mobileAppControllerProvider.notifier)
                .saveOutingWork(widget.outingId, payload, month: widget.month);
      if (!mounted) return;
      final parts = <String>[
        if (result.completedCardIds.isNotEmpty)
          '${result.completedCardIds.length} cartão(ões) concluído(s)',
        if (result.reopenedCardIds.isNotEmpty)
          '${result.reopenedCardIds.length} reaberto(s)',
      ];
      showAppToast(
        context,
        parts.isEmpty
            ? 'Registro salvo.'
            : 'Registro salvo: ${parts.join(', ')}.',
        tone: AppStatusTone.green,
      );
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(
        context,
        MobileApi.messageForError(error),
        tone: AppStatusTone.red,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final selection = _selection;
    final canEdit =
        data != null &&
        selection != null &&
        !data.noRecordNeeded &&
        widget.canSave;
    final dirty = selection?.hasChanges ?? false;
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(),
      );
    } else if (_error != null) {
      body = AppErrorState(message: _error!, onRetry: _load);
    } else if (data == null || selection == null) {
      body = const SizedBox.shrink();
    } else if (data.noRecordNeeded) {
      body = const AppEmpty(
        message:
            'Esta saída é informativa ou online: não há trabalho de rua a '
            'registrar. Basta marcar a situação da saída (Pendente, Concluída '
            'ou Não houve).',
      );
    } else {
      body = _body(data, selection);
    }
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _askLeave();
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: AppPage(
        title: widget.title,
        footer: !canEdit
            ? null
            : AppButton.primary(
                key: const ValueKey('trabalho-salvar'),
                label: selection.selectedStreetCount == 0
                    ? 'Salvar'
                    : 'Salvar (${selection.selectedStreetCount} ${selection.selectedStreetCount == 1 ? 'rua' : 'ruas'})',
                loading: _saving,
                expand: true,
                onPressed: selection.hasChanges ? _save : null,
              ),
        body: body,
      ),
    );
  }

  Widget _body(OutingWorkData data, OutingWorkSelection selection) {
    final height = (MediaQuery.sizeOf(context).height * .36).clamp(
      240.0,
      420.0,
    );
    final streets = <WorkMapStreet>[];
    for (final card in data.candidates) {
      for (final street in card.streets) {
        final now = selection.isSelected(card, street);
        streets.add(
          WorkMapStreet(
            id: '${card.cardId}-${street.key}',
            lines: street.lines,
            visual: now
                ? StreetVisual.here
                : (street.worked ? StreetVisual.before : StreetVisual.none),
            highlighted: _focusedCardId == card.cardId,
            segmentLines: [
              for (final t in selection.segmentsOf(card, street))
                ...t.drawLines(street.lines),
            ],
            segmentLinesBefore: [
              for (final t in street.segments.where((t) => !t.here)) ...t.lines,
            ],
            onTap: widget.canSave
                ? () => setState(() => selection.toggleStreet(card, street))
                : null,
          ),
        );
      }
    }
    final bounds = workBounds([
      for (final c in data.candidates)
        for (final s in c.streets) s.lines,
    ], extra: data.locationPoint);
    final point = data.locationPoint;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          WorkStreetMap(
            streets: streets,
            center: bounds.center,
            fitTo: bounds.points,
            controller: _map,
            height: height,
            markers: {
              if (point != null)
                gmMarker(
                  'local-saida',
                  point,
                  data.locationName ?? 'Local da saída',
                ),
            },
          ),
          const SizedBox(height: 10),
          const WorkLegend(hereLabel: 'Marcada agora'),
          if (data.notice != null) ...[
            const SizedBox(height: 10),
            Text(
              data.notice!,
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ],
          if (widget.canSave) ...[
            const SizedBox(height: 12),
            _DateTile(
              label: _dateLabel(_date),
              onTap: _saving ? null : _pickDate,
            ),
          ],
          const SizedBox(height: 14),
          if (data.candidates.isEmpty)
            const AppEmpty(
              message: 'Nenhum cartão de rua perto do local desta saída.',
            )
          else
            for (final card in data.candidates) ...[
              _cardTile(data, card, selection),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  bool _isOpen(OutingWorkData data, OutingWorkCandidate card) {
    if (_expandedByUser.contains(card.cardId)) return true;
    if (_collapsed.contains(card.cardId)) return false;
    return card.likely || card.record != null || data.candidates.length <= 2;
  }

  Widget _cardTile(
    OutingWorkData data,
    OutingWorkCandidate card,
    OutingWorkSelection selection,
  ) {
    final coverage = selection.coverage(card);
    final willComplete = selection.willComplete(card);
    final willReopen = selection.willReopen(card);
    final open = _isOpen(data, card);
    final worked = card.streets
        .where((s) => selection.isWorkedNow(card, s) || s.worked)
        .length;
    final near = card.distanceKm == null
        ? null
        : (card.atCard
              ? 'No cartão'
              : 'Perto do local · ${card.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km');
    final subtitle = [
      if (card.neighborhood != null && card.neighborhood!.isNotEmpty)
        card.neighborhood!,
      if (card.group != null && card.group!.isNotEmpty) card.group!,
    ].join(' · ');
    final rows = <Widget>[];
    if (widget.canSave && card.streets.isNotEmpty) {
      rows.add(
        InkWell(
          key: ValueKey('trabalho-todas-${card.cardId}'),
          onTap: () => setState(
            () => selection.setAll(card, coverage != OutingWorkCoverage.all),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  WorkCheckbox(checked: coverage == OutingWorkCoverage.all),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Todas as ruas (conclui o cartão)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    for (var i = 0; i < card.streets.length; i++) {
      final street = card.streets[i];
      final mine = selection.segmentsOf(card, street);
      final fixed = street.segments.where((t) => !t.here).toList();
      rows.add(
        WorkStreetRow(
          cardId: card.cardId,
          index: i,
          name: street.name,
          marked: selection.isSelected(card, street),
          dateLabel: street.worked ? 'Já trabalhada neste ciclo' : null,
          infoLabel: street.partial && mine.isEmpty && fixed.isEmpty
              ? 'Parcial'
              : (street.meters > 0 && !street.worked
                    ? '${street.meters} m'
                    : null),
          segments: [
            for (var k = 0; k < mine.length; k++)
              WorkSegmentChip(
                label: 'Trecho ~${mine[k].meters} m',
                onRemove: () =>
                    setState(() => selection.removeSegment(card, street, k)),
              ),
            for (final t in fixed)
              WorkSegmentChip(
                label:
                    'Trecho ~${t.meters} m${t.date == null ? '' : ' · ${t.date}'}',
                tone: AppStatusTone.green,
              ),
          ],
          canAddSegment: selection.canAddSegment(card, street),
          onToggle: widget.canSave
              ? () => setState(() => selection.toggleStreet(card, street))
              : null,
          onSegment: widget.canSave ? () => _addSegment(card, street) : null,
        ),
      );
    }
    if (card.streets.isEmpty) {
      rows.add(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Este cartão não tem ruas cadastradas; não é possível registrar '
            'nem concluir por aqui.',
            style: TextStyle(fontSize: 14, color: AppColors.inkMid),
          ),
        ),
      );
    }
    final already = card.whereWorked?.trim() ?? '';
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (already.isNotEmpty) ...[
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Text(
              'Já trabalhado em: ${already.split('\n').where((l) => l.trim().isNotEmpty).map((l) => l.trim()).join('; ')}',
              style: const TextStyle(fontSize: 13, color: AppColors.inkMid),
            ),
          ),
        ],
        if (widget.canSave && card.streets.isNotEmpty) ...[
          const Divider(height: 1, color: AppColors.border),
          WorkNoteField(
            controller: _notes[card.cardId]!,
            onChanged: (t) => setState(() => selection.setNote(card, t)),
          ),
        ],
      ],
    );
    return WorkCardShell(
      title: card.title,
      subtitle: subtitle,
      countLabel: '$worked/${card.streets.length}',
      expanded: open,
      onHeaderTap: () {
        setState(() {
          _focusedCardId = open ? null : card.cardId;
          if (open) {
            _expandedByUser.remove(card.cardId);
            _collapsed.add(card.cardId);
          } else {
            _collapsed.remove(card.cardId);
            _expandedByUser.add(card.cardId);
          }
        });
        if (!open) {
          final pts = [
            for (final s in card.streets) ...[for (final l in s.lines) ...l],
          ];
          if (pts.isNotEmpty) unawaited(_map.fit(pts, padding: 64));
        }
      },
      chips: [
        if (card.likely) const AppStatusChip('Provável', AppStatusTone.blue),
        ?(near == null ? null : AppStatusChip(near, AppStatusTone.gray)),
        if (card.isCompleted)
          const AppStatusChip('Concluído', AppStatusTone.green),
        if (willComplete)
          const AppStatusChip('Vai concluir', AppStatusTone.green),
        if (willReopen) const AppStatusChip('Vai reabrir', AppStatusTone.amber),
        if (coverage == OutingWorkCoverage.partial && !willReopen)
          const AppStatusChip('Em andamento', AppStatusTone.gray),
      ],
      rows: rows,
      footer: footer,
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: AppColors.borderStrong),
    ),
    child: InkWell(
      key: const ValueKey('trabalho-data'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              const AppIcon(
                AppIcons.calendario,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Data do registro',
                  style: TextStyle(fontSize: 14, color: AppColors.inkMid),
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
              const AppIcon(
                AppIcons.chevronBaixo,
                size: 18,
                color: AppColors.arrow,
                strokeWidth: 2,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
