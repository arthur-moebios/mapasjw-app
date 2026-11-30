import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../models/attendance.dart' show parseIsoDate;
import '../models/cart.dart' show weekdayAbbr;
import '../models/my_cart_day.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';
import 'my_cart_deliveries_screen.dart';
import 'my_cart_identify_screen.dart';
import 'native_state_message.dart';

/// "Meu dia no carrinho" em tela própria. No modo restrito (só com o token
/// `mcd_`) é a única tela do app e leva o botão **Sair**.
class MyCartDayScreen extends ConsumerWidget {
  const MyCartDayScreen({super.key, this.restricted = false});

  final bool restricted;

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair do carrinho?'),
        content: const Text('Para voltar, confirme seu telefone de novo.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(mobileAppControllerProvider.notifier).signOutMyCart();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(restricted ? 'Mapas JW' : 'Meu dia'),
        actions: [
          if (restricted)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: () => _signOut(context, ref),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Sair'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: MyCartDayView(
          restricted: restricted,
          onUnlinked: () {
            if (!restricted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        ),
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

class _MyCartDayViewState extends ConsumerState<MyCartDayView> {
  MyCartDay? _data;
  Object? _error;
  bool _loading = true;
  String? _date;
  int _request = 0;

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
      final data = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadMyCartDay(date: _date);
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
        builder: (_) => MyCartDeliveriesScreen(pointId: spot.id, spotName: spot.name),
      ),
    );
    if (mounted) _load(keepContent: true);
  }

  Future<void> _unlink() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desvincular telefone?'),
        content: const Text(
          'Sua conta deixa de mostrar seus turnos do carrinho. Você pode ligar de novo quando quiser.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(mobileAppControllerProvider.notifier).unlinkMyCart();
      widget.onUnlinked?.call();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(myCartErrorText(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return _errorView(_error);
    }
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
          if (data.upcoming.isNotEmpty) ...[
            const SizedBox(height: 22),
            const _SectionTitle('Seus próximos turnos'),
            for (final item in data.upcoming)
              _UpcomingTile(item: item, onTap: () => _go(item.date)),
          ],
          const SizedBox(height: 22),
          _SectionTitle(data.isToday ? 'Turnos de hoje' : 'Turnos do dia'),
          if (data.shifts.isEmpty)
            const _EmptyShifts()
          else
            for (final shift in data.shifts)
              _ShiftCard(shift: shift, onRegister: () => _openDeliveries(shift)),
          if (data.viaAccount && !widget.restricted) ...[
            const SizedBox(height: 18),
            Center(
              child: TextButton.icon(
                onPressed: _unlink,
                icon: const Icon(Icons.link_off_outlined, size: 18),
                label: const Text('Desvincular meu telefone'),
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
        return StateMessage(
          icon: Icons.event_busy_outlined,
          title: 'Você saiu da escala',
          message: text,
          action: FilledButton.icon(
            onPressed: _identifyAgain,
            icon: const Icon(Icons.phone_outlined),
            label: const Text('Confirmar telefone'),
          ),
        );
      case MyCartFailureKind.notLinked:
        return StateMessage(
          icon: Icons.link_off_outlined,
          title: 'Telefone não confirmado',
          message: text,
          action: FilledButton.icon(
            onPressed: _identifyAgain,
            icon: const Icon(Icons.phone_outlined),
            label: const Text('Participo do carrinho (TPE)'),
          ),
        );
      case MyCartFailureKind.accountPending:
        return StateMessage(
          icon: Icons.hourglass_empty_rounded,
          title: 'Conta em análise',
          message: text,
        );
      default:
        return StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'Não foi possível carregar',
          message: text,
          action: TextButton.icon(
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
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
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

BoxDecoration _cardDecoration({bool highlight = false}) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(22),
  border: Border.all(
    color: highlight ? AppColors.primary.withValues(alpha: .45) : AppColors.border,
    width: highlight ? 1.5 : 1,
  ),
);

class _Header extends StatelessWidget {
  const _Header({required this.data});

  final MyCartDay data;

  @override
  Widget build(BuildContext context) {
    final name = data.firstName;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          InitialsAvatar(
            (name == null || name.isEmpty ? 'M' : name.substring(0, 1))
                .toUpperCase(),
            size: 46,
          ),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted),
                  ),
              ],
            ),
          ),
          const Icon(Icons.shopping_cart_outlined, color: AppColors.primary),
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
          onPressed: busy || previous == null ? null : () => onGo(previous),
          icon: const Icon(Icons.chevron_left_rounded),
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
                    padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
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
          onPressed: busy || next == null ? null : () => onGo(next),
          icon: const Icon(Icons.chevron_right_rounded),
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
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: _cardDecoration(),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Column(
                  children: [
                    Text(
                      date == null ? '' : weekdayAbbr(date),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      date?.day.toString() ?? item.date,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.spot?.name ?? 'Ponto do carrinho',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (range.isNotEmpty)
                      Text(
                        range,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyShifts extends StatelessWidget {
  const _EmptyShifts();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
    decoration: _cardDecoration(),
    child: const Column(
      children: [
        Icon(Icons.event_busy_outlined, size: 34, color: AppColors.gray),
        SizedBox(height: 8),
        Text(
          'Sem turnos neste dia.',
          style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.shift, required this.onRegister});

  final MyCartShift shift;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final spot = shift.spot;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: _cardDecoration(highlight: shift.mine),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                        fontSize: 17,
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
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (spot?.address != null)
                      Text(
                        spot!.address!,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (shift.mine) const AppChip('Seu turno', tone: AppChipTone.primary),
              if (shift.finished)
                const AppChip('Finalizado', tone: AppChipTone.gray),
              if (shift.deliveriesCount > 0)
                AppChip(
                  deliveriesLabel(shift.deliveriesCount),
                  icon: Icons.menu_book_outlined,
                ),
            ],
          ),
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
                      : AppChip(person.firstName ?? 'Sem nome', icon: Icons.person_outline),
              ],
            ),
          ],
          if (shift.canRegister && spot != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRegister,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Registrar entregas'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cartão do Início: "Meu dia no carrinho" com o próximo turno.
class MyCartDayEntryCard extends StatelessWidget {
  const MyCartDayEntryCard({super.key, required this.summary, required this.onTap});

  final MyCartDaySummary? summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = summary?.subtitle ?? 'Seus turnos e entregas';
    final today = summary?.hasShiftToday == true;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: today ? AppColors.amberLine : AppColors.border,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: today ? AppColors.amberSoft : AppColors.doneSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.shopping_cart_outlined,
                  color: today ? AppColors.amber : AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Meu dia no carrinho',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: today ? AppColors.amber : AppColors.muted,
                        fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }
}
