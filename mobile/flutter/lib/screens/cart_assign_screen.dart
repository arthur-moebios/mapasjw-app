import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../models/attendance.dart';
import '../models/cart.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';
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
  final _strip = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadDays();
  }

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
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
      if (pick != null) {
        final index = days.indexWhere((d) => d.date == pick);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_strip.hasClients) {
            _strip.jumpTo(
              (index * 72.0).clamp(0, _strip.position.maxScrollExtent),
            );
          }
        });
        await _loadDay(pick);
      }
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _toast(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.danger : null,
      ),
    );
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
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${seat.name} · ${shift.start}–${shift.end} · ${shift.spot}',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (seat.partner != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.graySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('Dupla com ${seat.partner}'),
                ),
              if (seat.reminder != null) ...[
                const SizedBox(height: 8),
                _ReminderButton(
                  seat: seat,
                  onFail: () =>
                      _toast('Não foi possível abrir o WhatsApp.', error: true),
                ),
              ],
              if (!shift.past) ...[
                if (seat.partner == null &&
                    shift.openSlots > 0 &&
                    seat.petitionId != null) ...[
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, 'companion'),
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: const Text('Adicionar acompanhante'),
                  ),
                ],
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  onPressed: () => Navigator.pop(context, 'remove'),
                  child: const Text('Remover'),
                ),
              ],
            ],
          ),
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remover ${seat.name}?'),
        content: Text(
          'Sai do turno de ${shift.start}–${shift.end} em ${shift.spot}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      _applyResult(await _controller.removeCartAssignment(seat.signupId));
    } catch (error) {
      if (mounted) _toast(_errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return Scaffold(
      appBar: AppBar(title: const Text('Designar')),
      body: _error != null && days == null
          ? StateMessage(
              icon: Icons.cloud_off_outlined,
              title: 'Não foi possível carregar',
              message: loadErrorText(_error),
              action: TextButton.icon(
                onPressed: _loadDays,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar novamente'),
              ),
            )
          : days == null
          ? const Center(child: CircularProgressIndicator())
          : days.isEmpty
          ? const StateMessage(
              icon: Icons.event_busy_outlined,
              title: 'Nenhum dia para designar',
              message: 'Os pontos TPE ainda não têm turnos.',
            )
          : Column(
              children: [
                SizedBox(
                  height: 82,
                  child: ListView.separated(
                    controller: _strip,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    itemCount: days.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, i) => _DayPill(
                      day: days[i],
                      selected: days[i].date == _selected,
                      onTap: () => _loadDay(days[i].date),
                    ),
                  ),
                ),
                Expanded(child: _dayBody()),
              ],
            ),
    );
  }

  Widget _dayBody() {
    final day = _day;
    if (_error != null) {
      return StateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Não foi possível carregar',
        message: loadErrorText(_error),
        action: TextButton.icon(
          onPressed: () => _loadDay(_selected!),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Tentar novamente'),
        ),
      );
    }
    if (day == null || _loadingDay || day.date != _selected) {
      return const Center(child: CircularProgressIndicator());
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
                  color: AppColors.muted,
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
                  return OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () => _openReminders(day),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: Text('Lembretes ($missing)'),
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
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Sem turnos neste dia')),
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

class _DayPill extends StatelessWidget {
  const _DayPill({
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final AssignDaySummary day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = parseIsoDate(day.date);
    final fg = selected ? Colors.white : AppColors.ink;
    final soft = selected ? Colors.white70 : AppColors.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: day.holiday == null
          ? day.date
          : '${day.date}, feriado ${day.holiday}',
      child: Material(
        color: selected ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            width: 64,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  date == null ? '' : weekdayAbbr(date),
                  style: TextStyle(
                    color: soft,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .4,
                  ),
                ),
                Text(
                  date == null ? '' : '${date.day}'.padLeft(2, '0'),
                  style: TextStyle(
                    color: fg,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (day.holiday != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: Icon(
                          Icons.celebration_outlined,
                          size: 11,
                          color: soft,
                        ),
                      ),
                    Text(
                      '${day.filled}/${day.total}',
                      style: TextStyle(
                        color: soft,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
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
        borderRadius: BorderRadius.circular(18),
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
                color: const Color(0xFFF0F3F2),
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
                                        color: AppColors.muted,
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          'com ${seat.partner}',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppColors.muted,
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
                  Text(when, style: const TextStyle(color: AppColors.muted)),
                  if (widget.lone != null || person != null) ...[
                    const SizedBox(height: 8),
                    InputChip(
                      label: Text(
                        widget.lone?.name ?? person!.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                      backgroundColor: AppColors.doneSoft,
                      labelStyle: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                      onDeleted: widget.lone == null && !_saving ? _back : null,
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
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    backgroundColor: Colors.white,
                    selectedBackgroundColor: AppColors.doneSoft,
                    selectedForegroundColor: AppColors.primary,
                    foregroundColor: AppColors.muted,
                    side: const BorderSide(color: AppColors.border),
                  ),
                  segments: const [
                    ButtonSegment(value: true, label: Text('Disponíveis')),
                    ButtonSegment(value: false, label: Text('Todos')),
                  ],
                  selected: {_onlyAvailable},
                  onSelectionChanged: (set) =>
                      setState(() => _onlyAvailable = set.first),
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
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _saving
              ? null
              : () => _save(companion: _confirmCompanion, confirm: true),
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Confirmar e designar'),
        ),
      );
    }
    if (_companionStep) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: _saving ? null : () => _save(),
          child: const Text('Sem acompanhante'),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _list() {
    if (_loadError != null) {
      return StateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Não foi possível carregar',
        message: loadErrorText(_loadError),
        action: TextButton(
          onPressed: _load,
          child: const Text('Tentar de novo'),
        ),
      );
    }
    if (_candidates == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final people = _visible();
    if (people.isEmpty) {
      return const Center(child: Text('Ninguém encontrado'));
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
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                      ),
                      if (c.reason != null)
                        Text(
                          c.reason!,
                          style: TextStyle(
                            color: c.blocked
                                ? AppColors.muted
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
            OutlinedButton.icon(
              onPressed: reminder.canSend
                  ? () async {
                      if (!await openReminder(seat)) onFail();
                    }
                  : null,
              icon: Icon(
                done ? Icons.check_rounded : Icons.chat_outlined,
                size: 18,
              ),
              label: Text(done ? 'Enviado' : 'Lembrar no WhatsApp'),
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
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  backgroundColor: Colors.white,
                  selectedBackgroundColor: AppColors.doneSoft,
                  selectedForegroundColor: AppColors.primary,
                  foregroundColor: AppColors.muted,
                  side: const BorderSide(color: AppColors.border),
                ),
                segments: const [
                  ButtonSegment(value: true, label: Text('Faltam')),
                  ButtonSegment(value: false, label: Text('Todos')),
                ],
                selected: {_onlyMissing},
                onSelectionChanged: (set) =>
                    setState(() => _onlyMissing = set.first),
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('Todos enviados'))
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
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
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
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: reminder.canSend
                  ? () async {
                      if (!await openReminder(seat)) onFail();
                    }
                  : null,
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text('WhatsApp'),
            ),
        ],
      ),
    );
  }
}
