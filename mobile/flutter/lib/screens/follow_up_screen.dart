import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../models/follow_up.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';
import 'outing_work_screen.dart';

/// Cores dos três estados: pendente cinza (vazio), em andamento âmbar (pede
/// ação) e concluído no tom principal (neutro). Vermelho só para erro.
const Color followUpPendingColor = AppColors.gray;
const Color followUpProgressColor = AppColors.amberStrong;
const Color followUpDoneColor = AppColors.primary;

Color followUpStateColor(CoverageState state) => switch (state) {
  CoverageState.pending => followUpPendingColor,
  CoverageState.inProgress => followUpProgressColor,
  CoverageState.done => followUpDoneColor,
};

AppStatusTone _tone(CoverageState state) => switch (state) {
  CoverageState.pending => AppStatusTone.gray,
  CoverageState.inProgress => AppStatusTone.amber,
  CoverageState.done => AppStatusTone.green,
};

/// Uma cor por dia da semana (domingo a sábado) para ler a disponibilidade.
const List<Color> followUpWeekdayColors = AppColors.weekdays;

String _formatDate(String? iso) {
  if (iso == null || iso.length < 10) return '—';
  final parts = iso.substring(0, 10).split('-');
  if (parts.length != 3) return iso;
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Ano de serviço = 1º/set a 31/ago (set/2026 a ago/2027 é o ano 2027).
int _currentServiceYear() {
  final now = DateTime.now();
  return now.month >= 9 ? now.year + 1 : now.year;
}

String _daysText(int? days) {
  if (days == null) return '';
  if (days == 0) return 'hoje';
  if (days < 60) return 'há $days d';
  return 'há ${(days / 30).round()} meses';
}

/// Seções do acompanhamento: no visual novo cada uma é uma seção do módulo
/// (Casa em casa ou Pessoas), sem abas internas.
enum FollowUpSection {
  coverage('Cobertura'),
  openCards('Em aberto'),
  s13('S-13-T'),
  leaders('Dirigentes');

  const FollowUpSection(this.label);

  final String label;
}

class FollowUpScreen extends StatelessWidget {
  const FollowUpScreen({required this.section, super.key});

  final FollowUpSection section;

  @override
  Widget build(BuildContext context) => AppPage(
    title: section.label,
    body: switch (section) {
      FollowUpSection.coverage => const _CoverageTab(),
      FollowUpSection.openCards => const _OpenCardsTab(),
      FollowUpSection.s13 => const _S13Tab(),
      FollowUpSection.leaders => const _AvailabilityTab(),
    },
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: AppColors.inkWeak,
      ),
    ),
  );
}

/// Botão "Ano de serviço 2027 ⌄" que abre a folha com os anos.
class _YearButton extends StatelessWidget {
  const _YearButton({
    required this.year,
    required this.years,
    required this.onPick,
  });

  final int year;
  final List<int> years;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => AppButton.secondary(
    key: const ValueKey('ano-servico'),
    label: 'Ano de serviço $year',
    icon: AppIcons.calendario,
    onPressed: () async {
      final picked = await showAppSheet<int>(
        context,
        title: 'Ano de serviço',
        builder: (ctx) => AppSheetGroup(
          children: [
            for (final y in years)
              AppSheetItem(
                label: '$y  ·  set/${y - 1} a ago/$y',
                selected: y == year,
                onTap: () => Navigator.pop(ctx, y),
              ),
          ],
        ),
      );
      if (picked != null && picked != year) onPick(picked);
    },
  );
}

/// Base das quatro seções: carrega uma vez, mantém o estado e permite recarregar.
abstract class _LoadingTabState<T extends ConsumerStatefulWidget, D>
    extends ConsumerState<T>
    with AutomaticKeepAliveClientMixin<T> {
  D? data;
  String? error;
  bool loading = true;

  @override
  bool get wantKeepAlive => true;

  Future<D> fetch();

  @override
  void initState() {
    super.initState();
    unawaited(reload());
  }

  Future<void> reload() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await fetch();
      if (!mounted) return;
      setState(() {
        data = result;
        loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        error = MobileApi.messageForError(e);
        loading = false;
      });
    }
  }

  /// Esqueleto, erro com "Tentar de novo" ou null quando há dado para mostrar.
  Widget? stateOrNull() {
    if (loading && data == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(count: 3),
      );
    }
    if (error != null && data == null) {
      return AppErrorState(message: error!, onRetry: reload);
    }
    if (data == null) return const SizedBox.shrink();
    return null;
  }
}

// ---------------------------------------------------------------------------
// Cobertura
// ---------------------------------------------------------------------------

class _CoverageTab extends ConsumerStatefulWidget {
  const _CoverageTab();

  @override
  ConsumerState<_CoverageTab> createState() => _CoverageTabState();
}

class _CoverageTabState extends _LoadingTabState<_CoverageTab, CoverageData> {
  int _year = _currentServiceYear();
  final Set<String> _expanded = {};

  @override
  Future<CoverageData> fetch() =>
      ref.read(mobileAppControllerProvider.notifier).loadCoverage(year: _year);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final early = stateOrNull();
    if (early != null) return early;
    final d = data!;
    if (d.totalCards == 0) {
      return const AppEmpty(
        icon: AppIcons.cartas,
        message: 'Nenhum cartão de rua ativo.',
      );
    }
    final canRegister =
        ref.watch(mobileAppControllerProvider).value?.canManageTerritoryCards ??
        false;
    final current = _currentServiceYear();
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (error != null) AppOfflineBanner(message: error!),
          Align(
            alignment: Alignment.centerLeft,
            child: _YearButton(
              year: _year,
              years: [for (var y = current; y >= current - 4; y--) y],
              onPick: (y) {
                setState(() => _year = y);
                unawaited(reload());
              },
            ),
          ),
          const SizedBox(height: 12),
          _hero(d),
          const SizedBox(height: 12),
          _kpis(d),
          for (final alert in d.alerts)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                alert,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  color: AppColors.amber,
                ),
              ),
            ),
          const _Heading('Acompanhamento do fechamento'),
          _boardColumn(
            'meio',
            'Meio de semana',
            'Residencial e comercial. Em andamento primeiro, depois os pendentes do mais antigo.',
            d.board.weekday,
            d,
            canRegister,
          ),
          _boardColumn(
            'fim',
            'Fim de semana',
            'Fim de semana e isolado (só sábado e domingo). Mesma ordem.',
            d.board.weekend,
            d,
            canRegister,
          ),
          _boardColumn(
            'antigo',
            'Trabalho mais antigo',
            'Há mais tempo sem passagem ou conclusão.',
            d.board.oldest,
            d,
            canRegister,
          ),
          _boardColumn(
            'aberto',
            'Iniciados sem finalizar',
            'Com início neste ano e sem conclusão.',
            d.board.unfinished,
            d,
            canRegister,
            highlight: true,
          ),
          _breakdown('Por grupo', d.byGroup),
          _breakdown('Por tipo', d.byType),
          _breakdown('Por bairro', d.byNeighborhood),
        ],
      ),
    );
  }

  Widget _hero(CoverageData d) {
    final done = d.done.percentKm;
    Widget segment(CoverageBucket bucket, Color color) => Expanded(
      flex: (bucket.percentKm * 10).round().clamp(0, 1000),
      child: ColoredBox(color: color, child: const SizedBox(height: 14)),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${done.toStringAsFixed(0)}%',
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w900,
              height: 1.1,
              color: followUpDoneColor,
            ),
          ),
          Text(
            'do território concluído em ${d.year} · ${d.done.cards} de ${d.totalCards} cartões',
            style: const TextStyle(fontSize: 14, color: AppColors.inkMid),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Row(
              children: [
                segment(d.done, followUpDoneColor),
                segment(d.inProgress, followUpProgressColor),
                segment(d.pending, AppColors.borderStrong),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _legend(CoverageState.done, d.done),
          _legend(CoverageState.inProgress, d.inProgress),
          _legend(CoverageState.pending, d.pending),
        ],
      ),
    );
  }

  Widget _legend(CoverageState state, CoverageBucket bucket) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: state == CoverageState.pending
                ? AppColors.borderStrong
                : followUpStateColor(state),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${state.label} ${bucket.cards} · ${bucket.km.toStringAsFixed(1).replaceAll('.', ',')} km',
            style: const TextStyle(fontSize: 14, color: AppColors.ink),
          ),
        ),
      ],
    ),
  );

  Widget _kpis(CoverageData d) {
    final tiles = <(String, String, Color?)>[
      (formatKm(d.totalKm), 'território total', null),
      (formatKm(d.kmLeft), 'restante a cobrir', AppColors.amber),
      (
        d.perWeek.toStringAsFixed(2).replaceAll('.', ','),
        'cartões concluídos por semana',
        null,
      ),
      (_formatDate(d.forecastDate), 'previsão de término', null),
      if (d.unfinishedCount > 0)
        (
          '${d.unfinishedCount}',
          'iniciados sem finalizar (confira se faltou concluir)',
          AppColors.amber,
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in tiles)
              SizedBox(
                width: w,
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.$1,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: t.$3 ?? AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.$2,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _boardColumn(
    String id,
    String title,
    String rule,
    List<CoverageBoardItem> items,
    CoverageData d,
    bool canRegister, {
    bool highlight = false,
  }) {
    final all = _expanded.contains('all-$id');
    final shown = all ? items : items.take(6).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AppStatusChip(
                        '${items.length}',
                        highlight && items.isNotEmpty
                            ? AppStatusTone.amber
                            : AppStatusTone.gray,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    rule,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: AppColors.inkMid,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Nada pendente aqui.',
                  style: TextStyle(color: AppColors.inkMid),
                ),
              ),
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              _boardTile(d, shown[i], canRegister),
            ],
            if (items.length > 6) ...[
              const Divider(height: 1, color: AppColors.border),
              TextButton(
                onPressed: () => setState(() {
                  if (!_expanded.add('all-$id')) _expanded.remove('all-$id');
                }),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(
                  all ? 'Mostrar menos' : 'Ver todos (${items.length})',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _boardTile(CoverageData d, CoverageBoardItem item, bool canRegister) {
    final details = <String>[
      if (item.startedAt != null) 'iniciado em ${_formatDate(item.startedAt)}',
      if (item.state == CoverageState.inProgress)
        '${item.daysWorked} ${item.daysWorked == 1 ? 'dia' : 'dias'}',
      if (item.pendency == 'sem_registro')
        'sem passagem'
      else if (item.daysIdle != null)
        'última atividade ${_daysText(item.daysIdle)}',
    ];
    return AppListRow(
      title: item.title,
      subtitle: details.isEmpty ? null : details.join(' · '),
      chip: AppStatusChip(item.state.label, _tone(item.state), dot: true),
      chipBelow: true,
      onTap: () => _showCard(d, item.cardId, canRegister),
    );
  }

  Widget _breakdown(String title, List<CoverageBreakdownRow> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final open = _expanded.contains(title);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() {
                if (!_expanded.add(title)) _expanded.remove(title);
              }),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AppIcon(
                        open ? AppIcons.chevronCima : AppIcons.chevronBaixo,
                        size: 20,
                        color: AppColors.primary,
                        strokeWidth: 2.2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (open)
              for (final row in rows) ...[
                const Divider(height: 1, color: AppColors.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${row.done}/${row.total} · ${row.percentDone.toStringAsFixed(0)}% · '
                        '${row.kmLeft.toStringAsFixed(1).replaceAll('.', ',')} km faltam',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.inkMid,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (row.percentDone / 100).clamp(0, 1).toDouble(),
                          minHeight: 6,
                          color: followUpDoneColor,
                          backgroundColor: AppColors.graySoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  /// Painel com os dados do cartão, sem sair da cobertura.
  void _showCard(CoverageData d, int cardId, bool canRegister) {
    final card = d.cardById(cardId);
    if (card == null) return;
    unawaited(
      showAppSheet<void>(
        context,
        title: 'Cartão ${card.title}',
        builder: (sheetContext) => _CoverageCardSheet(
          card: card,
          canRegister: canRegister,
          onRegister: () async {
            Navigator.of(sheetContext).pop();
            final saved = await showCardWorkScreen(
              context,
              cardId: cardId,
              canSave: canRegister,
            );
            if (saved == true && mounted) unawaited(reload());
          },
        ),
      ),
    );
  }
}

class _CoverageCardSheet extends StatelessWidget {
  const _CoverageCardSheet({
    required this.card,
    required this.canRegister,
    required this.onRegister,
  });

  final CoverageCard card;
  final bool canRegister;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    Widget fact(String value, String label, double w) => SizedBox(
      width: w,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.25,
                color: AppColors.inkMid,
              ),
            ),
          ],
        ),
      ),
    );
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 8) / 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppStatusChip(
                    card.state == CoverageState.done && card.forced
                        ? 'Concluído (forçado)'
                        : card.state.label,
                    _tone(card.state),
                    dot: true,
                  ),
                  Text(
                    [
                      card.neighborhood,
                      card.group,
                    ].whereType<String>().join(' · '),
                    style: const TextStyle(color: AppColors.inkMid),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  fact(formatKm(card.km), 'extensão', w),
                  fact(
                    (card.type ?? 'residencial').replaceAll('_', ' '),
                    'tipo',
                    w,
                  ),
                  fact(
                    card.state == CoverageState.done
                        ? _formatDate(card.completedAt)
                        : _formatDate(card.lastWorkAt),
                    card.state == CoverageState.done
                        ? 'concluído em'
                        : 'último trabalho',
                    w,
                  ),
                  fact(
                    '${card.daysWorked}',
                    card.daysWorked == 1
                        ? 'dia trabalhado no ciclo'
                        : 'dias trabalhados no ciclo',
                    w,
                  ),
                  if (card.startedAt != null)
                    fact(
                      _formatDate(card.startedAt),
                      'iniciado em (sem conclusão)',
                      w,
                    ),
                  if (card.lastCompletionAt != null)
                    fact(
                      _formatDate(card.lastCompletionAt),
                      'última conclusão registrada',
                      w,
                    ),
                ],
              ),
              if (card.streets.isNotEmpty) ...[
                label('Ruas (${card.streets.length})'),
                for (final street in card.streets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      street,
                      style: const TextStyle(fontSize: 14.5, height: 1.3),
                    ),
                  ),
              ],
              if (card.assignments.isNotEmpty) ...[
                label('Últimas designações'),
                for (final item in card.assignments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '${item.publisher ?? 'sem publicador'} · ${_formatDate(item.assignedAt)} a '
                      '${item.completedAt == null ? 'em aberto' : _formatDate(item.completedAt)}',
                      style: const TextStyle(fontSize: 14.5, height: 1.3),
                    ),
                  ),
              ],
              if (canRegister && card.state != CoverageState.done) ...[
                const SizedBox(height: 18),
                AppButton.primary(
                  label: 'Registrar trabalho',
                  icon: AppIcons.lapis,
                  expand: true,
                  onPressed: onRegister,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cartões em aberto
// ---------------------------------------------------------------------------

class _OpenCardsTab extends ConsumerStatefulWidget {
  const _OpenCardsTab();

  @override
  ConsumerState<_OpenCardsTab> createState() => _OpenCardsTabState();
}

enum _OpenFilter { inProgress, pending, all }

enum _WeekFilter { any, weekday, weekend }

class _OpenCardsTabState
    extends _LoadingTabState<_OpenCardsTab, List<OpenCard>> {
  _OpenFilter _filter = _OpenFilter.inProgress;
  _WeekFilter _week = _WeekFilter.any;
  String _query = '';
  int? _busyId;

  @override
  Future<List<OpenCard>> fetch() =>
      ref.read(mobileAppControllerProvider.notifier).loadOpenCards();

  List<OpenCard> _visible(List<OpenCard> cards) {
    final q = _query.trim().toLowerCase();
    return cards
        .where((card) {
          final stateOk = switch (_filter) {
            _OpenFilter.inProgress => card.state == CoverageState.inProgress,
            _OpenFilter.pending => card.state != CoverageState.inProgress,
            _OpenFilter.all => true,
          };
          final weekOk = switch (_week) {
            _WeekFilter.any => true,
            _WeekFilter.weekday => !card.weekend,
            _WeekFilter.weekend => card.weekend,
          };
          return stateOk &&
              weekOk &&
              (q.isEmpty || card.searchText.contains(q));
        })
        .toList(growable: false);
  }

  Future<void> _register(OpenCard card, bool canSave) async {
    final saved = await showCardWorkScreen(
      context,
      cardId: card.id,
      canSave: canSave,
    );
    if (saved == true && mounted) unawaited(reload());
  }

  Future<void> _complete(OpenCard card) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Concluir o cartão ${card.code}?',
      message:
          'Todas as ruas serão marcadas como trabalhadas e o cartão ficará '
          'FECHADO (concluído) hoje.',
      confirmLabel: 'Sim, concluir o cartão',
      cancelLabel: 'Cancelar',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyId = card.id);
    try {
      await ref.read(mobileAppControllerProvider.notifier).saveCardWork(
        card.id,
        {
          'items': [
            {
              'card_id': card.id,
              'date': _dateKey(DateTime.now()),
              'streets': card.streets,
            },
          ],
        },
      );
      if (mounted) {
        showAppToast(
          context,
          'Cartão ${card.code} concluído com todas as ruas.',
          tone: AppStatusTone.green,
        );
        await reload();
      }
    } on Object catch (e) {
      if (mounted) {
        showAppToast(
          context,
          MobileApi.messageForError(e),
          tone: AppStatusTone.red,
        );
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _showWeekFilter() async {
    final picked = await showAppSheet<_WeekFilter>(
      context,
      title: 'Meio ou fim de semana',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Meio e fim de semana',
            selected: _week == _WeekFilter.any,
            onTap: () => Navigator.pop(ctx, _WeekFilter.any),
          ),
          AppSheetItem(
            label: 'Meio de semana',
            selected: _week == _WeekFilter.weekday,
            onTap: () => Navigator.pop(ctx, _WeekFilter.weekday),
          ),
          AppSheetItem(
            label: 'Fim de semana',
            selected: _week == _WeekFilter.weekend,
            onTap: () => Navigator.pop(ctx, _WeekFilter.weekend),
          ),
        ],
      ),
    );
    if (picked != null) setState(() => _week = picked);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final early = stateOrNull();
    if (early != null) return early;
    final cards = data!;
    final canSave =
        ref.watch(mobileAppControllerProvider).value?.canManageTerritoryCards ??
        false;
    final inProgress = cards
        .where((c) => c.state == CoverageState.inProgress)
        .length;
    final visible = _visible(cards);
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 32),
        children: [
          if (error != null) AppOfflineBanner(message: error!),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: CasaSearchField(
                    fieldKey: const ValueKey('aberto-busca'),
                    hint: 'Buscar código, bairro ou rua',
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(width: 8),
                CasaSquareButton(
                  tooltip: _week == _WeekFilter.any
                      ? 'Meio ou fim de semana'
                      : 'Filtro de semana ativo',
                  icon: CasaIcons.filtros,
                  badge: _week == _WeekFilter.any ? 0 : 1,
                  onTap: _showWeekFilter,
                ),
              ],
            ),
          ),
          AppFilterBar<_OpenFilter>(
            options: [
              AppFilterOption(
                _OpenFilter.inProgress,
                'Em andamento',
                count: inProgress,
              ),
              AppFilterOption(
                _OpenFilter.pending,
                'Pendentes',
                count: cards.length - inProgress,
              ),
              AppFilterOption(_OpenFilter.all, 'Todos', count: cards.length),
            ],
            selected: _filter,
            onChanged: (v) => setState(() => _filter = v),
          ),
          if (visible.isEmpty)
            const AppEmpty(
              icon: AppIcons.busca,
              message: 'Nenhum cartão combina com a busca e os filtros.',
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Column(
              children: [for (final card in visible) _card(card, canSave)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(OpenCard card, bool canSave) {
    final details = <String>[
      card.weekend ? 'Fim de semana' : 'Meio de semana',
      formatKm(card.km),
      if (card.startedAt != null) 'iniciado em ${_formatDate(card.startedAt)}',
      '${card.daysWorked} ${card.daysWorked == 1 ? 'dia trabalhado' : 'dias trabalhados'}',
      if (card.lastWorkAt != null || card.lastCompletionAt != null)
        'última atividade ${_formatDate(card.lastWorkAt ?? card.lastCompletionAt)}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    card.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AppStatusChip(
                  card.state == CoverageState.inProgress
                      ? 'Em andamento'
                      : 'Pendente',
                  _tone(card.state),
                  dot: true,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              details.join(' · '),
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.3,
                color: AppColors.inkMid,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${card.workedStreets.length} de ${card.streets.length} ${card.streets.length == 1 ? 'rua trabalhada' : 'ruas trabalhadas'}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: card.progress,
                minHeight: 7,
                color: followUpDoneColor,
                backgroundColor: AppColors.graySoft,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final street in card.streets)
                  AppStatusChip(
                    street,
                    card.workedStreets.contains(street)
                        ? AppStatusTone.green
                        : AppStatusTone.gray,
                    outlined: true,
                  ),
              ],
            ),
            if (canSave && card.streets.isNotEmpty) ...[
              const SizedBox(height: 14),
              AppButton.primary(
                label: 'Registrar trabalho',
                icon: AppIcons.lapis,
                expand: true,
                onPressed: _busyId == card.id
                    ? null
                    : () => _register(card, canSave),
              ),
              const SizedBox(height: 8),
              AppButton.secondary(
                label: 'Concluir cartão',
                icon: AppIcons.check,
                expand: true,
                loading: _busyId == card.id,
                onPressed: _busyId == card.id ? null : () => _complete(card),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// S-13-T
// ---------------------------------------------------------------------------

class _S13Tab extends ConsumerStatefulWidget {
  const _S13Tab();

  @override
  ConsumerState<_S13Tab> createState() => _S13TabState();
}

class _S13TabState extends _LoadingTabState<_S13Tab, S13Sheet> {
  int _year = _currentServiceYear();
  String _query = '';

  @override
  Future<S13Sheet> fetch() =>
      ref.read(mobileAppControllerProvider.notifier).loadS13(year: _year);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final early = stateOrNull();
    if (early != null) return early;
    final sheet = data!;
    final q = _query.trim().toLowerCase();
    final rows = sheet.rows
        .where(
          (row) =>
              q.isEmpty ||
              row.number.contains(q) ||
              row.place.toLowerCase().contains(q),
        )
        .toList(growable: false);
    final years = sheet.years.isEmpty ? <int>[_year] : sheet.years;
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (error != null) AppOfflineBanner(message: error!),
          CasaSearchField(
            fieldKey: const ValueKey('s13-busca'),
            hint: 'Buscar número ou bairro',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: _YearButton(
              year: years.contains(_year) ? _year : years.first,
              years: years,
              onPick: (y) {
                setState(() => _year = y);
                unawaited(reload());
              },
            ),
          ),
          const SizedBox(height: 12),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.number,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            row.place,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.3,
                              color: AppColors.inkMid,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (row.lastCompletion != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Última conclusão: ${_formatDate(row.lastCompletion)}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.inkWeak,
                          ),
                        ),
                      ),
                    if (row.assignments.isEmpty && !row.continuation)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Sem designação neste ano.',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.inkMid,
                          ),
                        ),
                      ),
                    for (final a in row.assignments) ...[
                      const Divider(height: 18, color: AppColors.border),
                      Text(
                        (a.publisher ?? '---').toUpperCase(),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${_formatDate(a.assignedAt)} a '
                        '${a.completedAt == null ? 'em aberto' : _formatDate(a.completedAt)}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (rows.isEmpty)
            const AppEmpty(
              icon: AppIcons.busca,
              message: 'Nenhum território encontrado.',
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Disponibilidade dos dirigentes
// ---------------------------------------------------------------------------

class _AvailabilityTab extends ConsumerStatefulWidget {
  const _AvailabilityTab();

  @override
  ConsumerState<_AvailabilityTab> createState() => _AvailabilityTabState();
}

class _AvailabilityTabState
    extends _LoadingTabState<_AvailabilityTab, LeadersAvailabilityData> {
  String _query = '';
  int? _day;
  String? _period;
  List<LeaderAvailability> _leaders = const [];
  String? _message;

  static const _periodLabels = {
    'manha': 'Manhã',
    'tarde': 'Tarde',
    'noite': 'Noite',
  };

  @override
  Future<LeadersAvailabilityData> fetch() async {
    final result = await ref
        .read(mobileAppControllerProvider.notifier)
        .loadLeadersAvailability();
    _leaders = result.leaders;
    return result;
  }

  Future<void> _toggle(LeaderAvailability leader, String slot) async {
    final next = {...leader.slots};
    if (!next.add(slot)) next.remove(slot);
    final index = _leaders.indexWhere((l) => l.id == leader.id);
    final before = leader;
    setState(() {
      _leaders = [..._leaders]..[index] = leader.withSlots(next);
      _message = 'Salvando…';
    });
    try {
      await ref
          .read(mobileAppControllerProvider.notifier)
          .saveLeaderAvailability(leader.id, next.toList()..sort());
      if (mounted) setState(() => _message = 'Salvo.');
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _leaders = [..._leaders]..[index] = before;
        _message = 'Não foi possível salvar: ${MobileApi.messageForError(e)}';
      });
    }
  }

  bool _available(LeaderAvailability leader) {
    if (_day == null && _period == null) return true;
    return leader.slots.any((slot) {
      final parts = slot.split(':');
      return (_day == null || parts[0] == '$_day') &&
          (_period == null || parts[1] == _period);
    });
  }

  Future<void> _pickDay(LeadersAvailabilityData info) async {
    final picked = await showAppSheet<int>(
      context,
      title: 'Qual dia?',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Qualquer dia',
            selected: _day == null,
            onTap: () => Navigator.pop(ctx, -1),
          ),
          for (var i = 0; i < info.weekdays.length; i++)
            AppSheetItem(
              label: info.weekdays[i],
              selected: _day == i,
              onTap: () => Navigator.pop(ctx, i),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => _day = picked == -1 ? null : picked);
  }

  Future<void> _pickPeriod(LeadersAvailabilityData info) async {
    final picked = await showAppSheet<String>(
      context,
      title: 'Qual período?',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Qualquer período',
            selected: _period == null,
            onTap: () => Navigator.pop(ctx, ''),
          ),
          for (final p in info.periods)
            AppSheetItem(
              label: _periodLabels[p] ?? p,
              selected: _period == p,
              onTap: () => Navigator.pop(ctx, p),
            ),
        ],
      ),
    );
    if (picked != null) {
      setState(() => _period = picked.isEmpty ? null : picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final early = stateOrNull();
    if (early != null) return early;
    final info = data!;
    final canEdit =
        ref.watch(mobileAppControllerProvider).value?.canManageTerritoryCards ??
        false;
    final q = _query.trim().toLowerCase();
    final visible = _leaders
        .where(
          (l) =>
              (q.isEmpty || l.name.toLowerCase().contains(q)) && _available(l),
        )
        .toList(growable: false);
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (error != null) AppOfflineBanner(message: error!),
          CasaSearchField(
            fieldKey: const ValueKey('dirigentes-busca'),
            hint: 'Buscar dirigente',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  key: const ValueKey('dirigentes-dia'),
                  label: _day == null ? 'Qualquer dia' : info.weekdays[_day!],
                  icon: AppIcons.calendario,
                  onPressed: () => _pickDay(info),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton.secondary(
                  key: const ValueKey('dirigentes-periodo'),
                  label: _period == null
                      ? 'Qualquer período'
                      : (_periodLabels[_period] ?? _period!),
                  onPressed: () => _pickPeriod(info),
                ),
              ),
            ],
          ),
          if (_day != null || _period != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text(
                '${visible.length} de ${_leaders.length} disponíveis',
                style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 10, 2, 4),
            child: Text(
              'M manhã · T tarde · N noite. Sem marca: ainda não informou.',
              style: TextStyle(fontSize: 13, color: AppColors.inkMid),
            ),
          ),
          if (!info.enabled)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'A disponibilidade ainda não está habilitada no servidor.',
                style: TextStyle(color: AppColors.amber),
              ),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text(
                _message!,
                style: const TextStyle(fontSize: 13, color: AppColors.inkMid),
              ),
            ),
          const SizedBox(height: 8),
          for (final leader in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              leader.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (leader.slots.isEmpty)
                            const AppStatusChip(
                              'Não informou',
                              AppStatusTone.gray,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _matrix(info, leader, canEdit && info.enabled),
                  ],
                ),
              ),
            ),
          if (visible.isEmpty)
            const AppEmpty(
              icon: AppIcons.busca,
              message: 'Nenhum dirigente encontrado.',
            ),
        ],
      ),
    );
  }

  /// Dias nas colunas e períodos nas linhas: cabe na tela sem rolar de lado.
  Widget _matrix(
    LeadersAvailabilityData info,
    LeaderAvailability leader,
    bool editable,
  ) => Column(
    children: [
      Row(
        children: [
          const SizedBox(width: 22),
          for (var day = 0; day < info.weekdays.length; day++)
            Expanded(
              child: Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(
                    vertical: 2,
                    horizontal: 5,
                  ),
                  decoration: BoxDecoration(
                    color:
                        followUpWeekdayColors[day %
                            followUpWeekdayColors.length],
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    info.weekdays[day].substring(0, 3).toUpperCase(),
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      for (final period in info.periods)
        Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                period.substring(0, 1).toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.inkMid,
                ),
              ),
            ),
            for (var day = 0; day < info.weekdays.length; day++)
              Expanded(
                child: _slotButton(
                  leader,
                  '$day:$period',
                  followUpWeekdayColors[day % followUpWeekdayColors.length],
                  editable,
                  '${info.weekdays[day]}, ${_periodLabels[period] ?? period}',
                ),
              ),
          ],
        ),
    ],
  );

  Widget _slotButton(
    LeaderAvailability leader,
    String slot,
    Color color,
    bool editable,
    String semantic,
  ) {
    final on = leader.slots.contains(slot);
    return Semantics(
      button: editable,
      selected: on,
      label: semantic,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: editable ? () => unawaited(_toggle(leader, slot)) : null,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: on ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withValues(alpha: .5)),
              ),
              child: on
                  ? const AppIcon(
                      AppIcons.check,
                      size: 16,
                      color: Colors.white,
                      strokeWidth: 2.6,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
