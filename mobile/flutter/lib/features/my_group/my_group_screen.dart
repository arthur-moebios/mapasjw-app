/// "Meu grupo": o responsável de um grupo de campo marca as ruas trabalhadas
/// (ou só um trecho), conclui cartões e salva. Mesmo comportamento da tela
/// "Atualizar o trabalho do grupo" do site.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../data/mobile_api.dart';
import '../../location/ui/app_map.dart';
import '../../state/mobile_app_controller.dart';
import '../../ui/ui.dart';
import '../street_segment/segment_math.dart';
import '../street_segment/street_segment_screen.dart';
import '../street_work/work_models.dart';
import '../street_work/work_widgets.dart';
import 'my_group_models.dart';

/// Falha de rede (sem resposta do servidor): o registro vai para o aparelho.
bool isOfflineError(Object error) =>
    error is DioException &&
    error.response == null &&
    (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.unknown);

class MyGroupScreen extends ConsumerStatefulWidget {
  const MyGroupScreen({super.key});

  @override
  ConsumerState<MyGroupScreen> createState() => _MyGroupScreenState();
}

class _MyGroupScreenState extends ConsumerState<MyGroupScreen> {
  MyGroupData? _data;
  MyGroupSelection? _sel;
  String? _error;
  bool _forbidden = false;
  bool _loading = true;
  bool _saving = false;
  bool _savedOffline = false;
  int? _groupId;
  String? _view;
  Map<String, Object?>? _draft;
  int? _focusedCard;
  final _notes = <int, TextEditingController>{};
  final _map = AppMapController();
  final _mapKey = GlobalKey();

  bool get _dirty => (_sel?.hasChanges ?? false) && !_savedOffline;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- rede -------------------------------------------------------------

  Future<Map<String, dynamic>> _get() => ref
      .read(mobileAppControllerProvider.notifier)
      .withAccount(
        (api, token, cong) => api.getJson(
          '/mobile/my-group',
          token: token,
          congregationId: cong,
          query: {'group': ?_groupId, 'view': ?_view},
        ),
      );

  Future<Map<String, dynamic>> _post(String path, Map<String, Object?> body) =>
      ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.sendJson(
              'POST',
              path,
              token: token,
              congregationId: cong,
              body: body,
            ),
          );

  String _draftKey(MyGroupData data) {
    final cong =
        ref.read(mobileAppControllerProvider).value?.selectedCongregationId ??
        0;
    return 'mg_draft:$cong:${data.group?.id ?? 0}:${data.selected}';
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = _data == null;
        _error = null;
      });
    }
    try {
      final json = await _get();
      if (!mounted) return;
      await _apply(MyGroupData.fromJson(json));
    } on Object catch (error) {
      if (!mounted) return;
      final forbidden =
          error is DioException && error.response?.statusCode == 403;
      setState(() {
        _loading = false;
        _forbidden = forbidden;
        _error = MobileApi.messageForError(error);
      });
    }
  }

  Future<void> _apply(MyGroupData data) async {
    for (final c in _notes.values) {
      c.dispose();
    }
    _notes.clear();
    final sel = MyGroupSelection(data.cards, withOuting: data.withOuting);
    for (final card in data.cards) {
      _notes[card.id] = TextEditingController(text: sel.noteOf(card));
    }
    Map<String, Object?>? draft;
    try {
      final raw = await ref.read(routeStoreProvider).cacheGet(_draftKey(data));
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) draft = Map<String, Object?>.from(decoded);
      }
    } on Object {
      draft = null;
    }
    if (!mounted) return;
    setState(() {
      _data = data;
      _sel = sel;
      _groupId = data.group?.id;
      _view = data.selected;
      _loading = false;
      _error = null;
      _forbidden = false;
      _savedOffline = false;
      _draft = draft;
    });
  }

  // ---- ações ------------------------------------------------------------

  Future<bool> _askLeave() => AppDialog.confirm(
    context,
    title: 'Sair sem salvar?',
    message: 'Há alterações que ainda não foram salvas. Se sair agora, elas se perdem.',
    confirmLabel: 'Sair sem salvar',
    cancelLabel: 'Continuar aqui',
    destructive: true,
  );

  Future<void> _switch({int? group, String? view}) async {
    if (_dirty && !await _askLeave()) return;
    _groupId = group ?? _groupId;
    _view = view;
    if (group != null && group != _data?.group?.id) _view = null;
    await _load();
  }

  Future<void> _pickGroup() async {
    final data = _data;
    if (data == null) return;
    final chosen = await showAppSheet<int>(
      context,
      title: 'Escolher o grupo',
      builder: (ctx) => AppSheetGroup(
        children: [
          for (final g in data.groups)
            AppSheetItem(
              label: g.name,
              selected: g.id == data.group?.id,
              onTap: () => Navigator.of(ctx).pop(g.id),
            ),
        ],
      ),
    );
    if (chosen != null && chosen != data.group?.id) {
      await _switch(group: chosen);
    }
  }

  Future<void> _pickDay() async {
    final data = _data;
    if (data == null) return;
    final chosen = await showAppSheet<String>(
      context,
      title: 'Saída ou dia',
      builder: (ctx) => AppSheetGroup(
        children: [
          for (final o in data.options)
            AppSheetItem(
              label: o.fullLabel,
              selected: o.value == data.selected,
              onTap: () => Navigator.of(ctx).pop(o.value),
            ),
        ],
      ),
    );
    if (chosen != null && chosen != data.selected) await _switch(view: chosen);
  }

  void _toggle(MyGroupCard card, MyGroupStreet street) {
    final sel = _sel!;
    if (sel.isLocked(card, street)) return;
    setState(() {
      sel.toggle(card, street);
      _savedOffline = false;
    });
  }

  Future<void> _addSegment(MyGroupCard card, MyGroupStreet street) async {
    final sel = _sel!;
    if (!sel.canAddSegment(card, street)) {
      showAppToast(
        context,
        'Cada rua aceita até $maxSegmentsPerStreet trechos.',
        tone: AppStatusTone.amber,
      );
      return;
    }
    final others = <StreetLine>[
      for (final t in street.segments.where((t) => !t.here)) ...t.lines,
      for (final t in sel.segmentsOf(card, street))
        ...t.drawLines(street.lines),
    ];
    final choice = await showStreetSegmentScreen(
      context,
      title: 'Trecho de ${street.name}',
      lines: street.lines,
      others: others,
    );
    if (choice == null || !mounted) return;
    setState(() {
      sel.addSegment(
        card,
        street,
        WorkSegment(a: choice.a, b: choice.b, meters: choice.meters),
      );
      _savedOffline = false;
    });
  }

  Future<void> _save() async {
    final data = _data;
    final sel = _sel;
    if (data == null || sel == null || _saving || !sel.hasChanges) return;
    final body = <String, Object?>{
      'group_id': data.group?.id,
      'view': data.selected,
      'items': sel.payloadItems(),
    };
    setState(() => _saving = true);
    try {
      final json = await _post('/mobile/my-group/work', body);
      if (!mounted) return;
      final done =
          ((json['result'] as Map?)?['completed_card_ids'] as List?)?.length ??
          0;
      await ref.read(routeStoreProvider).cacheDelete(_draftKey(data));
      await _apply(MyGroupData.fromJson(json));
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(
        context,
        done > 0
            ? 'Salvo. ${done == 1 ? '1 cartão concluído' : '$done cartões concluídos'}.'
            : 'Salvo.',
        tone: AppStatusTone.green,
      );
    } on Object catch (error) {
      if (!mounted) return;
      if (isOfflineError(error)) {
        await ref
            .read(routeStoreProvider)
            .cachePut(_draftKey(data), jsonEncode(body));
        if (!mounted) return;
        setState(() {
          _saving = false;
          _savedOffline = true;
          _draft = body;
        });
        showAppToast(
          context,
          'Sem internet. O registro ficou guardado neste aparelho; envie quando a conexão voltar.',
          tone: AppStatusTone.amber,
        );
      } else {
        setState(() => _saving = false);
        showAppToast(
          context,
          MobileApi.messageForError(error),
          tone: AppStatusTone.red,
        );
      }
    }
  }

  Future<void> _sendDraft() async {
    final data = _data;
    final draft = _draft;
    if (data == null || draft == null || _saving) return;
    setState(() => _saving = true);
    try {
      final json = await _post('/mobile/my-group/work', draft);
      if (!mounted) return;
      await ref.read(routeStoreProvider).cacheDelete(_draftKey(data));
      await _apply(MyGroupData.fromJson(json));
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(
        context,
        'Registro guardado enviado.',
        tone: AppStatusTone.green,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(
        context,
        isOfflineError(error)
            ? 'Ainda sem internet. O registro continua guardado.'
            : MobileApi.messageForError(error),
        tone: AppStatusTone.red,
      );
    }
  }

  Future<void> _discardDraft() async {
    final data = _data;
    if (data == null) return;
    final ok = await AppDialog.confirm(
      context,
      title: 'Descartar o registro guardado?',
      message: 'O que foi marcado sem internet não será enviado.',
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await ref.read(routeStoreProvider).cacheDelete(_draftKey(data));
    if (mounted) setState(() => _draft = null);
  }

  Future<void> _complete(MyGroupCard card) async {
    final data = _data;
    final sel = _sel;
    if (data == null || sel == null) return;
    if (sel.hasChanges) {
      await AppDialog.notice(
        context,
        title: 'Falta salvar',
        message: 'Salve as ruas marcadas antes de concluir o cartão.',
      );
      return;
    }
    final missing = card.streets
        .where((s) => s.visual == StreetVisual.none)
        .length;
    final day = (data.option?.label ?? 'este dia').toLowerCase();
    final ok = await AppDialog.confirm(
      context,
      title: 'Concluir o cartão ${card.code}?',
      message: missing > 0
          ? 'Ainda ${missing == 1 ? 'falta 1 rua' : 'faltam $missing ruas'} neste cartão. '
                'Ao concluir, ${missing == 1 ? 'ela conta como trabalhada' : 'elas contam como trabalhadas'} em $day.'
          : 'Todas as ruas foram trabalhadas. O cartão ${card.code} será dado como concluído em $day.',
      confirmLabel: 'Concluir cartão',
      cancelLabel: 'Agora não',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      final json = await _post('/mobile/my-group/complete', {
        'group_id': data.group?.id,
        'view': data.selected,
        'card_id': card.id,
      });
      if (!mounted) return;
      await _apply(MyGroupData.fromJson(json));
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(
        context,
        'Cartão ${card.code} concluído.',
        tone: AppStatusTone.green,
      );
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

  void _focusCard(MyGroupCard card) {
    final pts = [
      for (final s in card.streets)
        for (final l in s.lines) ...l,
    ];
    if (pts.isEmpty) return;
    setState(() => _focusedCard = card.id);
    unawaited(_map.fit(pts, padding: 64));
    final ctx = _mapKey.currentContext;
    if (ctx != null) {
      unawaited(
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          alignment: .05,
        ),
      );
    }
  }

  // ---- visual -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final sel = _sel;
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(),
      );
    } else if (data == null || sel == null) {
      body = _forbidden
          ? const AppEmpty(
              message: 'Só o responsável de um grupo de campo usa o Meu grupo.',
            )
          : AppErrorState(
              message: _error ?? 'Não foi possível abrir o Meu grupo.',
              onRetry: _load,
            );
    } else if (data.cards.isEmpty) {
      body = RefreshIndicator(
        onRefresh: () => _load(quiet: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _header(data),
            const SizedBox(height: 40),
            const AppEmpty(message: 'Este grupo ainda não tem cartões de rua.'),
          ],
        ),
      );
    } else {
      body = _content(data, sel);
    }
    final dirty = _dirty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _askLeave();
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: AppPage(
        title: 'Meu grupo',
        footer: data == null || sel == null || data.cards.isEmpty
            ? null
            : _saveBar(sel),
        body: body,
      ),
    );
  }

  Widget _saveBar(MyGroupSelection sel) {
    final changed = sel.changedCards.length;
    final here = sel.hereCount;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _savedOffline
                    ? 'Guardado no aparelho'
                    : changed > 0
                    ? '$here ${here == 1 ? 'rua nesta saída' : 'ruas nesta saída'}'
                    : 'Nada alterado',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              if (changed > 0)
                Text(
                  changed == 1
                      ? '1 cartão com alteração'
                      : '$changed cartões com alteração',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.inkMid,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        AppButton.primary(
          key: const ValueKey('grupo-salvar'),
          label: 'Salvar',
          loading: _saving,
          onPressed: _dirty ? _save : null,
        ),
      ],
    );
  }

  Widget _header(MyGroupData data) {
    final group = data.group;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                group?.name ?? 'Meu grupo',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (data.groups.length > 1)
              AppButton.secondary(label: 'Trocar grupo', onPressed: _pickGroup),
          ],
        ),
        if (data.options.isNotEmpty) ...[
          const SizedBox(height: 12),
          _DayTile(option: data.option, onTap: _pickDay),
        ],
      ],
    );
  }

  Widget _content(MyGroupData data, MyGroupSelection sel) {
    final progress = sel.progress;
    final height = (MediaQuery.sizeOf(context).height * .4).clamp(280.0, 460.0);
    final allLines = [
      for (final c in data.cards)
        for (final s in c.streets) s.lines,
    ];
    final bounds = workBounds(allLines);
    final streets = <WorkMapStreet>[];
    for (final card in data.cards) {
      for (final street in card.streets) {
        final editable = sel.segmentsOf(card, street);
        streets.add(
          WorkMapStreet(
            id: '${card.id}-${street.key}',
            lines: street.lines,
            visual: sel.visualOf(card, street),
            highlighted: _focusedCard == card.id,
            segmentLines: [
              for (final t in editable) ...t.drawLines(street.lines),
              if (!data.withOuting)
                for (final t in street.segments.where((t) => t.here))
                  ...t.lines,
            ],
            segmentLinesBefore: [
              for (final t in street.segments.where((t) => !t.here)) ...t.lines,
            ],
            onTap: sel.isLocked(card, street)
                ? null
                : () => _toggle(card, street),
          ),
        );
      }
    }
    return RefreshIndicator(
      onRefresh: () async {
        if (_dirty) {
          showAppToast(
            context,
            'Salve as alterações antes de atualizar.',
            tone: AppStatusTone.amber,
          );
          return;
        }
        await _load(quiet: true);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _header(data),
          if (_draft != null) ...[
            const SizedBox(height: 12),
            _DraftBanner(
              busy: _saving,
              onSend: _sendDraft,
              onDiscard: _discardDraft,
            ),
          ],
          const SizedBox(height: 14),
          _Summary(
            done: progress.done,
            total: progress.total,
            percent: progress.percent,
            here: sel.hereCount,
          ),
          const SizedBox(height: 14),
          KeyedSubtree(
            key: _mapKey,
            child: WorkStreetMap(
              streets: streets,
              center: bounds.center,
              fitTo: bounds.points,
              controller: _map,
              height: height,
            ),
          ),
          const SizedBox(height: 10),
          const WorkLegend(),
          const SizedBox(height: 14),
          for (final card in data.cards) ...[
            _cardBlock(data, sel, card),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _cardBlock(MyGroupData data, MyGroupSelection sel, MyGroupCard card) {
    final counted = card.streets
        .where(
          (s) =>
              sel.visualOf(card, s) != StreetVisual.none ||
              sel.segmentsOf(card, s).isNotEmpty,
        )
        .length;
    final missing = card.streets
        .where(
          (s) =>
              sel.visualOf(card, s) == StreetVisual.none &&
              sel.segmentsOf(card, s).isEmpty,
        )
        .length;
    final rows = <Widget>[];
    for (var i = 0; i < card.streets.length; i++) {
      final street = card.streets[i];
      final locked = sel.isLocked(card, street);
      final mine = sel.segmentsOf(card, street);
      final fixed = [
        for (final t in street.segments)
          if (!t.here || !data.withOuting) t,
      ];
      rows.add(
        WorkStreetRow(
          cardId: card.id,
          index: i,
          name: street.name,
          marked: sel.isMarked(card, street),
          locked: locked,
          highlighted: false,
          dateLabel: street.visual == StreetVisual.before
              ? 'Antes${street.date == null ? '' : ' ${street.date}'}'
              : null,
          lockedLabel: locked && street.visual != StreetVisual.before
              ? 'Já registrada'
              : null,
          infoLabel: street.partial && mine.isEmpty && fixed.isEmpty
              ? 'Parcial'
              : null,
          segments: [
            for (var k = 0; k < mine.length; k++)
              WorkSegmentChip(
                label: 'Trecho ~${mine[k].meters} m',
                onRemove: () => setState(() {
                  sel.removeSegment(card, street, k);
                  _savedOffline = false;
                }),
              ),
            for (final t in fixed)
              WorkSegmentChip(
                label:
                    'Trecho ~${t.meters} m${t.date == null ? '' : ' · ${t.date}'}',
                tone: AppStatusTone.green,
              ),
          ],
          canAddSegment: sel.canAddSegment(card, street),
          onToggle: () => _toggle(card, street),
          onSegment: () => _addSegment(card, street),
        ),
      );
    }
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!card.locked && !card.completed) ...[
          const Divider(height: 1, color: AppColors.border),
          WorkNoteField(
            controller: _notes[card.id]!,
            onChanged: (t) => setState(() {
              sel.setNote(card, t);
              _savedOffline = false;
            }),
          ),
        ],
        if (!card.completed) ...[
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    missing == 0
                        ? 'Todas as ruas deste cartão foram trabalhadas.'
                        : missing == 1
                        ? 'Falta 1 rua neste cartão.'
                        : 'Faltam $missing ruas neste cartão.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.inkMid,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                missing == 0
                    ? AppButton.primary(
                        key: ValueKey('grupo-concluir-${card.id}'),
                        label: 'Concluir cartão',
                        onPressed: _saving ? null : () => _complete(card),
                      )
                    : AppButton.secondary(
                        key: ValueKey('grupo-concluir-${card.id}'),
                        label: 'Concluir cartão',
                        onPressed: _saving ? null : () => _complete(card),
                      ),
              ],
            ),
          ),
        ],
      ],
    );
    return WorkCardShell(
      title: 'Cartão ${card.code}',
      subtitle: card.name,
      countLabel: '$counted/${card.streets.length}',
      chips: [
        if (card.completed)
          const AppStatusChip('Concluído', AppStatusTone.green),
      ],
      onHeaderTap: () => _focusCard(card),
      rows: rows,
      footer: footer,
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({required this.option, required this.onTap});

  final MyGroupOption? option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = option;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      child: InkWell(
        key: const ValueKey('grupo-dia'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
            child: Row(
              children: [
                const AppIcon(
                  AppIcons.calendario,
                  size: 20,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o?.label ?? 'Escolher o dia',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (o?.detail != null && o!.detail!.isNotEmpty)
                        Text(
                          o.detail!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.inkMid,
                          ),
                        ),
                    ],
                  ),
                ),
                const AppIcon(
                  AppIcons.chevronBaixo,
                  size: 20,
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
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.done,
    required this.total,
    required this.percent,
    required this.here,
  });

  final int done;
  final int total;
  final int percent;
  final int here;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          key: const ValueKey('grupo-resumo'),
          TextSpan(
            children: [
              TextSpan(
                text: '$done de $total ${total == 1 ? 'rua' : 'ruas'}',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              TextSpan(
                text: ' · $percent% do território feito',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkMid,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: (percent / 100).clamp(0, 1),
            minHeight: 8,
            backgroundColor: AppColors.graySoft,
            color: AppColors.mapDone,
          ),
        ),
        if (here > 0) ...[
          const SizedBox(height: 10),
          Text(
            here == 1
                ? '1 rua marcada nesta saída'
                : '$here ruas marcadas nesta saída',
            style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
          ),
        ],
      ],
    ),
  );
}

class _DraftBanner extends StatelessWidget {
  const _DraftBanner({
    required this.busy,
    required this.onSend,
    required this.onDiscard,
  });

  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.amberSoft,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.amberLine),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            AppIcon(AppIcons.nuvemCortada, size: 20, color: AppColors.amber),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Registro guardado neste aparelho',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.amber,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Foi salvo sem internet. Envie agora se a conexão já voltou.',
          style: TextStyle(fontSize: 13.5, color: AppColors.amber),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppButton.primary(
                key: const ValueKey('grupo-enviar-guardado'),
                label: 'Enviar agora',
                loading: busy,
                onPressed: onSend,
              ),
            ),
            const SizedBox(width: 10),
            AppButton.secondary(
              label: 'Descartar',
              onPressed: busy ? null : onDiscard,
            ),
          ],
        ),
      ],
    ),
  );
}

/// Ponto de partida de mapas simples (reaproveitado em testes).
LatLng myGroupCenter(MyGroupData data) => centerOf(data.cards);
