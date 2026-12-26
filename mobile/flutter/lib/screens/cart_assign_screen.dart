import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../models/attendance.dart';
import '../models/cart.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'native_state_message.dart';

/// Lembretes já enviados nesta sessão do app, por signup_id.
final ValueNotifier<Set<int>> sentReminders = ValueNotifier(<int>{});

/// Abre o WhatsApp; troque nos testes.
Future<bool> Function(Uri uri) reminderLauncher = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Abre o lembrete e marca como enviado. Falha vira `false`.
Future<bool> openReminder(AssignSeat seat) async {
  final url = seat.reminder?.url;
  if (url == null) return false;
  try {
    final ok = await reminderLauncher(Uri.parse(url));
    if (ok) sentReminders.value = {...sentReminders.value, seat.signupId};
    return ok;
  } catch (_) {
    return false;
  }
}

String _errorText(Object error) {
  if (error is DioException) return MobileApi.messageForError(error);
  if (error is StateError) return error.message.toString();
  return 'Não foi possível concluir agora. Tente novamente.';
}

String _dayTitle(String iso) {
  final date = parseIsoDate(iso);
  if (date == null) return iso;
  final text = longDateLabel(date).replaceFirst(RegExp(r' de \d{4}$'), '');
  return text[0].toUpperCase() + text.substring(1);
}

/// Designar por dia: quem gere o carrinho escolhe pessoas e duplas por turno
/// dos pontos TPE. O servidor valida as regras; o app mostra o resultado.
class CartAssignScreen extends ConsumerStatefulWidget {
  const CartAssignScreen({super.key, this.initialDate, this.spotOrder});

  final String? initialDate;

  /// id do ponto -> posição na lista `spots` do calendário (selo do ponto).
  final Map<int, int>? spotOrder;

  @override
  ConsumerState<CartAssignScreen> createState() => _CartAssignScreenState();
}

class _CartAssignScreenState extends ConsumerState<CartAssignScreen> {
  List<AssignDaySummary>? _days;
  AssignDay? _day;
  String? _selected;
  Object? _error;
  bool _loadingDay = false;

  @override
  void initState() {
    super.initState();
    _loadDays();
  }

  MobileAppController get _controller =>
      ref.read(mobileAppControllerProvider.notifier);

  Future<void> _loadDays() async {
    setState(() => _error = null);
    try {
      final days = await _controller.loadAssignDays();
      if (!mounted) return;
      final wanted = widget.initialDate;
      final pick = days.any((d) => d.date == wanted)
          ? wanted
          : (days.isEmpty ? null : days.first.date);
      setState(() {
        _days = days;
        _selected = pick;
      });
      if (pick != null) await _loadDay(pick);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _loadDay(String date) async {
    setState(() {
      _selected = date;
      _loadingDay = true;
      _error = null;
    });
    try {
      final day = await _controller.loadAssignDay(date);
      if (!mounted || _selected != date) return;
      setState(() {
        _day = day;
        _loadingDay = false;
      });
    } catch (error) {
      if (mounted && _selected == date) {
        setState(() {
          _error = error;
          _loadingDay = false;
        });
      }
    }
  }

  /// Aplica o dia devolvido pela mutação e atualiza o medidor da faixa.
  void _applyResult(AssignResult result) {
    final day = result.day;
    if (day != null && mounted) {
      setState(() {
        _day = day;
        _days = [
          for (final d in _days ?? const <AssignDaySummary>[])
            d.date == day.date
                ? AssignDaySummary(
                    date: d.date,
                    filled: day.filled,
                    total: day.total,
                    holiday: day.holiday ?? d.holiday,
                  )
                : d,
        ];
      });
    }
    final message = [?result.message, ?result.warning].join('\n');
    if (message.isNotEmpty && mounted) {
      showAppToast(context, message, tone: AppStatusTone.green);
    }
  }

  void _toast(String text, {bool error = false}) {
    showAppToast(context, text, tone: error ? AppStatusTone.red : null);
  }

  /// Ordem do calendário; sem ela, a ordem de aparição no dia.
  int _spotIndex(int id) {
    final order =
        widget.spotOrder ??
        spotOrderOf([
          for (final g in _day?.groups ?? const <AssignGroup>[])
            for (final sh in g.shifts) sh.spotId,
        ]);
    return spotBadgeIndex(order, id);
  }

  Future<void> _openAdd(AssignShift shift, {AssignSeat? lone}) async {
    final day = _day;
    if (day == null) return;
    final result = await showModalBottomSheet<AssignResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: .96,
        minChildSize: .6,
        maxChildSize: .96,
        expand: false,
        builder: (context, scroll) => AssignSheet(
          date: day.date,
          shift: shift,
          lone: lone,
          spotIndex: _spotIndex(shift.spotId),
        ),
      ),
    );
    if (result != null) _applyResult(result);
  }

  Future<void> _openSeat(AssignShift shift, AssignSeat seat) async {
    final action = await showAppSheet<String>(
      context,
      title: '${seat.name} · ${shift.start}–${shift.end} · ${shift.spot}',
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (seat.partner != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: AppColors.graySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('Dupla com ${seat.partner}'),
              ),
            if (seat.reminder != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ReminderButton(
                  seat: seat,
                  onFail: () =>
                      _toast('Não foi possível abrir o WhatsApp.', error: true),
                ),
              ),
            if (!shift.past) ...[
              if (seat.partner == null &&
                  shift.openSlots > 0 &&
                  seat.petitionId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppButton.secondary(
                    label: 'Adicionar acompanhante',
                    icon: AppIcons.pessoas,
                    onPressed: () => Navigator.pop(ctx, 'companion'),
                  ),
                ),
              AppButton.quiet(
                label: 'Remover',
                icon: AppIcons.lixeira,
                onPressed: () => Navigator.pop(ctx, 'remove'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'companion') {
      await _openAdd(shift, lone: seat);
    } else if (action == 'remove') {
      await _confirmRemove(shift, seat);
    }
  }

  Future<void> _openReminders(AssignDay day) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: .8,
      minChildSize: .5,
      maxChildSize: .96,
      expand: false,
      builder: (context, scroll) => RemindersSheet(
        day: day,
        scroll: scroll,
        onFail: () => _toast('Não foi possível abrir o WhatsApp.', error: true),
      ),
    ),
  );

  Future<void> _confirmRemove(AssignShift shift, AssignSeat seat) async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Remover ${seat.name}?',
      message: 'Sai do turno de ${shift.start}–${shift.end} em ${shift.spot}.',
      confirmLabel: 'Remover',
      destructive: true,
    );
    if (!ok) return;
    try {
      _applyResult(await _controller.removeCartAssignment(seat.signupId));
    } catch (error) {
      if (mounted) _toast(_errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return AppPage(
      title: 'Designar',
      body: _error != null && days == null
          ? AppErrorState(message: loadErrorText(_error), onRetry: _loadDays)
          : days == null
          ? const AppSkeleton.list()
          : days.isEmpty
          ? const AppEmpty(
              icon: AppIcons.calendario,
              message: 'Nenhum dia para designar. Os pontos TPE ainda não têm turnos.',
            )
          : Column(
              children: [
                _WeekStrip(days: days, selected: _selected, onPick: _loadDay),
                Expanded(child: _dayBody()),
              ],
            ),
    );
  }

  Widget _dayBody() {
    final day = _day;
    if (_error != null) {
      return AppErrorState(
        message: loadErrorText(_error),
        onRetry: () => _loadDay(_selected!),
      );
    }
    if (day == null || _loadingDay || day.date != _selected) {
      return const AppSkeleton.list();
    }
    return RefreshIndicator(
      onRefresh: () => _loadDay(day.date),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _dayTitle(day.date),
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${day.filled}/${day.total}',
                style: const TextStyle(
                  color: AppColors.inkWeak,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (_reminderSeats(day).isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ValueListenableBuilder<Set<int>>(
                valueListenable: sentReminders,
                builder: (context, sent, child) {
                  final missing = _reminderSeats(day)
                      .where(
                        (e) =>
                            e.$2.reminder!.canSend &&
                            !sent.contains(e.$2.signupId),
                      )
                      .length;
                  return AppButton.secondary(
                    onPressed: () => _openReminders(day),
                    icon: AppIcons.whatsapp,
                    label: 'Lembretes ($missing)',
                  );
                },
              ),
            ),
          ],
          if (day.holiday != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: AppChip(day.holiday!, icon: Icons.celebration_outlined),
            ),
          ],
          if (day.groups.isEmpty)
            const AppEmpty(
              icon: AppIcons.calendario,
              message: 'Sem turnos neste dia',
            ),
          for (final group in day.groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 8),
              child: Text(
                '${group.start}–${group.end}',
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final shift in group.shifts)
              _ShiftCard(
                shift: shift,
                spotIndex: _spotIndex(shift.spotId),
                onAdd: () => _openAdd(shift),
                onSeat: (seat) => _openSeat(shift, seat),
              ),
          ],
        ],
      ),
    );
  }
}

/// Semana (segunda a domingo) do dia escolhido, com setas para a semana
/// anterior e a próxima que tenham turnos. Sem rolagem lateral.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.days,
    required this.selected,
    required this.onPick,
  });

  final List<AssignDaySummary> days;
  final String? selected;
  final ValueChanged<String> onPick;

  static DateTime _monday(DateTime d) =>
      DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));

  @override
  Widget build(BuildContext context) {
    final byDate = {for (final d in days) d.date: d};
    final current =
        parseIsoDate(selected ?? '') ?? parseIsoDate(days.first.date)!;
    final monday = _monday(current);
    final weekDates = [
      for (var i = 0; i < 7; i++) monday.add(Duration(days: i)),
    ];
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final mondays = {
      for (final d in days)
        if (parseIsoDate(d.date) != null) _monday(parseIsoDate(d.date)!),
    }.toList()..sort();
    final before = mondays.where((m) => m.isBefore(monday)).toList();
    final after = mondays.where((m) => m.isAfter(monday)).toList();
    void goTo(DateTime week) {
      final first = days
          .map((d) => d.date)
          .firstWhere((d) => _monday(parseIsoDate(d)!) == week);
      onPick(first);
    }

    final end = weekDates.last;
    final label =
        '${monday.day} ${_monthAbbr[monday.month - 1]} – ${end.day} ${_monthAbbr[end.month - 1]}';
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Semana anterior',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: before.isEmpty ? null : () => goTo(before.last),
                icon: const AppIcon(
                  AppIcons.voltar,
                  size: 20,
                  strokeWidth: 2.2,
                ),
              ),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Próxima semana',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: after.isEmpty ? null : () => goTo(after.first),
                icon: const AppIcon(
                  AppIcons.chevronDireita,
                  size: 20,
                  strokeWidth: 2.2,
                ),
              ),
            ],
          ),
          Row(
            children: [
              for (final d in weekDates)
                Expanded(
                  child: _DayCell(
                    date: d,
                    day: byDate[iso(d)],
                    selected: iso(d) == selected,
                    onTap: byDate[iso(d)] == null ? null : () => onPick(iso(d)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

const _monthAbbr = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final DateTime date;
  final AssignDaySummary? day;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink;
    final soft = selected ? Colors.white70 : AppColors.inkWeak;
    final d = day;
    return Opacity(
      opacity: d == null ? .35 : 1,
      child: Semantics(
        button: d != null,
        selected: selected,
        label: d?.holiday == null ? null : 'feriado ${d!.holiday}',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Material(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      weekdayAbbr(date),
                      style: TextStyle(
                        color: soft,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .3,
                      ),
                    ),
                    Text(
                      '${date.day}'.padLeft(2, '0'),
                      style: TextStyle(
                        color: fg,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    if (d != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (d.holiday != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 2),
                                child: Icon(
                                  Icons.celebration_outlined,
                                  size: 10,
                                  color: soft,
                                ),
                              ),
                            Text(
                              '${d.filled}/${d.total}',
                              style: TextStyle(
                                color: soft,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox(height: 13),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({
    required this.shift,
    required this.spotIndex,
    required this.onAdd,
    required this.onSeat,
  });

  final AssignShift shift;
  final int spotIndex;
  final VoidCallback onAdd;
  final ValueChanged<AssignSeat> onSeat;

  @override
  Widget build(BuildContext context) {
    final partial = shift.occupied > 0 && shift.openSlots > 0;
    final meter = AppChip(
      '${shift.occupied}/${shift.capacity}',
      tone: shift.occupied == 0
          ? AppChipTone.gray
          : (partial ? AppChipTone.amber : AppChipTone.neutral),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppColors.cardShadow,
        border: Border.all(
          color: partial && !shift.past
              ? AppColors.amberLine
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SpotBadge(index: spotIndex, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  shift.spot.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              meter,
            ],
          ),
          const SizedBox(height: 8),
          for (final seat in shift.seats)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: AppColors.graySoft,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onSeat(seat),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          InitialsAvatar(seat.initials, size: 34),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  seat.name,
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (seat.partner != null)
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.link_rounded,
                                        size: 13,
                                        color: AppColors.inkWeak,
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          'com ${seat.partner}',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppColors.inkWeak,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (shift.openSlots > 0 && !shift.past)
            _AddButton(
              amber: shift.occupied > 0,
              label: shift.occupied == 0 && shift.openSlots > 1
                  ? '${shift.openSlots} vagas'
                  : null,
              onTap: onAdd,
            ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.amber, required this.onTap, this.label});

  final bool amber;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = amber ? AppColors.amber : AppColors.gray;
    return Semantics(
      button: true,
      label: 'Adicionar',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBox(amber ? AppColors.amberLine : AppColors.grayLine),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            decoration: BoxDecoration(
              color: amber ? AppColors.amberSoft : null,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, color: fg),
                const SizedBox(width: 6),
                Text(
                  'Adicionar',
                  style: TextStyle(color: fg, fontWeight: FontWeight.w800),
                ),
                if (label != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    label!,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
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

class _DashedBox extends CustomPainter {
  _DashedBox(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.6),
          const Radius.circular(12),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Folha "Adicionar": passo 1 pessoa, passo 2 acompanhante, confirmação.
// ---------------------------------------------------------------------------

class AssignSheet extends ConsumerStatefulWidget {
  const AssignSheet({
    super.key,
    required this.date,
    required this.shift,
    required this.spotIndex,
    this.lone,
  });

  final String date;
  final AssignShift shift;
  final int spotIndex;

  /// Pessoa que já está sozinha no turno: a folha só pede o acompanhante.
  final AssignSeat? lone;

  @override
  ConsumerState<AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends ConsumerState<AssignSheet> {
  final _search = TextEditingController();
  AssignCandidate? _person;
  List<AssignCandidate>? _candidates;
  Object? _loadError;
  bool _onlyAvailable = true;
  bool _saving = false;
  String? _error;
  String? _confirmText;
  AssignCandidate? _confirmCompanion;

  int? get _personPetition => widget.lone?.petitionId ?? _person?.id;
  bool get _companionStep => widget.lone != null || _person != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _candidates = null;
      _loadError = null;
    });
    try {
      final list = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadAssignCandidates(
            spotId: widget.shift.spotId,
            date: widget.date,
            start: widget.shift.start,
            end: widget.shift.end,
            withPetitionId: _companionStep ? _personPetition : null,
          );
      if (mounted) setState(() => _candidates = list);
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  List<AssignCandidate> _visible() {
    var list = _candidates ?? const <AssignCandidate>[];
    if (_onlyAvailable) list = list.where((c) => c.status == 'ok').toList();
    if (_search.text.trim().isNotEmpty) {
      list = list.where((c) => matchesQuery(_search.text, c.name)).toList();
    }
    if (_companionStep) {
      final sorted = [...list];
      sorted.sort((a, b) => (b.suggested ? 1 : 0) - (a.suggested ? 1 : 0));
      return sorted;
    }
    return list;
  }

  void _pickPerson(AssignCandidate person) {
    if (widget.shift.openSlots >= 2) {
      setState(() {
        _person = person;
        _search.clear();
        _error = null;
      });
      _load();
    } else {
      _save(person: person);
    }
  }

  void _back() {
    setState(() {
      _person = null;
      _confirmText = null;
      _confirmCompanion = null;
      _error = null;
      _search.clear();
    });
    _load();
  }

  Future<void> _save({
    AssignCandidate? person,
    AssignCandidate? companion,
    bool confirm = false,
  }) async {
    final lone = widget.lone;
    final petition = lone?.petitionId ?? person?.id ?? _person?.id;
    if (petition == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(mobileAppControllerProvider.notifier)
          .assignCartPerson({
            'petition_id': petition,
            'companion_id': ?companion?.id,
            'spot_id': widget.shift.spotId,
            'date': widget.date,
            'start': widget.shift.start,
            'end': widget.shift.end,
            if (confirm) 'confirm_pair': true,
          });
      if (mounted) Navigator.of(context).pop(result);
    } on AssignNeedsConfirmation catch (needs) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _confirmText = needs.confirm;
        _confirmCompanion = companion;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final shift = widget.shift;
    final person = widget.lone == null ? _person : null;
    final date = parseIsoDate(widget.date);
    final when = [
      if (date != null) _dayTitle(widget.date).replaceFirst(', ', ' · '),
      '${shift.start}–${shift.end}',
    ].join(' · ');
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
            child: Row(
              children: [
                if (_person != null && widget.lone == null)
                  IconButton(
                    tooltip: 'Voltar',
                    onPressed: _saving ? null : _back,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                Expanded(
                  child: Text(
                    _companionStep ? 'Acompanhante' : 'Adicionar',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SpotBadge(index: widget.spotIndex, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        shift.spot.toUpperCase(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(when, style: const TextStyle(color: AppColors.inkWeak)),
                  if (widget.lone != null || person != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              widget.lone?.name ?? person!.name,
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (widget.lone == null && !_saving)
                            IconButton(
                              tooltip: 'Trocar pessoa',
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 36,
                              ),
                              onPressed: _back,
                              icon: const AppIcon(
                                AppIcons.fechar,
                                size: 16,
                                color: AppColors.primary,
                              ),
                            )
                          else
                            const SizedBox(width: 8),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_companionStep)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Text(
                      'Acompanhante (opcional)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: 'Buscar pelo nome',
                    isDense: true,
                    prefixIcon: Padding(
                      padding: EdgeInsets.all(12),
                      child: AppIcon(
                        AppIcons.busca,
                        size: 20,
                        color: AppColors.inkWeak,
                      ),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                AppFilterBar<bool>(
                  padding: EdgeInsets.zero,
                  selected: _onlyAvailable,
                  options: const [
                    AppFilterOption(true, 'Disponíveis'),
                    AppFilterOption(false, 'Todos'),
                  ],
                  onChanged: (v) => setState(() => _onlyAvailable = v),
                ),
              ],
            ),
          ),
          Expanded(child: _list()),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (_confirmText != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _confirmText!,
                style: const TextStyle(
                  color: AppColors.amber,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: _footer(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    if (_confirmText != null) {
      return AppButton.primary(
        expand: true,
        loading: _saving,
        label: 'Confirmar e designar',
        onPressed: () => _save(companion: _confirmCompanion, confirm: true),
      );
    }
    if (_companionStep) {
      return AppButton.secondary(
        expand: true,
        label: 'Sem acompanhante',
        onPressed: _saving ? null : () => _save(),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _list() {
    if (_loadError != null) {
      return AppErrorState(message: loadErrorText(_loadError), onRetry: _load);
    }
    if (_candidates == null) {
      return const AppSkeleton.list();
    }
    final people = _visible();
    if (people.isEmpty) {
      return const AppEmpty(
        icon: AppIcons.busca,
        message: 'Ninguém encontrado',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      itemCount: people.length,
      separatorBuilder: (context, index) =>
          const Divider(height: 1, color: AppColors.border),
      itemBuilder: (context, i) => _CandidateTile(
        candidate: people[i],
        showRelation: _companionStep,
        enabled: !_saving && !people[i].blocked,
        onTap: () => _companionStep
            ? _save(companion: people[i])
            : _pickPerson(people[i]),
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({
    required this.candidate,
    required this.showRelation,
    required this.enabled,
    required this.onTap,
  });

  final AssignCandidate candidate;
  final bool showRelation;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = candidate;
    final relation = showRelation
        ? switch (c.relation) {
            'spouse' => 'Cônjuge',
            'authorized' => 'Autorizada',
            'previous' => 'Já fez dupla',
            _ => null,
          }
        : null;
    final count = c.monthCount == 0
        ? 'Nenhuma no mês'
        : '${c.monthCount} no mês';
    return Opacity(
      opacity: c.blocked ? .5 : 1,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                InitialsAvatar(c.initials, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.name,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      if (relation != null) ...[
                        const SizedBox(height: 3),
                        AppChip(
                          relation,
                          tone: c.relation == 'previous'
                              ? AppChipTone.gray
                              : AppChipTone.primary,
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(
                        count,
                        style: const TextStyle(
                          color: AppColors.inkWeak,
                          fontSize: 13,
                        ),
                      ),
                      if (c.reason != null)
                        Text(
                          c.reason!,
                          style: TextStyle(
                            color: c.blocked
                                ? AppColors.inkWeak
                                : AppColors.amber,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Assentos do dia com lembrete, com o turno de cada um.
List<(AssignShift, AssignSeat)> _reminderSeats(AssignDay day) => [
  for (final g in day.groups)
    for (final sh in g.shifts)
      for (final seat in sh.seats)
        if (seat.reminder != null) (sh, seat),
];

class _ReminderButton extends StatelessWidget {
  const _ReminderButton({required this.seat, required this.onFail});

  final AssignSeat seat;
  final VoidCallback onFail;

  @override
  Widget build(BuildContext context) {
    final reminder = seat.reminder!;
    return ValueListenableBuilder<Set<int>>(
      valueListenable: sentReminders,
      builder: (context, sent, child) {
        final done = sent.contains(seat.signupId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton.secondary(
              onPressed: reminder.canSend
                  ? () async {
                      if (!await openReminder(seat)) onFail();
                    }
                  : null,
              icon: done ? AppIcons.check : AppIcons.whatsapp,
              label: done ? 'Enviado' : 'Lembrar no WhatsApp',
            ),
            if (!reminder.canSend && reminder.reason != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  reminder.reason!,
                  style: const TextStyle(
                    color: AppColors.amber,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Folha "Lembretes": uma linha por pessoa, agrupada por horário.
class RemindersSheet extends StatefulWidget {
  const RemindersSheet({
    super.key,
    required this.day,
    required this.onFail,
    this.scroll,
  });

  final AssignDay day;
  final VoidCallback onFail;
  final ScrollController? scroll;

  @override
  State<RemindersSheet> createState() => _RemindersSheetState();
}

class _RemindersSheetState extends State<RemindersSheet> {
  bool _onlyMissing = true;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<int>>(
      valueListenable: sentReminders,
      builder: (context, sent, child) {
        final rows = <Widget>[];
        for (final group in widget.day.groups) {
          final items = [
            for (final sh in group.shifts)
              for (final seat in sh.seats)
                if (seat.reminder != null &&
                    (!_onlyMissing || !sent.contains(seat.signupId)))
                  (sh, seat),
          ];
          if (items.isEmpty) continue;
          rows.add(
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text(
                '${group.start}–${group.end}',
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          );
          for (final (shift, seat) in items) {
            rows.add(
              _ReminderRow(
                shift: shift,
                seat: seat,
                sent: sent.contains(seat.signupId),
                onFail: widget.onFail,
              ),
            );
          }
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Lembretes',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppFilterBar<bool>(
                padding: EdgeInsets.zero,
                selected: _onlyMissing,
                options: const [
                  AppFilterOption(true, 'Faltam'),
                  AppFilterOption(false, 'Todos'),
                ],
                onChanged: (v) => setState(() => _onlyMissing = v),
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? const AppEmpty(
                      icon: AppIcons.check,
                      message: 'Todos enviados',
                    )
                  : ListView(
                      controller: widget.scroll,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: rows,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.shift,
    required this.seat,
    required this.sent,
    required this.onFail,
  });

  final AssignShift shift;
  final AssignSeat seat;
  final bool sent;
  final VoidCallback onFail;

  @override
  Widget build(BuildContext context) {
    final reminder = seat.reminder!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          InitialsAvatar(seat.initials, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  seat.name,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${shift.start} · ${shift.spot}',
                  style: const TextStyle(
                    color: AppColors.inkWeak,
                    fontSize: 13,
                  ),
                ),
                if (!reminder.canSend && reminder.reason != null)
                  Text(
                    reminder.reason!,
                    style: const TextStyle(
                      color: AppColors.amber,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (sent)
            const AppChip(
              'Enviado',
              tone: AppChipTone.primary,
              icon: Icons.check_rounded,
            )
          else
            AppButton.primary(
              onPressed: reminder.canSend
                  ? () async {
                      if (!await openReminder(seat)) onFail();
                    }
                  : null,
              icon: AppIcons.whatsapp,
              label: 'WhatsApp',
            ),
        ],
      ),
    );
  }
}
