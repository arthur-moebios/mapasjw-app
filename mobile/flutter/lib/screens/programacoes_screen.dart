import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/attendance.dart';
import '../models/cart.dart' show titleCaseName, weekdayAbbr;
import '../models/programacoes.dart';
import '../shell/shell_scope.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'native_state_message.dart';

/// Designações da reunião, AVA e limpeza, por mês (somente leitura).
class ProgramacoesScreen extends ConsumerStatefulWidget {
  const ProgramacoesScreen({this.initialType = 'reunioes', super.key});

  /// `reunioes`, `weekend`, `ava` ou `limpeza` (o `tipo` da seção no site).
  final String initialType;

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
  ProgramacoesMonth? _last;
  int? _congregationId;
  late String _type = widget.initialType;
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
    _last = null;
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
    // Dentro de um módulo a seção decide o tipo; fora dele há um seletor.
    final inModule = ModuleHost.maybeOf(context) != null;

    return AppPage(
      title: 'Programações',
      body: congregationId == null
          ? const StateMessage(
              icon: Icons.apartment_outlined,
              title: 'Escolha uma congregação',
              message:
                  'Selecione uma congregação para consultar as programações.',
            )
          : Column(
              children: [
                if (!inModule)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _TypeButton(
                        label: _typeLabel(_type),
                        onTap: _pickType,
                      ),
                    ),
                  ),
                Expanded(
                  child: FutureBuilder<ProgramacoesMonth>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (snapshot.hasData) _last = snapshot.data;
                      final data = snapshot.data ?? _last;
                      if (data == null) {
                        if (snapshot.hasError) {
                          return LoadErrorView(
                            error: snapshot.error,
                            onRetry: _reload,
                          );
                        }
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: AppSkeleton.cards(count: 2),
                        );
                      }
                      return _ProgramacoesBody(
                        data: data,
                        type: _type,
                        loading:
                            snapshot.connectionState != ConnectionState.done,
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

  String _typeLabel(String type) =>
      _types.firstWhere((t) => t.$1 == type, orElse: () => _types.first).$2;

  Future<void> _pickType() async {
    final picked = await showAppSheet<String>(
      context,
      title: 'Programação',
      builder: (ctx) => Column(
        children: [
          for (final (key, label) in _types)
            AppSheetItem(
              label: label,
              selected: _type == key,
              onTap: () => Navigator.of(ctx).pop(key),
            ),
        ],
      ),
    );
    if (picked != null) _setType(picked);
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

class _TypeButton extends StatelessWidget {
  const _TypeButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(20),
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Container(
        padding: const EdgeInsets.only(left: 14, right: 10),
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 4),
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
  );
}

class _ProgramacoesBody extends StatelessWidget {
  const _ProgramacoesBody({
    required this.data,
    required this.type,
    required this.loading,
    required this.onRefresh,
    required this.onMonth,
  });

  final ProgramacoesMonth data;
  final String type;
  final bool loading;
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
      if (loading) const LinearProgressIndicator(minHeight: 2),
    ];
    if (type == 'ava') {
      if (data.ava.isEmpty) {
        children.add(const _EmptyInline('Nenhuma escala de AVA neste mês'));
      }
      children.addAll(data.ava.map((day) => _AvaCard(day: day)));
    } else if (type == 'limpeza') {
      if (data.cleaning.isEmpty) {
        children.add(const _EmptyInline('Nenhuma escala de limpeza neste mês'));
      } else {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: AppListCard(
              children: [
                for (final entry in data.cleaning) _CleaningTile(entry: entry),
              ],
            ),
          ),
        );
      }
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
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: children,
      ),
    );
  }
}

class _EmptyInline extends StatelessWidget {
  const _EmptyInline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      AppEmpty(message: text, icon: AppIcons.calendario);
}

String _capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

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
    final roomName = a.displayRoom;
    // "Dirigente da Sala B" já diz a sala: sem repetir no chip.
    final room =
        showLabel &&
            label != null &&
            roomName != null &&
            label.toLowerCase().contains(roomName.toLowerCase())
        ? null
        : roomName;
    final person = a.displayPerson;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
                      color: AppColors.inkWeak,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (room != null) AppChip(room, tone: AppChipTone.neutral),
              ],
            ),
          if (person == null)
            const Text(
              'Sem designação',
              style: TextStyle(color: AppColors.inkWeak, fontSize: 13.5),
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
                        color: AppColors.inkMid,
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
    const muted = TextStyle(fontSize: 13.5, color: AppColors.inkMid);
    final groups = <String, List<ProgramacaoPart>>{};
    final titles = <String, String?>{};
    for (final part in meeting.parts) {
      final key = normalizeSectionKey(part.section);
      groups.putIfAbsent(key, () => []).add(part);
      titles.putIfAbsent(key, () => part.section);
    }
    final general = meeting.generalAssignments;
    final starts = _startTimes(meeting);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MeetingHeader(meeting: meeting),
            if (meeting.event != null) ...[
              const SizedBox(height: 10),
              Text(
                meeting.event!,
                style: const TextStyle(
                  fontSize: 15,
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
              const Text('Apostila ainda não disponível', style: muted),
            if (general.isNotEmpty) ...[
              const Divider(height: 22, color: AppColors.border),
              for (final a in general) _AssignmentRow(a),
            ],
            for (final entry in groups.entries)
              _SectionBlock(
                section: titles[entry.key],
                parts: entry.value,
                meeting: meeting,
                starts: starts,
              ),
            if (meeting.outsideTalks.isNotEmpty) ...[
              const Divider(height: 28, color: AppColors.border),
              const Text(
                'Discursos fora',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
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

/// Horário de cada parte (id -> "19:35"): hora da reunião somada aos minutos
/// das partes anteriores do salão principal. Só aparece enquanto todas as
/// partes até ali têm minutos, para nunca mostrar hora chutada.
Map<int, String> _startTimes(ProgramacaoMeeting meeting) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(meeting.time ?? '');
  if (m == null) return const {};
  var minute = int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  final result = <int, String>{};
  for (final part in meeting.parts) {
    final room = normalizeSectionKey(part.room);
    if (room.isNotEmpty && room != 'principal' && room != 'sala_principal') {
      continue;
    }
    final minutes = part.minutes;
    if (minutes == null) break;
    final h = (minute ~/ 60) % 24;
    result[part.id] =
        '${'$h'.padLeft(2, '0')}:${'${minute % 60}'.padLeft(2, '0')}';
    minute += minutes;
  }
  return result;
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
    const small = TextStyle(
      color: AppColors.inkWeak,
      fontSize: 11,
      fontWeight: FontWeight.w800,
    );
    return Row(
      children: [
        if (date != null) ...[
          Container(
            width: 56,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Text(weekdayAbbr(date), style: small),
                Text(
                  '${date.day}'.padLeft(2, '0'),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(_monthAbbr[date.month - 1], style: small),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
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
                    color: AppColors.inkMid,
                    fontSize: 15,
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
    required this.starts,
  });

  final String? section;
  final List<ProgramacaoPart> parts;
  final ProgramacaoMeeting meeting;
  final Map<int, String> starts;

  @override
  Widget build(BuildContext context) {
    final color = sectionColor(section);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _capitalized(sectionTitle(section)),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final part in parts)
            _PartRow(
              part: part,
              meeting: meeting,
              color: color,
              start: starts[part.id],
            ),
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
    this.start,
  });

  final ProgramacaoPart part;
  final ProgramacaoMeeting meeting;
  final Color color;
  final String? start;

  @override
  Widget build(BuildContext context) {
    final assignments = meeting.assignmentsFor(part.id);
    final title = [
      if (part.number != null) '${part.number}.',
      if (part.title.isNotEmpty) part.title else 'Parte',
    ].join(' ');
    const muted = TextStyle(fontSize: 13.5, color: AppColors.inkMid);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              // Cresce com o texto do sistema para a hora não bater na barra.
              width: 8 + 46 * MediaQuery.textScalerOf(context).scale(1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (start != null)
                    Text(
                      start!,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  if (part.minutes != null)
                    Text(
                      '${part.minutes} min',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkWeak,
                      ),
                    ),
                ],
              ),
            ),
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
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  if (part.songNumber != null)
                    Text(
                      'Cântico ${part.songNumber}'
                      '${part.songTitle == null ? '' : ' · ${part.songTitle}'}',
                      style: muted,
                    ),
                  if (part.info != null) Text(part.info!, style: muted),
                  if (assignments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Sem designação',
                        style: TextStyle(
                          color: AppColors.inkWeak,
                          fontSize: 13.5,
                        ),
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
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _dateText(day.date),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (day.meetingType != null)
              Text(
                day.meetingType!,
                style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
              ),
            const Divider(height: 20, color: AppColors.border),
            if (day.assignments.isEmpty)
              const Text(
                'Sem designações',
                style: TextStyle(fontSize: 14, color: AppColors.inkWeak),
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
    return AppListRow(
      icon: AppIcons.calendario,
      iconTone: AppStatusTone.blue,
      title: entry.label ?? 'Limpeza',
      subtitle: [
        if (when.isNotEmpty) when,
        if (entry.responsible != null)
          titleCaseName(entry.responsible!)
        else
          'Sem responsável',
      ].join('\n'),
    );
  }
}
