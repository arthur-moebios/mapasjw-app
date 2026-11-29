import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/attendance.dart';
import '../models/cart.dart' show titleCaseName, weekdayAbbr;
import '../models/programacoes.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';
import 'native_state_message.dart';

/// Designações da reunião, AVA e limpeza, por mês (somente leitura).
class ProgramacoesScreen extends ConsumerStatefulWidget {
  const ProgramacoesScreen({super.key});

  @override
  ConsumerState<ProgramacoesScreen> createState() => _ProgramacoesScreenState();
}

class _ProgramacoesScreenState extends ConsumerState<ProgramacoesScreen> {
  static const _types = <(String, String)>[
    ('reunioes', 'Meio de semana'),
    ('weekend', 'Fim de semana'),
    ('ava', 'AVA'),
    ('limpeza', 'Limpeza'),
  ];

  Future<ProgramacoesMonth>? _future;
  int? _congregationId;
  String _type = 'reunioes';
  String? _month;

  @override
  void initState() {
    super.initState();
    _startFor(
      ref.read(mobileAppControllerProvider).value?.selectedCongregationId,
    );
  }

  void _startFor(int? congregationId) {
    _congregationId = congregationId;
    _month = null;
    _future = congregationId == null ? null : _load();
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
      appBar: AppBar(title: const Text('Programações')),
      body: congregationId == null
          ? const StateMessage(
              icon: Icons.apartment_outlined,
              title: 'Escolha uma congregação',
              message:
                  'Selecione uma congregação para consultar as programações.',
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final (key, label) in _types)
                          ChoiceChip(
                            label: Text(label),
                            selected: _type == key,
                            onSelected: (_) => _setType(key),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: FutureBuilder<ProgramacoesMonth>(
                    future: _future,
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
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Tentar novamente'),
                          ),
                        );
                      }
                      return _ProgramacoesBody(
                        data: snapshot.requireData,
                        type: _type,
                        onRefresh: _reload,
                        onMonth: _go,
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  // `async`: erro síncrono vira Future com erro, mostrado pelo FutureBuilder.
  Future<ProgramacoesMonth> _load() async => ref
      .read(mobileAppControllerProvider.notifier)
      .loadProgramacoes(type: _type, month: _month);

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
    try {
      await _future;
    } catch (_) {
      // O erro já aparece na tela, com "Tentar novamente".
    }
  }

  void _setType(String type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _future = _load();
    });
  }

  void _go(String month) {
    setState(() {
      _month = month;
      _future = _load();
    });
  }
}

class _ProgramacoesBody extends StatelessWidget {
  const _ProgramacoesBody({
    required this.data,
    required this.type,
    required this.onRefresh,
    required this.onMonth,
  });

  final ProgramacoesMonth data;
  final String type;
  final Future<void> Function() onRefresh;
  final ValueChanged<String> onMonth;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      MonthSwitcher(
        label: monthLabel(data.month),
        previous: data.previousMonth,
        next: data.nextMonth,
        onMonth: onMonth,
      ),
    ];
    if (type == 'ava') {
      if (data.ava.isEmpty) {
        children.add(const _EmptyInline('Nenhuma escala de AVA neste mês'));
      }
      children.addAll(data.ava.map((day) => _AvaCard(day: day)));
    } else if (type == 'limpeza') {
      if (data.cleaning.isEmpty) {
        children.add(const _EmptyInline('Nenhuma escala de limpeza neste mês'));
      }
      children.addAll(
        data.cleaning.map((entry) => _CleaningTile(entry: entry)),
      );
    } else {
      if (data.meetings.isEmpty) {
        children.add(
          const _EmptyInline('Nenhuma reunião programada neste mês'),
        );
      }
      children.addAll(
        data.meetings.map((meeting) => _MeetingCard(meeting: meeting)),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: children,
      ),
    );
  }
}

class _EmptyInline extends StatelessWidget {
  const _EmptyInline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_busy_outlined,
            size: 36,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

String _dateText(String? iso) {
  final date = parseIsoDate(iso);
  return date == null ? (iso ?? '') : shortDateLabel(date);
}

/// Uma designação: papel pequeno (e a sala, se não for a Principal), nome em
/// destaque e a segunda pessoa como "+ Fulano".
class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow(this.assignment, {this.showLabel = true});

  final ProgramacaoAssignment assignment;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final a = assignment;
    final label = a.label ?? a.role;
    final room = a.displayRoom;
    final person = a.displayPerson;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((showLabel && label != null) || room != null)
            Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (showLabel && label != null)
                  Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (room != null) AppChip(room, tone: AppChipTone.neutral),
              ],
            ),
          if (person == null)
            const Text(
              'Sem designação',
              style: TextStyle(color: AppColors.gray, fontSize: 13),
            )
          else
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: person,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  if (a.displaySecond != null)
                    TextSpan(
                      text: ' + ${a.displaySecond}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MeetingCard extends StatelessWidget {
  const _MeetingCard({required this.meeting});

  final ProgramacaoMeeting meeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final groups = <String, List<ProgramacaoPart>>{};
    final titles = <String, String?>{};
    for (final part in meeting.parts) {
      final key = normalizeSectionKey(part.section);
      groups.putIfAbsent(key, () => []).add(part);
      titles.putIfAbsent(key, () => part.section);
    }
    final general = meeting.generalAssignments;

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MeetingHeader(meeting: meeting),
            if (meeting.event != null) ...[
              const SizedBox(height: 8),
              Text(
                meeting.event!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (meeting.weeklyReading != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: AppChip(
                  'Leitura: ${meeting.weeklyReading}',
                  tone: AppChipTone.neutral,
                ),
              ),
            ],
            if (meeting.specialStructure != null)
              Text(meeting.specialStructure!, style: muted),
            if (!meeting.textbookAvailable)
              Text('Apostila ainda não disponível', style: muted),
            if (general.isNotEmpty) ...[
              const Divider(height: 20),
              for (final a in general) _AssignmentRow(a),
            ],
            for (final entry in groups.entries)
              _SectionBlock(
                section: titles[entry.key],
                parts: entry.value,
                meeting: meeting,
              ),
            if (meeting.outsideTalks.isNotEmpty) ...[
              const Divider(height: 28),
              Text(
                'Discursos fora',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              for (final talk in meeting.outsideTalks)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    [
                      _dateText(talk.date),
                      if (talk.number != null) 'Nº ${talk.number}',
                      if (talk.title.isNotEmpty) talk.title,
                      if (talk.speaker != null) talk.speaker!,
                      if (talk.destination != null) '→ ${talk.destination}',
                    ].where((text) => text.isNotEmpty).join(' · '),
                    style: muted,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

const _monthAbbr = [
  'JAN',
  'FEV',
  'MAR',
  'ABR',
  'MAI',
  'JUN',
  'JUL',
  'AGO',
  'SET',
  'OUT',
  'NOV',
  'DEZ',
];

class _MeetingHeader extends StatelessWidget {
  const _MeetingHeader({required this.meeting});

  final ProgramacaoMeeting meeting;

  @override
  Widget build(BuildContext context) {
    final date = parseIsoDate(meeting.date);
    final type = normalizeSectionKey(meeting.type);
    final title = type.contains('fim') || type.contains('weekend')
        ? 'Fim de semana'
        : 'Meio de semana';
    return Row(
      children: [
        if (date != null)
          Container(
            width: 54,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.graySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Text(
                  weekdayAbbr(date),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${date.day}'.padLeft(2, '0'),
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(
                  _monthAbbr[date.month - 1],
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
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
                title,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (meeting.time != null)
                Text(
                  meeting.time!,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({
    required this.section,
    required this.parts,
    required this.meeting,
  });

  final String? section;
  final List<ProgramacaoPart> parts;
  final ProgramacaoMeeting meeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = sectionColor(section);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              sectionTitle(section),
              style: theme.textTheme.labelLarge?.copyWith(color: Colors.white),
            ),
          ),
          for (final part in parts)
            _PartRow(part: part, meeting: meeting, color: color),
        ],
      ),
    );
  }
}

class _PartRow extends StatelessWidget {
  const _PartRow({
    required this.part,
    required this.meeting,
    required this.color,
  });

  final ProgramacaoPart part;
  final ProgramacaoMeeting meeting;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final assignments = meeting.assignmentsFor(part.id);
    final title = [
      if (part.number != null) '${part.number}.',
      if (part.title.isNotEmpty) part.title else 'Parte',
      if (part.minutes != null) '(${part.minutes} min)',
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyMedium),
                  if (part.songNumber != null)
                    Text(
                      'Cântico ${part.songNumber}'
                      '${part.songTitle == null ? '' : ' · ${part.songTitle}'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (part.info != null)
                    Text(
                      part.info!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (assignments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Sem designação',
                        style: TextStyle(color: AppColors.gray, fontSize: 13),
                      ),
                    )
                  else
                    for (final a in assignments)
                      _AssignmentRow(a, showLabel: false),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvaCard extends StatelessWidget {
  const _AvaCard({required this.day});

  final AvaDay day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_dateText(day.date), style: theme.textTheme.titleMedium),
            if (day.meetingType != null)
              Text(
                day.meetingType!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            const Divider(height: 20),
            if (day.assignments.isEmpty)
              Text(
                'Sem designações',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              )
            else
              for (final a in day.assignments) _AssignmentRow(a),
          ],
        ),
      ),
    );
  }
}

class _CleaningTile extends StatelessWidget {
  const _CleaningTile({required this.entry});

  final CleaningEntry entry;

  @override
  Widget build(BuildContext context) {
    final when = [
      if (entry.week != null) entry.week!,
      if (entry.day != null) entry.day!,
      if (entry.slot != null) entry.slot!,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ListTile(
        leading: const Icon(Icons.cleaning_services_outlined),
        title: Text(
          entry.label ?? 'Limpeza',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          [
            if (when.isNotEmpty) when,
            if (entry.responsible != null)
              titleCaseName(entry.responsible!)
            else
              'Sem responsável',
          ].join('\n'),
        ),
      ),
    );
  }
}
