import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/attendance.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'native_state_message.dart';

/// Consulta do cronômetro das partes das reuniões (somente leitura).
class TimersScreen extends ConsumerStatefulWidget {
  const TimersScreen({super.key});

  @override
  ConsumerState<TimersScreen> createState() => _TimersScreenState();
}

class _TimersScreenState extends ConsumerState<TimersScreen> {
  final List<TimerDay> _days = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _available = true;
  Object? _error;
  int _page = 1;
  int? _congregationId;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final congregationId = app.selectedCongregationId;
    if (_congregationId != congregationId) {
      _congregationId = congregationId;
      if (congregationId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
      }
    }

    return AppPage(
      title: 'Cronômetros',
      body: congregationId == null
          ? const StateMessage(
              icon: Icons.apartment_outlined,
              title: 'Escolha uma congregação',
              message:
                  'Selecione uma congregação para consultar os cronômetros.',
            )
          : _content(context),
    );
  }

  Widget _content(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(count: 2),
      );
    }
    if (_error != null && _days.isEmpty) {
      return LoadErrorView(error: _error, onRetry: _reload);
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (!_available)
            const StateMessage(
              icon: Icons.hourglass_empty_rounded,
              title: 'Histórico ainda indisponível',
              message: 'O histórico do cronômetro ainda não está disponível neste servidor.',
            )
          else if (_days.isEmpty)
            const StateMessage(
              icon: Icons.timer_off_outlined,
              title: 'Nenhum cronômetro recebido',
              message: 'Quando o painel do Salão do Reino enviar as partes medidas de uma reunião, elas aparecem aqui.',
            )
          else ...[
            ..._days.map((day) => _DayCard(day: day)),
            if (_error != null)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Não foi possível carregar mais. Tente novamente.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            if (_hasMore)
              Center(
                child: AppButton.secondary(
                  label: 'Carregar mais',
                  loading: _loadingMore,
                  onPressed: _more,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() {
      _loading = _days.isEmpty;
      _error = null;
    });
    try {
      final page = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadTimers(page: 1);
      if (!mounted) return;
      setState(() {
        _days
          ..clear()
          ..addAll(page.days);
        _page = 1;
        _hasMore = page.hasMore;
        _available = page.available;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadTimers(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _days.addAll(page.days);
        _page += 1;
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loadingMore = false;
      });
    }
  }
}

/// A KMC manda a seção em caixa alta; normaliza para os três títulos da reunião.
String sectionTitle(String raw) {
  final key = raw.toUpperCase();
  if (key.contains('TESOURO')) return 'Tesouros da Palavra de Deus';
  if (key.contains('MINIST')) return 'Faça Seu Melhor no Ministério';
  if (key.contains('VIDA CRIST')) return 'Nossa Vida Cristã';
  final lower = raw.trim().toLowerCase();
  return lower.isEmpty ? raw : lower[0].toUpperCase() + lower.substring(1);
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day});

  final TimerDay day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              longDateLabel(day.date),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            Text(
              day.typeLabel,
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
            for (final room in day.rooms) _RoomSection(room: room),
          ],
        ),
      ),
    );
  }
}

class _RoomSection extends StatelessWidget {
  const _RoomSection({required this.room});

  final TimerRoom room;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    String? lastSection;
    for (final part in room.parts) {
      final section = part.section;
      if (section != null && section != lastSection) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            child: Text(
              sectionTitle(section),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        );
        lastSection = section;
      }
      children.add(_PartRow(part: part));
    }
    final dif = DiferencaDeTempo.de(room.differenceSeconds);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              room.label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            ...children,
            const Divider(height: 24, color: AppColors.border),
            Text(
              'Total · previsto ${formatSeconds(room.totalPlannedSeconds)}'
              ' · usado ${formatSeconds(room.totalUsedSeconds)}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${room.measuredParts} de ${room.totalParts} partes medidas',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.inkMid,
                    ),
                  ),
                ),
                Semantics(
                  label: dif.descricao,
                  child: Text(
                    dif.texto,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: dif.estourou ? AppColors.danger : AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PartRow extends StatelessWidget {
  const _PartRow({required this.part});

  final TimerPart part;

  @override
  Widget build(BuildContext context) {
    final who = [
      if (part.assignee != null) part.assignee!,
      if (part.assistant != null) 'Ajudante: ${part.assistant}',
    ].join(' · ');
    final dif = DiferencaDeTempo.de(part.differenceSeconds);
    final usedStyle = TextStyle(
      fontSize: 15,
      color: part.overtime ? AppColors.danger : AppColors.ink,
      fontWeight: part.overtime ? FontWeight.w800 : FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            part.title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          if (who.isNotEmpty)
            Text(
              who,
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Previsto ${formatSeconds(part.plannedSeconds)}',
                style: const TextStyle(fontSize: 15, color: AppColors.inkMid),
              ),
              Text(
                'Usado ${formatSeconds(part.usedSeconds)}',
                style: usedStyle,
              ),
              Semantics(
                label: dif.descricao,
                child: AppStatusChip(
                  dif.texto,
                  dif.estourou ? AppStatusTone.red : AppStatusTone.gray,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
