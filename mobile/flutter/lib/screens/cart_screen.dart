// Future.ignore() é extensão de dart:async: sem este import a extensão não
// entra em escopo. Mesma convenção dos outros arquivos que usam unawaited().
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/attendance.dart';
import '../models/cart.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'cart_assign_screen.dart';
import 'my_cart_day_screen.dart';
import 'native_state_message.dart';

/// Carrinho: calendário de turnos e minhas marcações. Quem gere o carrinho
/// também abre "Designar por dia".
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key, this.openMyDay = false});

  /// Abre direto na seção "Meu dia" (quando a conta está ligada à escala).
  final bool openMyDay;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  Future<CartCalendar>? _calendar;
  Future<CartMySignups>? _signups;
  int? _congregationId;
  bool _showSignups = false;
  bool _showMyDay = false;
  WomenOnlyView _women = const WomenOnlyView();
  String? _month;
  int? _spotId;
  Map<int, int>? _spotOrder;

  @override
  void initState() {
    super.initState();
    final app = ref.read(mobileAppControllerProvider).value;
    _showMyDay = widget.openMyDay && (app?.hasMyCartDay ?? false);
    _startFor(app?.selectedCongregationId);
    _loadWomenOnly();
  }

  /// A chave "Só mulheres" é lembrada no aparelho e começa desligada.
  Future<void> _loadWomenOnly() async {
    final enabled = await ref
        .read(mobileAppControllerProvider.notifier)
        .loadCartWomenOnly();
    if (!mounted || !enabled) return;
    setState(() => _women = _women.withEnabled(true));
  }

  void _setWomenOnly(bool value) {
    setState(() => _women = _women.withEnabled(value));
    unawaited(
      ref.read(mobileAppControllerProvider.notifier).saveCartWomenOnly(value),
    );
  }

  void _startFor(int? congregationId) {
    _congregationId = congregationId;
    _month = null;
    _spotId = null;
    _calendar = congregationId == null ? null : _loadCalendar();
    _signups = congregationId == null ? null : _loadSignups();
    // A aba oculta não escuta o seu Future; sem isto, um erro nela viraria
    // exceção não tratada. O FutureBuilder continua recebendo o erro.
    _calendar?.ignore();
    _signups?.ignore();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int?>(
      mobileAppControllerProvider.select(
        (value) => value.value?.selectedCongregationId,
      ),
      (previous, next) {
        if (next != _congregationId) setState(() => _startFor(next));
      },
    );
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final congregationId = app.selectedCongregationId;
    final section = _showMyDay && app.hasMyCartDay
        ? 'dia'
        : (_showSignups ? 'marcacoes' : 'calendario');

    return AppPage(
      title: 'Carrinho',
      trailing: app.canManageCart && congregationId != null
          ? AppButton.primary(
              label: 'Designar',
              onPressed: () => openCartAssign(context, spotOrder: _spotOrder),
            )
          : null,
      body: congregationId == null
          ? const AppEmpty(
              icon: AppIcons.pessoas,
              message: 'Escolha uma congregação para ver o carrinho.',
            )
          : Column(
              children: [
                AppFilterBar<String>(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  selected: section,
                  options: [
                    const AppFilterOption('calendario', 'Calendário'),
                    const AppFilterOption('marcacoes', 'Minhas marcações'),
                    if (app.hasMyCartDay)
                      const AppFilterOption('dia', 'Meu dia'),
                  ],
                  onChanged: (v) => setState(() {
                    _showSignups = v == 'marcacoes';
                    _showMyDay = v == 'dia';
                  }),
                ),
                Expanded(
                  child: _showMyDay && app.hasMyCartDay
                      ? MyCartDayView(
                          onUnlinked: () => setState(() => _showMyDay = false),
                        )
                      : _showSignups
                      ? _signupsView()
                      : _calendarView(),
                ),
              ],
            ),
    );
  }

  Widget _calendarView() => FutureBuilder<CartCalendar>(
    future: _calendar,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const AppSkeleton.list();
      }
      if (snapshot.hasError) {
        return AppErrorState(
          message: loadErrorText(snapshot.error),
          onRetry: _reloadCalendar,
        );
      }
      _spotOrder = spotOrderOf(snapshot.requireData.spots.map((s) => s.id));
      return _CalendarBody(
        data: snapshot.requireData,
        spotId: _spotId,
        canAssign:
            ref.read(mobileAppControllerProvider).value?.canManageCart ?? false,
        women: _women,
        onWomenEnabled: _setWomenOnly,
        onWomenOnlyThose: (value) =>
            setState(() => _women = _women.withOnlyThose(value)),
        onRefresh: _reloadCalendar,
        onMonth: (month) {
          _month = month;
          _reloadCalendar();
        },
        onSpot: (spot) {
          _spotId = spot;
          _reloadCalendar();
        },
      );
    },
  );

  Widget _signupsView() => FutureBuilder<CartMySignups>(
    future: _signups,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const AppSkeleton.list();
      }
      if (snapshot.hasError) {
        return AppErrorState(
          message: loadErrorText(snapshot.error),
          onRetry: _reloadSignups,
        );
      }
      final data = snapshot.requireData;
      if (!data.linked) {
        return const MyCartNotice(
          icon: AppIcons.pessoa,
          title: 'Conta sem publicador vinculado',
          message: 'Peça a um responsável para vincular sua conta.',
        );
      }
      if (data.signups.isEmpty) {
        return const MyCartNotice(
          icon: AppIcons.calendario,
          title: 'Nenhuma marcação',
          message: 'Você ainda não tem turnos no carrinho.',
        );
      }
      return RefreshIndicator(
        onRefresh: _reloadSignups,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: [
            for (final signup in data.signups) _SignupTile(signup: signup),
          ],
        ),
      );
    },
  );

  // `async` garante que até um erro síncrono vire um Future com erro,
  // exibido pelo FutureBuilder em vez de escapar do ciclo de vida do widget.
  Future<CartCalendar> _loadCalendar() async => ref
      .read(mobileAppControllerProvider.notifier)
      .loadCartCalendar(month: _month, spotId: _spotId);

  Future<CartMySignups> _loadSignups() async =>
      ref.read(mobileAppControllerProvider.notifier).loadCartMySignups();

  Future<void> _reloadCalendar() async {
    setState(() {
      _calendar = _loadCalendar();
    });
    try {
      await _calendar;
    } catch (_) {
      // O erro já aparece na tela, com "Tentar de novo".
    }
  }

  Future<void> _reloadSignups() async {
    setState(() {
      _signups = _loadSignups();
    });
    try {
      await _signups;
    } catch (_) {
      // O erro já aparece na tela, com "Tentar de novo".
    }
  }
}

String _dayText(String? iso) {
  final date = parseIsoDate(iso);
  return date == null ? (iso ?? '') : shortDateLabel(date);
}

String _range(String? start, String? end) {
  if (start == null && end == null) return '';
  if (end == null) return start!;
  if (start == null) return end;
  return '$start–$end';
}

/// Abre "Designar por dia" (só para quem gere o carrinho).
void openCartAssign(
  BuildContext context, {
  String? date,
  Map<int, int>? spotOrder,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CartAssignScreen(initialDate: date, spotOrder: spotOrder),
    ),
  );
}

/// Texto da linha de nomes de um turno: "Clara · Joana". O servidor manda
/// também os assentos vazios (sem nome): eles já aparecem como vagas.
String shiftNames(CartShift shift) =>
    shift.people.map((p) => p.firstName).nonNulls.join(' · ');

/// Turno casa com a busca por nome (inclui o parceiro da dupla).
bool shiftMatches(CartShift shift, String query) {
  if (query.trim().isEmpty) return true;
  final text = shift.people
      .map((p) => '${p.firstName ?? ''} ${p.partner ?? ''}')
      .join(' ');
  return matchesQuery(query, text);
}

class _CalendarBody extends StatefulWidget {
  const _CalendarBody({
    required this.data,
    required this.spotId,
    required this.canAssign,
    required this.women,
    required this.onWomenEnabled,
    required this.onWomenOnlyThose,
    required this.onRefresh,
    required this.onMonth,
    required this.onSpot,
  });

  final CartCalendar data;
  final int? spotId;
  final bool canAssign;
  final WomenOnlyView women;
  final ValueChanged<bool> onWomenEnabled;
  final ValueChanged<bool> onWomenOnlyThose;
  final Future<void> Function() onRefresh;
  final ValueChanged<String> onMonth;
  final ValueChanged<int?> onSpot;

  @override
  State<_CalendarBody> createState() => _CalendarBodyState();
}

class _CalendarBodyState extends State<_CalendarBody> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int _spotIndex(int? id) => spotBadgeIndex(_order, id);

  Map<int, int> get _order => spotOrderOf(widget.data.spots.map((s) => s.id));

  Future<void> _pickSpot() async {
    final spots = widget.data.spots;
    await showAppSheet<void>(
      context,
      title: 'Ponto do carrinho',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Todos os pontos',
            selected: widget.spotId == null,
            onTap: () {
              Navigator.pop(ctx);
              widget.onSpot(null);
            },
          ),
          for (final spot in spots)
            AppSheetItem(
              label: spot.name,
              selected: widget.spotId == spot.id,
              onTap: () {
                Navigator.pop(ctx);
                widget.onSpot(spot.id);
              },
            ),
        ],
      ),
    );
  }

  String get _thisMonth {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final searching = _query.trim().isNotEmpty;
    final days = <CartDay>[];
    var found = 0;
    final women = widget.women;
    final narrowing = women.enabled && women.onlyThose;
    final womenCount = women.enabled ? countWomenOnlyShifts(data.days) : 0;
    for (final day in data.days.where((d) => d.inMonth)) {
      if (searching || narrowing) {
        final hits = day.shifts
            .where(
              (s) => (!searching || shiftMatches(s, _query)) && women.shows(s),
            )
            .toList();
        if (hits.isEmpty) continue;
        found += hits.length;
        days.add(day.withShifts(hits));
      } else if (day.shifts.isNotEmpty ||
          day.holiday != null ||
          day.opensAt != null) {
        days.add(day);
      }
    }
    final empty = !data.hasShifts || days.isEmpty;
    final spotName = widget.spotId == null
        ? 'Todos os pontos'
        : data.spots
                  .where((s) => s.id == widget.spotId)
                  .map((s) => s.name)
                  .firstOrNull ??
              'Todos os pontos';
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          if (data.spots.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _SpotButton(
                  label: spotName,
                  badge: widget.spotId == null
                      ? null
                      : SpotBadge(index: _spotIndex(widget.spotId), size: 18),
                  onTap: _pickSpot,
                ),
              ),
            ),
          _MonthBar(
            label: monthLabel(data.month),
            previous: data.previousMonth,
            next: data.nextMonth,
            onMonth: widget.onMonth,
            onToday: data.month == _thisMonth
                ? null
                : () => widget.onMonth(_thisMonth),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Buscar nome',
                    isDense: true,
                    prefixIcon: const Padding(
                      padding: EdgeInsets.all(12),
                      child: AppIcon(
                        AppIcons.busca,
                        size: 20,
                        color: AppColors.inkWeak,
                      ),
                    ),
                    suffixIcon: searching
                        ? IconButton(
                            tooltip: 'Limpar',
                            icon: const AppIcon(AppIcons.fechar, size: 18),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const HelpButton(
                title: 'Como ler a lista',
                message:
                    'O número ao lado de cada dia mostra vagas preenchidas e total. '
                    'Chip âmbar: o turno tem alguém e ainda falta gente. '
                    'Chip cinza: turno sem ninguém. '
                    'A forma e a cor ao lado do nome identificam o ponto.',
              ),
            ],
          ),
          _WomenOnlyBar(
            view: women,
            count: womenCount,
            onEnabled: widget.onWomenEnabled,
            onOnlyThose: widget.onWomenOnlyThose,
          ),
          if (searching || narrowing)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                found == 0
                    ? (searching
                          ? 'Nenhum turno com esse nome'
                          : 'Nenhum turno só com mulheres')
                    : found == 1
                    ? '1 turno'
                    : '$found turnos',
                style: const TextStyle(
                  color: AppColors.inkWeak,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (empty && !searching && !narrowing)
            const AppEmpty(
              icon: AppIcons.calendario,
              message: 'Nenhum turno neste mês',
            ),
          for (final day in days)
            _DayBlock(
              day: day,
              highlight: searching ? _query : null,
              spotIndex: _spotIndex,
              spotOrder: _order,
              canAssign: widget.canAssign,
              women: women,
            ),
        ],
      ),
    );
  }
}

class _SpotButton extends StatelessWidget {
  const _SpotButton({required this.label, required this.onTap, this.badge});

  final String label;
  final Widget? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      key: const ValueKey('cart-spot-picker'),
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badge != null) ...[badge!, const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const AppIcon(
                AppIcons.chevronBaixo,
                size: 18,
                color: AppColors.primary,
                strokeWidth: 2.2,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Mês com setas e "Hoje".
class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.label,
    required this.previous,
    required this.next,
    required this.onMonth,
    this.onToday,
  });

  final String label;
  final String? previous;
  final String? next;
  final ValueChanged<String> onMonth;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'Mês anterior',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: previous == null ? null : () => onMonth(previous!),
        icon: const AppIcon(AppIcons.voltar, size: 20, strokeWidth: 2.2),
      ),
      Expanded(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ),
      IconButton(
        tooltip: 'Próximo mês',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: next == null ? null : () => onMonth(next!),
        icon: const AppIcon(
          AppIcons.chevronDireita,
          size: 20,
          strokeWidth: 2.2,
        ),
      ),
      if (onToday != null)
        TextButton(
          onPressed: onToday,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: Colors.transparent,
            foregroundColor: AppColors.primary,
          ),
          child: const Text('Hoje'),
        ),
    ],
  );
}

class _DayBlock extends StatelessWidget {
  const _DayBlock({
    required this.day,
    required this.spotIndex,
    required this.spotOrder,
    required this.canAssign,
    required this.women,
    this.highlight,
  });

  final WomenOnlyView women;
  final CartDay day;
  final String? highlight;
  final int Function(int?) spotIndex;
  final Map<int, int> spotOrder;
  final bool canAssign;

  @override
  Widget build(BuildContext context) {
    final date = parseIsoDate(day.date);
    final abbr = date == null ? '' : weekdayAbbr(date);
    final number = date?.day.toString() ?? day.date;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: day.today ? AppColors.primary : AppColors.border,
        ),
        boxShadow: AppColors.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: day.today ? AppColors.primarySoft : AppColors.graySoft,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Text(
                  abbr,
                  style: const TextStyle(
                    color: AppColors.inkWeak,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .6,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  number,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (day.today) ...[
                  const SizedBox(width: 8),
                  const AppChip('hoje', tone: AppChipTone.primary),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: day.holiday == null
                        ? const SizedBox.shrink()
                        : AppChip(
                            day.holiday!,
                            icon: Icons.celebration_outlined,
                          ),
                  ),
                ),
                if (day.total > 0)
                  Text(
                    '${day.filled}/${day.total}',
                    style: const TextStyle(
                      color: AppColors.inkWeak,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
          ),
          if (day.shifts.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppChip(
                  day.opensAt == null
                      ? 'Sem turnos'
                      : 'Abre em ${_dayText(day.opensAt)}',
                  tone: AppChipTone.gray,
                  dashed: true,
                ),
              ),
            ),
          for (var i = 0; i < day.shifts.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _ShiftRow(
              shift: day.shifts[i],
              past: day.past,
              spotIndex: spotIndex(day.shifts[i].spotId),
              showHoliday: day.holiday == null,
              womenHighlight: women.highlights(day.shifts[i]),
              onTap: canAssign && day.shifts[i].type == 'tpe' && !day.past
                  ? () => openCartAssign(
                      context,
                      date: day.date,
                      spotOrder: spotOrder,
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _ShiftRow extends StatelessWidget {
  const _ShiftRow({
    required this.shift,
    required this.past,
    required this.spotIndex,
    required this.showHoliday,
    this.womenHighlight = false,
    this.onTap,
  });

  /// "Só mulheres" ligada e todas as pessoas do turno são mulheres.
  final bool womenHighlight;
  final CartShift shift;
  final bool past;
  final int spotIndex;
  final bool showHoliday;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final names = shiftNames(shift);
    final open = shift.openSlots;
    Widget? chip;
    if (!past && open > 0) {
      final label = open == 1 ? 'vaga' : '$open vagas';
      chip = shift.occupied == 0
          ? AppChip(label, tone: AppChipTone.gray, dashed: true)
          : AppChip(label, tone: AppChipTone.amber);
    }
    return InkWell(
      onTap: onTap,
      child: Container(
        color: womenHighlight ? AppColors.blueSoft : null,
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(16, 9, 12, 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 52,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shift.start ?? '',
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    shift.end ?? '',
                    style: const TextStyle(
                      color: AppColors.inkWeak,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SpotBadge(index: spotIndex, size: 16),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          shift.spot.toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.inkWeak,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (names.isNotEmpty)
                        Text(
                          names,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      else if (chip == null)
                        const Text(
                          'Ninguém',
                          style: TextStyle(
                            color: AppColors.inkWeak,
                            fontSize: 14,
                          ),
                        ),
                      ?chip,
                      if (womenHighlight) _WomenBadge(count: shift.womenOnly),
                      if (shift.pending > 0)
                        AppChip(
                          '${shift.pending} pendente${shift.pending == 1 ? '' : 's'}',
                          tone: AppChipTone.amber,
                        ),
                      if (showHoliday && shift.holiday != null)
                        AppChip(
                          shift.holiday!,
                          icon: Icons.celebration_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const AppIcon(
                AppIcons.chevronDireita,
                size: 18,
                color: AppColors.arrow,
                strokeWidth: 2,
              ),
          ],
        ),
      ),
    );
  }
}

class _SignupTile extends StatelessWidget {
  const _SignupTile({required this.signup});

  final CartSignup signup;

  @override
  Widget build(BuildContext context) {
    final (statusLabel, tone) = switch (signup.status) {
      'aprovada' => ('Aprovada', AppStatusTone.green),
      'recusada' => ('Recusada', AppStatusTone.gray),
      _ => ('Pendente', AppStatusTone.amber),
    };
    final when = signup.weekly
        ? signup.whenLabel
        : (signup.date == null ? 'Data a definir' : _dayText(signup.date));
    final range = _range(signup.start, signup.end);
    return AppCard(
      margin: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  signup.spot?.name ?? 'Ponto do carrinho',
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [when, if (range.isNotEmpty) range].join(' · '),
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (signup.partner != null)
                  Text(
                    'com ${signup.partner}',
                    style: const TextStyle(color: AppColors.inkWeak),
                  ),
                if (signup.role != null || signup.spot?.address != null)
                  Text(
                    [?signup.role, ?signup.spot?.address].join(' · '),
                    style: const TextStyle(
                      color: AppColors.inkWeak,
                      fontSize: 13,
                    ),
                  ),
                if (signup.holiday != null) ...[
                  const SizedBox(height: 6),
                  AppChip(signup.holiday!, icon: Icons.celebration_outlined),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppStatusChip(statusLabel, tone, dot: true),
        ],
      ),
    );
  }
}

/// Selo "♀ 2 mulheres" / "♀ sozinha" (ícone, não emoji).
class _WomenBadge extends StatelessWidget {
  const _WomenBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.blueSoft,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.blue.withValues(alpha: .35)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.female_rounded, size: 14, color: AppColors.blue),
        const SizedBox(width: 3),
        Text(
          womenOnlyLabel(count),
          style: const TextStyle(
            color: AppColors.blue,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
      ],
    ),
  );
}

/// Chave "Só mulheres" (desligada por padrão) e, ligada, a contagem do
/// período com a opção "Mostrar só esses".
class _WomenOnlyBar extends StatelessWidget {
  const _WomenOnlyBar({
    required this.view,
    required this.count,
    required this.onEnabled,
    required this.onOnlyThose,
  });

  final WomenOnlyView view;
  final int count;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<bool> onOnlyThose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.female_rounded, size: 20, color: AppColors.blue),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Só mulheres',
                style: TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Switch(
              key: const ValueKey('women-only-switch'),
              value: view.enabled,
              onChanged: onEnabled,
            ),
          ],
        ),
        if (view.enabled)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                count == 0
                    ? 'Nenhum turno só com mulheres neste período'
                    : count == 1
                    ? '1 turno só com mulheres neste período'
                    : '$count turnos só com mulheres neste período',
                key: const ValueKey('women-only-count'),
                style: const TextStyle(
                  color: AppColors.blue,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              if (count > 0)
                KeyedSubtree(
                  key: const ValueKey('women-only-filter'),
                  child: AppFilterBar<bool>(
                    padding: EdgeInsets.zero,
                    selected: view.onlyThose,
                    options: const [AppFilterOption(true, 'Mostrar só esses')],
                    onChanged: (_) => onOnlyThose(!view.onlyThose),
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}
