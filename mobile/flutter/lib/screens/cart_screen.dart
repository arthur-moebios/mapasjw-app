// Future.ignore() é extensão de dart:async: sem este import a extensão não
// entra em escopo. Mesma convenção dos outros arquivos que usam unawaited().
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/attendance.dart';
import '../models/cart.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Carrinho'),
        actions: [
          if (app.canManageCart && congregationId != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => openCartAssign(context, spotOrder: _spotOrder),
                icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                label: const Text('Designar'),
              ),
            ),
        ],
      ),
      body: congregationId == null
          ? const StateMessage(
              icon: Icons.apartment_outlined,
              title: 'Escolha uma congregação',
              message: 'Selecione uma congregação para ver o carrinho.',
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Calendário'),
                          selected: !_showSignups && !_showMyDay,
                          onSelected: (_) => setState(() {
                            _showSignups = false;
                            _showMyDay = false;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Minhas marcações'),
                          selected: _showSignups,
                          onSelected: (_) => setState(() {
                            _showSignups = true;
                            _showMyDay = false;
                          }),
                        ),
                        if (app.hasMyCartDay)
                          ChoiceChip(
                            avatar: const Icon(
                              Icons.shopping_cart_outlined,
                              size: 16,
                            ),
                            label: const Text('Meu dia'),
                            selected: _showMyDay,
                            onSelected: (_) => setState(() {
                              _showMyDay = true;
                              _showSignups = false;
                            }),
                          ),
                      ],
                    ),
                  ),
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
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'Não foi possível carregar',
          message: loadErrorText(snapshot.error),
          action: TextButton.icon(
            onPressed: _reloadCalendar,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
          ),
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
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'Não foi possível carregar',
          message: loadErrorText(snapshot.error),
          action: TextButton.icon(
            onPressed: _reloadSignups,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
          ),
        );
      }
      final data = snapshot.requireData;
      if (!data.linked) {
        return const StateMessage(
          icon: Icons.link_off_outlined,
          title: 'Conta sem publicador vinculado',
          message: 'Peça a um responsável para vincular sua conta.',
        );
      }
      if (data.signups.isEmpty) {
        return const StateMessage(
          icon: Icons.event_busy_outlined,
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
      // O erro já aparece na tela, com "Tentar novamente".
    }
  }

  Future<void> _reloadSignups() async {
    setState(() {
      _signups = _loadSignups();
    });
    try {
      await _signups;
    } catch (_) {
      // O erro já aparece na tela, com "Tentar novamente".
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

/// Texto da linha de nomes de um turno: "Clara · Joana".
String shiftNames(CartShift shift) =>
    shift.people.map((p) => p.firstName ?? 'Sem nome').join(' · ');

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
              (s) =>
                  (!searching || shiftMatches(s, _query)) && women.shows(s),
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
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          MonthSwitcher(
            label: monthLabel(data.month),
            previous: data.previousMonth,
            next: data.nextMonth,
            onMonth: widget.onMonth,
          ),
          if (data.spots.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Todos os pontos'),
                    selected: widget.spotId == null,
                    onSelected: (_) => widget.onSpot(null),
                  ),
                  for (final spot in data.spots) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: SpotBadge(index: _spotIndex(spot.id), size: 18),
                      label: Text(spot.name),
                      selected: widget.spotId == spot.id,
                      showCheckmark: false,
                      onSelected: (_) => widget.onSpot(
                        widget.spotId == spot.id ? null : spot.id,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Buscar nome',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: searching
                        ? IconButton(
                            tooltip: 'Limpar',
                            icon: const Icon(Icons.close_rounded),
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
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (empty && !searching && !narrowing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_busy_outlined,
                      size: 36,
                      color: AppColors.gray,
                    ),
                    SizedBox(height: 8),
                    Text('Nenhum turno neste mês'),
                  ],
                ),
              ),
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
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: const Color(0xFFF0F3F2),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Text(
                  abbr,
                  style: const TextStyle(
                    color: AppColors.muted,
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
                      color: AppColors.muted,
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
        color: womenHighlight ? _womenSoft : null,
        padding: const EdgeInsets.fromLTRB(16, 9, 12, 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 50,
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
                      color: AppColors.muted,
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.muted,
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
              const Icon(Icons.chevron_right_rounded, color: AppColors.gray),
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
      'aprovada' => ('Aprovada', AppChipTone.primary),
      'recusada' => ('Recusada', AppChipTone.gray),
      _ => ('Pendente', AppChipTone.amber),
    };
    final when = signup.weekly
        ? signup.whenLabel
        : (signup.date == null ? 'Data a definir' : _dayText(signup.date));
    final range = _range(signup.start, signup.end);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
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
                    fontWeight: FontWeight.w800,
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
                    style: const TextStyle(color: AppColors.muted),
                  ),
                if (signup.role != null || signup.spot?.address != null)
                  Text(
                    [?signup.role, ?signup.spot?.address].join(' · '),
                    style: const TextStyle(
                      color: AppColors.muted,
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
          AppChip(statusLabel, tone: tone),
        ],
      ),
    );
  }
}

/// Roxo discreto do destaque "Só mulheres".
const Color _womenSoft = Color(0xFFF5F0FB);
const Color _womenInk = Color(0xFF6B3FA0);
const Color _womenLine = Color(0xFFD9C8EE);

/// Selo "♀ 2 mulheres" / "♀ sozinha" (ícone, não emoji).
class _WomenBadge extends StatelessWidget {
  const _WomenBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: _womenSoft,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: _womenLine),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.female_rounded, size: 14, color: _womenInk),
        const SizedBox(width: 3),
        Text(
          womenOnlyLabel(count),
          style: const TextStyle(
            color: _womenInk,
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
            const Icon(Icons.female_rounded, size: 20, color: _womenInk),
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
                  color: _womenInk,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              if (count > 0)
                FilterChip(
                  key: const ValueKey('women-only-filter'),
                  label: const Text('Mostrar só esses'),
                  selected: view.onlyThose,
                  showCheckmark: false,
                  onSelected: onOnlyThose,
                ),
            ],
          ),
      ],
    ),
  );
}
