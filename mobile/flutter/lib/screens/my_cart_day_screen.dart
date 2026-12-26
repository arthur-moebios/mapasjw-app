import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../data/mobile_api.dart';
import '../location/ui/directions.dart';
import '../models/attendance.dart' show parseIsoDate;
import '../models/cart.dart' show weekdayAbbr;
import '../models/my_cart_day.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'my_cart_deliveries_screen.dart';
import 'my_cart_identify_screen.dart';

/// Aviso com título, texto e uma ação (vazio, erro, conta em análise).
class MyCartNotice extends StatelessWidget {
  const MyCartNotice({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final String icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 32, color: AppColors.arrow, strokeWidth: 1.6),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              color: AppColors.inkMid,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

/// "Meu dia no carrinho" em tela própria. No modo restrito (só com o token
/// `mcd_`) é a única tela do app e leva o botão **Sair**.
class MyCartDayScreen extends ConsumerWidget {
  const MyCartDayScreen({super.key, this.restricted = false});

  final bool restricted;

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Sair do carrinho?',
      message: 'Para voltar, confirme seu telefone de novo.',
      confirmLabel: 'Sair',
    );
    if (!confirmed) return;
    await ref.read(mobileAppControllerProvider.notifier).signOutMyCart();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      title: restricted ? 'Mapas JW' : 'Meu dia',
      showBack: !restricted,
      actions: [
        if (restricted)
          InkWell(
            onTap: () => _signOut(context, ref),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Text(
                'Sair',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
      body: MyCartDayView(
        restricted: restricted,
        onUnlinked: () {
          if (!restricted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
      ),
    );
  }
}

/// Conteúdo de "Meu dia": serve à tela própria e à seção dentro do Carrinho.
class MyCartDayView extends ConsumerStatefulWidget {
  const MyCartDayView({super.key, this.restricted = false, this.onUnlinked});

  final bool restricted;

  /// A conta deixou de estar ligada (o ícone some do app).
  final VoidCallback? onUnlinked;

  @override
  ConsumerState<MyCartDayView> createState() => _MyCartDayViewState();
}

String _two(int v) => v.toString().padLeft(2, '0');

String _iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

class _MyCartDayViewState extends ConsumerState<MyCartDayView> {
  MyCartDay? _data;
  Object? _error;
  bool _loading = true;
  String? _date;
  int _request = 0;
  final Set<int> _answering = {};

  MobileAppController get _controller =>
      ref.read(mobileAppControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// `keepContent`: recarrega sem trocar o conteúdo por um indicador.
  Future<void> _load({bool keepContent = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      if (!keepContent) _data = null;
    });
    try {
      final data = await _controller.loadMyCartDay(date: _date);
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error;
        _loading = false;
        _data = null;
      });
    }
  }

  void _go(String? date) {
    _date = date;
    _load(keepContent: true);
  }

  Future<void> _identifyAgain() async {
    final done = await openMyCartIdentify(context, MyCartIdentifyMode.link);
    if (done == true && mounted) _go(_date);
  }

  Future<void> _openDeliveries(MyCartShift shift) async {
    final spot = shift.spot;
    if (spot == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            MyCartDeliveriesScreen(pointId: spot.id, spotName: spot.name),
      ),
    );
    if (mounted) _load(keepContent: true);
  }

  Future<void> _unlink() async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Desvincular telefone?',
      message: 'Sua conta deixa de mostrar seus turnos do carrinho. Você pode ligar de novo quando quiser.',
      confirmLabel: 'Desvincular',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _controller.unlinkMyCart();
      widget.onUnlinked?.call();
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(context, myCartErrorText(error), tone: AppStatusTone.red);
    }
  }

  /// Toque na resposta: a mesma resposta de novo desmarca (como no site).
  Future<void> _answer(int shiftId, String answer, String? current) async {
    if (_answering.contains(shiftId)) return;
    final next = current == answer ? null : answer;
    setState(() => _answering.add(shiftId));
    try {
      await _controller.setMyCartPresence(shiftId, next);
      if (!mounted) return;
      showAppToast(
        context,
        next == null
            ? 'Presença desmarcada.'
            : 'Presença registrada. Obrigado!',
        tone: AppStatusTone.green,
      );
      await _load(keepContent: true);
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(context, myCartErrorText(error), tone: AppStatusTone.red);
    } finally {
      if (mounted) setState(() => _answering.remove(shiftId));
    }
  }

  Future<void> _reportAbsence(MyCartDay data) async {
    final today = parseIsoDate(data.today) ?? DateTime.now();
    final done = await showAppSheet<bool>(
      context,
      title: 'Vou estar ausente',
      builder: (ctx) => _AbsenceForm(today: today),
    );
    if (done == true && mounted) await _load(keepContent: true);
  }

  Future<void> _deleteAbsence(MyCartAbsence absence) async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Apagar esta ausência?',
      message: 'Os turnos já liberados não voltam sozinhos.',
      confirmLabel: 'Apagar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await _controller.deleteMyCartAbsence(absence.id);
      if (!mounted) return;
      showAppToast(context, 'Ausência apagada.', tone: AppStatusTone.green);
      await _load(keepContent: true);
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(context, myCartErrorText(error), tone: AppStatusTone.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      if (_loading) return const AppSkeleton.cards();
      return _errorView(_error);
    }
    final onlyMine = data.shifts.where((s) => s.mine).toList();
    final others = data.shifts.where((s) => !s.mine).toList();
    return RefreshIndicator(
      onRefresh: () => _load(keepContent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          _Header(data: data),
          const SizedBox(height: 12),
          _DayNavigator(
            data: data,
            busy: _loading,
            onGo: _go,
            onToday: () => _go(null),
          ),
          if (data.holiday != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: AppChip(data.holiday!, icon: Icons.celebration_outlined),
            ),
          ],
          if (data.toConfirm.isNotEmpty) ...[
            const SizedBox(height: 18),
            _PresenceCard(
              items: data.toConfirm,
              busy: _answering,
              onAnswer: _answer,
            ),
          ],
          const SizedBox(height: 22),
          _SectionTitle(data.isToday ? 'Turnos de hoje' : 'Turnos do dia'),
          if (data.shifts.isEmpty)
            const _EmptyShifts()
          else ...[
            for (final shift in onlyMine)
              _ShiftCard(
                shift: shift,
                busy:
                    shift.shiftId != null && _answering.contains(shift.shiftId),
                onRegister: () => _openDeliveries(shift),
                onAnswer: _answer,
              ),
            for (final shift in others)
              _ShiftCard(
                shift: shift,
                busy: false,
                onRegister: () => _openDeliveries(shift),
                onAnswer: _answer,
              ),
          ],
          if (data.upcoming.isNotEmpty) ...[
            const SizedBox(height: 22),
            const _SectionTitle('Seus próximos turnos'),
            const SizedBox(height: 10),
            AppListCard(
              children: [
                for (final item in data.upcoming)
                  _UpcomingTile(item: item, onTap: () => _go(item.date)),
              ],
            ),
          ],
          if (data.canReportAbsence || data.absences.isNotEmpty) ...[
            const SizedBox(height: 22),
            _AbsenceCard(
              data: data,
              onReport: () => _reportAbsence(data),
              onDelete: _deleteAbsence,
            ),
          ],
          if (data.viaAccount && !widget.restricted) ...[
            const SizedBox(height: 18),
            Center(
              child: AppButton.quiet(
                onPressed: _unlink,
                icon: AppIcons.pessoa,
                label: 'Desvincular meu telefone',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _errorView(Object? error) {
    final kind = error == null
        ? MyCartFailureKind.other
        : MobileApi.myCartFailure(error);
    final text = myCartErrorText(error);
    switch (kind) {
      case MyCartFailureKind.accessLost:
        // A conta continua logada: só falta confirmar o telefone de novo.
        return MyCartNotice(
          icon: AppIcons.calendario,
          title: 'Você saiu da escala',
          message: text,
          action: AppButton.primary(
            onPressed: _identifyAgain,
            icon: AppIcons.telefone,
            label: 'Confirmar telefone',
          ),
        );
      case MyCartFailureKind.notLinked:
        return MyCartNotice(
          icon: AppIcons.telefone,
          title: 'Telefone não confirmado',
          message: text,
          action: AppButton.primary(
            onPressed: _identifyAgain,
            icon: AppIcons.telefone,
            label: 'Participo do carrinho (TPE)',
          ),
        );
      case MyCartFailureKind.accountPending:
        return MyCartNotice(
          icon: AppIcons.pessoa,
          title: 'Conta em análise',
          message: text,
        );
      default:
        return MyCartNotice(
          icon: AppIcons.nuvemCortada,
          title: 'Não foi possível carregar',
          message: text,
          action: AppButton.primary(
            onPressed: () => _load(),
            label: 'Tentar de novo',
          ),
        );
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 2, left: 2),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.ink,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.data});

  final MyCartDay data;

  @override
  Widget build(BuildContext context) {
    final name = data.firstName;
    return AppCard(
      child: Row(
        children: [
          AppAvatar(name: name ?? 'Meu dia', size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name == null ? 'Olá' : 'Olá, $name',
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (data.congregation != null)
                  Text(
                    data.congregation!.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.inkWeak),
                  ),
              ],
            ),
          ),
          const AppIcon(AppIcons.carrinho, size: 24, color: AppColors.primary),
        ],
      ),
    );
  }
}

class _DayNavigator extends StatelessWidget {
  const _DayNavigator({
    required this.data,
    required this.busy,
    required this.onGo,
    required this.onToday,
  });

  final MyCartDay data;
  final bool busy;
  final ValueChanged<String?> onGo;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final previous = data.previousDate;
    final next = data.nextDate;
    return Row(
      children: [
        IconButton(
          tooltip: 'Dia anterior',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: busy || previous == null ? null : () => onGo(previous),
          icon: const AppIcon(AppIcons.voltar, size: 20, strokeWidth: 2.2),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                data.dateLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              if (data.isToday)
                const AppChip('hoje', tone: AppChipTone.primary)
              else
                InkWell(
                  onTap: busy ? null : onToday,
                  borderRadius: BorderRadius.circular(999),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    child: Text(
                      'Voltar para hoje',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Próximo dia',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: busy || next == null ? null : () => onGo(next),
          icon: const AppIcon(
            AppIcons.chevronDireita,
            size: 20,
            strokeWidth: 2.2,
          ),
        ),
      ],
    );
  }
}

class _UpcomingTile extends StatelessWidget {
  const _UpcomingTile({required this.item, required this.onTap});

  final MyCartUpcoming item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = parseIsoDate(item.date);
    final range = [?item.start, ?item.end].join('–');
    return AppListRow(
      leading: SizedBox(
        width: 40,
        child: Column(
          children: [
            Text(
              date == null ? '' : weekdayAbbr(date),
              style: const TextStyle(
                color: AppColors.inkWeak,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              date?.day.toString() ?? item.date,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
      title: item.spot?.name ?? 'Ponto do carrinho',
      subtitle: range.isEmpty ? null : range,
      onTap: onTap,
    );
  }
}

class _EmptyShifts extends StatelessWidget {
  const _EmptyShifts();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 10),
    child: AppCard(
      child: AppEmpty(
        compact: true,
        icon: AppIcons.calendario,
        message: 'Sem turnos neste dia.',
      ),
    ),
  );
}

/// Botões "Estive lá" / "Não fui" / "Não houve carrinho".
class _PresenceButtons extends StatelessWidget {
  const _PresenceButtons({
    required this.shiftId,
    required this.presence,
    required this.busy,
    required this.onAnswer,
  });

  final int shiftId;
  final MyCartPresence presence;
  final bool busy;
  final Future<void> Function(int shiftId, String answer, String? current)
  onAnswer;

  @override
  Widget build(BuildContext context) {
    Widget op(String answer, String label, AppStatusTone tone) {
      final on = presence.answer == answer;
      final c = AppToneColors.of(tone);
      final enabled = presence.canAnswer && !busy;
      return Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? c.fg : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: ValueKey('presence-$answer-$shiftId'),
            borderRadius: BorderRadius.circular(12),
            onTap: enabled
                ? () => onAnswer(shiftId, answer, presence.answer)
                : null,
            child: Opacity(
              opacity: presence.canAnswer ? 1 : .5,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: on ? c.fg : AppColors.borderStrong,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: op('presente', 'Estive lá', AppStatusTone.green)),
            const SizedBox(width: 8),
            Expanded(child: op('falta', 'Não fui', AppStatusTone.red)),
          ],
        ),
        const SizedBox(height: 8),
        op(
          'sem_trabalho',
          'Não houve carrinho (chuva etc.)',
          AppStatusTone.amber,
        ),
      ],
    );
  }
}

/// "Confirme sua presença": turnos já iniciados e sem resposta.
class _PresenceCard extends StatelessWidget {
  const _PresenceCard({
    required this.items,
    required this.busy,
    required this.onAnswer,
  });

  final List<MyCartToConfirm> items;
  final Set<int> busy;
  final Future<void> Function(int shiftId, String answer, String? current)
  onAnswer;

  @override
  Widget build(BuildContext context) {
    final n = items.length;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppCardHeader('Confirme sua presença'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              'Você tem $n ${n == 1 ? 'turno' : 'turnos'} para confirmar. '
              'Só presença confirmada entra nas estatísticas.',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: AppColors.inkMid,
              ),
            ),
          ),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item.whenLabel,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 8),
                    child: Text(
                      '${item.spot?.name ?? 'Ponto do carrinho'} · a confirmar',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.inkMid,
                      ),
                    ),
                  ),
                  _PresenceButtons(
                    shiftId: item.shiftId,
                    presence: item.presence,
                    busy: busy.contains(item.shiftId),
                    onAnswer: onAnswer,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({
    required this.shift,
    required this.busy,
    required this.onRegister,
    required this.onAnswer,
  });

  final MyCartShift shift;
  final bool busy;
  final VoidCallback onRegister;
  final Future<void> Function(int shiftId, String answer, String? current)
  onAnswer;

  @override
  Widget build(BuildContext context) {
    final spot = shift.spot;
    final presence = shift.presence;
    final showPresence =
        shift.mine &&
        shift.shiftId != null &&
        presence != null &&
        (presence.canAnswer || presence.answer != null);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: shift.mine ? AppColors.primary : AppColors.border,
          width: shift.mine ? 1.5 : 1,
        ),
        boxShadow: AppColors.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shift.mine)
            Container(
              color: AppColors.primarySoft,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: const Text(
                'Seu turno',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 60,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shift.start ?? '',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          Text(
                            shift.end ?? '',
                            style: const TextStyle(
                              color: AppColors.inkWeak,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spot?.name ?? 'Ponto do carrinho',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (spot?.address != null)
                            Text(
                              spot!.address!,
                              style: const TextStyle(
                                color: AppColors.inkMid,
                                fontSize: 13.5,
                              ),
                            ),
                          if (spot != null && spot.hasPosition)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: DistanceLabel(
                                to: LatLng(spot.lat!, spot.lng!),
                                style: const TextStyle(
                                  color: AppColors.inkWeak,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (shift.finished ||
                    shift.deliveriesCount > 0 ||
                    (shift.mine &&
                        presence != null &&
                        presence.answer != null &&
                        presence.label.isNotEmpty)) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (shift.finished)
                        const AppChip('Finalizado', tone: AppChipTone.gray),
                      if (shift.deliveriesCount > 0)
                        AppChip(
                          deliveriesLabel(shift.deliveriesCount),
                          icon: Icons.menu_book_outlined,
                        ),
                      if (shift.mine &&
                          presence != null &&
                          presence.answer != null &&
                          presence.label.isNotEmpty)
                        AppStatusChip(presence.label, switch (presence.answer) {
                          'presente' => AppStatusTone.green,
                          'falta' => AppStatusTone.red,
                          _ => AppStatusTone.amber,
                        }, dot: true),
                    ],
                  ),
                ],
                if (shift.people.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final person in shift.people)
                        person.me
                            ? const AppChip(
                                'você',
                                tone: AppChipTone.primary,
                                icon: Icons.person_rounded,
                              )
                            : AppChip(
                                person.firstName ?? 'Sem nome',
                                icon: Icons.person_outline,
                              ),
                    ],
                  ),
                ],
                if (showPresence) ...[
                  const SizedBox(height: 12),
                  _PresenceButtons(
                    shiftId: shift.shiftId!,
                    presence: presence,
                    busy: busy,
                    onAnswer: onAnswer,
                  ),
                ],
                if (shift.canRegister && spot != null) ...[
                  const SizedBox(height: 12),
                  AppButton.primary(
                    expand: true,
                    onPressed: onRegister,
                    icon: AppIcons.mais,
                    label: 'Registrar entregas',
                  ),
                ],
                if (spot != null && spot.hasPosition) ...[
                  const SizedBox(height: 8),
                  AppButton.secondary(
                    key: const ValueKey('como-chegar'),
                    expand: true,
                    onPressed: () => showDirectionsSheet(
                      context,
                      destination: LatLng(spot.lat!, spot.lng!),
                      label: spot.name,
                    ),
                    icon: AppIcons.comoChegar,
                    label: 'Como chegar',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Vou estar ausente": lista das ausências avisadas e o botão para avisar.
class _AbsenceCard extends StatelessWidget {
  const _AbsenceCard({
    required this.data,
    required this.onReport,
    required this.onDelete,
  });

  final MyCartDay data;
  final VoidCallback onReport;
  final ValueChanged<MyCartAbsence> onDelete;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppCardHeader('Vou estar ausente'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text(
              'Avise os dias em que você não poderá. Nesses dias você não é '
              'sugerido(a) para o carrinho, e os turnos que já tinha no '
              'período são liberados para outras pessoas.',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: AppColors.inkMid,
              ),
            ),
          ),
          for (final a in data.absences) ...[
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.periodLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          a.reason ?? 'Sem motivo informado',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.inkMid,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: ValueKey('absence-delete-${a.id}'),
                    onPressed: () => onDelete(a),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      backgroundColor: Colors.transparent,
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text('Apagar'),
                  ),
                ],
              ),
            ),
          ],
          if (data.canReportAbsence)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: AppButton.secondary(
                expand: true,
                onPressed: onReport,
                icon: AppIcons.calendario,
                label: 'Avisar ausência',
              ),
            ),
        ],
      ),
    );
  }
}

/// Folha com De, Até e Motivo; trata o 409 de confirmação.
class _AbsenceForm extends ConsumerStatefulWidget {
  const _AbsenceForm({required this.today});

  final DateTime today;

  @override
  ConsumerState<_AbsenceForm> createState() => _AbsenceFormState();
}

class _AbsenceFormState extends ConsumerState<_AbsenceForm> {
  DateTime? _from;
  DateTime? _to;
  final _reason = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String _show(DateTime? d) =>
      d == null ? 'Escolher' : '${_two(d.day)}/${_two(d.month)}/${d.year}';

  Future<void> _pick(bool from) async {
    final first = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final initial = (from ? _from : (_to ?? _from)) ?? first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: first.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        if (_to != null && _to!.isBefore(picked)) _to = picked;
      } else {
        _to = picked;
        _from ??= picked;
      }
    });
  }

  Future<void> _submit({bool confirm = false}) async {
    final from = _from;
    final to = _to ?? _from;
    if (from == null || to == null) {
      setState(() => _error = 'Informe o primeiro e o último dia.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final controller = ref.read(mobileAppControllerProvider.notifier);
    try {
      final result = await controller.addMyCartAbsence(
        from: _iso(from),
        to: _iso(to),
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
        confirm: confirm,
      );
      if (!mounted) return;
      showAppToast(
        context,
        result.message ?? 'Ausência registrada. Obrigado por avisar!',
        tone: AppStatusTone.green,
      );
      Navigator.of(context).pop(true);
    } on MyCartAbsenceNeedsConfirm catch (needs) {
      if (!mounted) return;
      setState(() => _saving = false);
      final n = needs.shifts.length;
      final ok = await AppDialog.confirm(
        context,
        title: 'Confirmar ausência',
        message:
            'Você tem $n ${n == 1 ? 'turno' : 'turnos'} nesse período; '
            '${n == 1 ? 'ele será liberado' : 'eles serão liberados'} para '
            'outras pessoas.\n\n${needs.shifts.join('\n')}',
        confirmLabel: 'Confirmar',
      );
      if (ok && mounted) await _submit(confirm: true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = myCartErrorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Informe o primeiro e o último dia. Para um dia só, repita a data.',
            style: TextStyle(fontSize: 13.5, color: AppColors.inkMid),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _DateField(
                  key: const ValueKey('absence-from'),
                  label: 'De',
                  value: _show(_from),
                  onTap: () => _pick(true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DateField(
                  key: const ValueKey('absence-to'),
                  label: 'Até',
                  value: _show(_to),
                  onTap: () => _pick(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('absence-reason'),
            controller: _reason,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Motivo (opcional)',
              hintText: 'Viagem, trabalho, saúde...',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  label: 'Cancelar',
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton.primary(
                  key: const ValueKey('absence-submit'),
                  label: 'Avisar',
                  loading: _saving,
                  onPressed: () => _submit(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    child: InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Text(
        value,
        style: const TextStyle(fontSize: 16, color: AppColors.ink),
      ),
    ),
  );
}

/// Cartão do Início: "Meu dia no carrinho" com o próximo turno.
class MyCartDayEntryCard extends StatelessWidget {
  const MyCartDayEntryCard({
    super.key,
    required this.summary,
    required this.onTap,
  });

  final MyCartDaySummary? summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = summary?.subtitle ?? 'Seus turnos e entregas';
    final today = summary?.hasShiftToday == true;
    return AppListCard(
      children: [
        AppListRow(
          icon: AppIcons.carrinho,
          iconTone: today ? AppStatusTone.amber : AppStatusTone.brand,
          title: 'Meu dia no carrinho',
          subtitle: subtitle,
          onTap: onTap,
        ),
      ],
    );
  }
}
