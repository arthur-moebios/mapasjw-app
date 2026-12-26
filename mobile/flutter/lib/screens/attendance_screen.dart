import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/attendance.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'native_state_message.dart';

/// Consulta da assistência às reuniões, por mês (somente leitura).
class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  AttendanceMonth? _data;
  Object? _error;
  bool _loading = false;
  int? _congregationId;
  String? _month;
  int _seq = 0;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final congregationId = app.selectedCongregationId;
    if (_congregationId != congregationId) {
      _congregationId = congregationId;
      _month = null;
      _data = null;
      _error = null;
      if (congregationId != null) {
        _loading = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _load());
      }
    }

    return AppPage(
      title: 'Assistência',
      body: congregationId == null
          ? const StateMessage(
              icon: Icons.apartment_outlined,
              title: 'Escolha uma congregação',
              message:
                  'Selecione uma congregação para consultar a assistência.',
            )
          : _content(),
    );
  }

  Widget _content() {
    final data = _data;
    if (data == null) {
      if (_error != null) {
        return LoadErrorView(error: _error, onRetry: _load);
      }
      return const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(count: 2),
      );
    }
    return _AttendanceBody(
      data: data,
      loading: _loading,
      onRefresh: _load,
      onMonth: _go,
    );
  }

  Future<void> _load() async {
    final seq = ++_seq;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadAttendance(month: _month);
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = error;
        _loading = false;
        if (_data != null) {
          showAppToast(context, loadErrorText(error));
        }
      });
    }
  }

  void _go(String month) {
    _month = month;
    _load();
  }
}

class _AttendanceBody extends StatelessWidget {
  const _AttendanceBody({
    required this.data,
    required this.loading,
    required this.onRefresh,
    required this.onMonth,
  });

  final AttendanceMonth data;
  final bool loading;
  final Future<void> Function() onRefresh;
  final ValueChanged<String> onMonth;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          MonthSwitcher(
            label: monthLabel(data.month),
            previous: data.previousMonth,
            next: data.nextMonth,
            onMonth: onMonth,
          ),
          if (loading) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 8),
          for (final a in data.averages) _AverageCard(average: a),
          const GroupLabel('Reuniões do mês'),
          if (data.records.isEmpty)
            const AppCard(
              child: StateMessageInline(
                title: 'Nenhuma assistência registrada',
                message: 'Não há registros neste mês.',
              ),
            )
          else
            for (final record in data.records) _RecordCard(record: record),
        ],
      ),
    );
  }
}

/// Vazio dentro de cartão: duas linhas, sem ícone grande.
class StateMessageInline extends StatelessWidget {
  const StateMessageInline({
    required this.title,
    required this.message,
    super.key,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 2),
      Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
      ),
    ],
  );
}

/// Média do tipo de reunião: número grande e a divisão presencial x Zoom.
class _AverageCard extends StatelessWidget {
  const _AverageCard({required this.average});

  final AttendanceAverage average;

  @override
  Widget build(BuildContext context) {
    final a = average;
    final empty = a.average == null;
    final count = a.meetings;
    final inPerson = a.inPerson ?? 0;
    final zoom = a.zoom ?? 0;
    final hasSplit = !empty && (a.inPerson != null || a.zoom != null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MÉDIA · ${a.label}'.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: AppColors.inkWeak,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        empty
                            ? 'sem reuniões neste mês'
                            : '$count ${count == 1 ? 'reunião' : 'reuniões'}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  a.average?.toString() ?? '—',
                  style: TextStyle(
                    fontSize: 40,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    color: empty ? AppColors.borderStrong : AppColors.primary,
                  ),
                ),
              ],
            ),
            if (hasSplit) ...[
              const SizedBox(height: 12),
              _SplitBar(inPerson: inPerson, zoom: zoom),
              const SizedBox(height: 8),
              Text(
                'presencial ${a.inPerson ?? '—'} · Zoom ${a.zoom ?? '—'}',
                style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.inPerson, required this.zoom});

  final int inPerson;
  final int zoom;

  @override
  Widget build(BuildContext context) {
    final total = inPerson + zoom;
    final a = total == 0 ? 1 : inPerson;
    final b = total == 0 ? 0 : zoom;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (a > 0)
              Expanded(
                flex: a,
                child: const ColoredBox(color: AppColors.primary),
              ),
            if (b > 0)
              Expanded(
                flex: b,
                child: const ColoredBox(color: AppColors.blue),
              ),
            if (total == 0)
              const Expanded(child: ColoredBox(color: AppColors.graySoft)),
          ],
        ),
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.record});

  final AttendanceRecord record;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortDateLabel(record.date),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    record.typeLabel,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.inkMid,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      AppStatusChip(
                        'Presencial ${record.inPerson ?? '—'}',
                        AppStatusTone.brand,
                      ),
                      AppStatusChip(
                        'Zoom ${record.zoom ?? '—'}',
                        AppStatusTone.blue,
                      ),
                    ],
                  ),
                  if (record.note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        record.note!,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              children: [
                Text(
                  record.total?.toString() ?? '—',
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'total',
                  style: TextStyle(fontSize: 12, color: AppColors.inkWeak),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
