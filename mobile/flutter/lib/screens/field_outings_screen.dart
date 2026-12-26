import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../location/ui/directions.dart';
import '../models/mobile_models.dart';
import '../services/field_schedule_share_service.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'card_suggestions_panel.dart';
import 'location_point_picker.dart';
import 'outing_work_screen.dart';

/// Saídas de campo: calendário do mês, lista do dia, padrões e designações.
///
/// [initialSection]: 0 calendário, 1 padrões fixos, 2 designações. [now] só
/// existe para os testes (relógio injetável).
class FieldOutingsScreen extends ConsumerStatefulWidget {
  const FieldOutingsScreen({this.initialSection = 0, this.now, super.key});

  final int initialSection;
  final DateTime Function()? now;

  @override
  ConsumerState<FieldOutingsScreen> createState() => _FieldOutingsScreenState();
}

class _FieldOutingsScreenState extends ConsumerState<FieldOutingsScreen> {
  late DateTime _month;
  late DateTime _selectedDay;
  late int _section;
  int? _observedCongregationId;
  int? _selectedServiceYear;
  bool _isExportingSchedule = false;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  String get _monthKey =>
      '${_month.year}-${_month.month.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final now = _now();
    _month = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
    _section = widget.initialSection;
    scheduleMicrotask(() {
      if (mounted) {
        ref
            .read(mobileAppControllerProvider.notifier)
            .refreshFieldCalendar(month: _monthKey);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final controller = ref.read(mobileAppControllerProvider.notifier);
    if (_observedCongregationId != app.selectedCongregationId) {
      _observedCongregationId = app.selectedCongregationId;
      _selectedServiceYear = null;
      if (app.selectedCongregationId != null && app.canViewFieldOutings) {
        scheduleMicrotask(() {
          if (mounted) {
            controller.refreshFieldCalendar(month: _monthKey, force: true);
            if (_section == 2) _loadDesignations(app);
          }
        });
      }
    }

    if (app.isSuperAdmin && app.selectedCongregationId == null) {
      return const AppPage(
        title: 'Saídas de campo',
        body: AppEmpty(
          icon: AppIcons.pessoas,
          message: 'Selecione a congregação para abrir o calendário de campo.',
        ),
      );
    }

    final calendar = app.fieldCalendar;
    final loadingCurrentMonth = calendar?.month != _monthKey;
    final outings =
        calendar?.outings
            .where((outing) => _sameDate(outing.date, _selectedDay))
            .toList(growable: false) ??
        const <FieldOuting>[];
    final canManage = calendar?.canManage == true;

    return AppPage(
      title: 'Saídas de campo',
      trailing: canManage && _section == 0
          ? AppButton.primary(
              label: 'Nova saída',
              icon: AppIcons.mais,
              onPressed: () => _editOuting(calendar!),
            )
          : null,
      actions: [
        IconButton(
          tooltip: 'Mais ações',
          onPressed: () => _showMoreSheet(app, calendar, controller),
          icon: const Icon(Icons.more_horiz_rounded),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: () =>
            controller.refreshFieldCalendar(month: _monthKey, force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (_isExportingSchedule)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: AppColors.primary,
                  backgroundColor: AppColors.primarySoft,
                ),
              ),
            if (app.fieldCalendarError != null) ...[
              AppErrorState(
                message: app.fieldCalendarError!,
                onRetry: () => controller.refreshFieldCalendar(
                  month: _monthKey,
                  force: true,
                ),
              ),
            ],
            if (_section != 0)
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.quiet(
                  label: 'Calendário',
                  icon: AppIcons.voltar,
                  onPressed: () => setState(() => _section = 0),
                ),
              ),
            if (_section == 0) ...[
              _monthCard(context, calendar, loadingCurrentMonth),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _dayTitle(_selectedDay),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  if (outings.isNotEmpty)
                    AppStatusChip(
                      outings.length == 1
                          ? '1 saída'
                          : '${outings.length} saídas',
                      AppStatusTone.brand,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (app.isLoadingFieldCalendar && loadingCurrentMonth)
                const AppSkeleton.cards(count: 2)
              else if (outings.isEmpty)
                AppEmpty(
                  icon: AppIcons.calendario,
                  message: canManage
                      ? 'Nenhuma saída neste dia. Use “Nova saída” para incluir uma e designar grupo, dirigente e local.'
                      : 'Nenhuma saída neste dia.',
                  compact: true,
                )
              else
                ...outings.map(
                  (outing) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _outingCard(context, outing, calendar!),
                  ),
                ),
            ] else if (_section == 1)
              _patternsSection(context, calendar, controller)
            else
              _designationsSection(context, app, controller),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Calendário

  Widget _monthCard(
    BuildContext context,
    FieldCalendarData? calendar,
    bool loadingCurrentMonth,
  ) {
    final firstDay = DateTime(_month.year, _month.month, 1);
    final firstOffset = firstDay.weekday % 7;
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final weeks = ((firstOffset + daysInMonth + 6) ~/ 7);
    final counts = <String, int>{};
    for (final outing in calendar?.outings ?? const <FieldOuting>[]) {
      final date = outing.date;
      if (date != null) {
        counts[_dateKey(date)] = (counts[_dateKey(date)] ?? 0) + 1;
      }
    }
    final today = _now();

    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mês anterior',
                onPressed: () => _changeMonth(-1),
                icon: const AppIcon(AppIcons.voltar, color: AppColors.ink),
              ),
              Expanded(
                child: Text(
                  '${_capital(_monthNames[_month.month - 1])} de ${_month.year}',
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
                onPressed: () => _changeMonth(1),
                icon: const AppIcon(
                  AppIcons.chevronDireita,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          Row(
            children: [
              for (final day in _weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: AppColors.inkWeak,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (loadingCurrentMonth)
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.primary,
              backgroundColor: AppColors.primarySoft,
            ),
          for (var w = 0; w < weeks; w++)
            Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: _dayCell(
                      w * 7 + d - firstOffset + 1,
                      daysInMonth,
                      counts,
                      today,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _dayCell(
    int dayNumber,
    int daysInMonth,
    Map<String, int> counts,
    DateTime today,
  ) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 42);
    }
    final date = DateTime(_month.year, _month.month, dayNumber);
    final selected = _sameDate(date, _selectedDay);
    final isToday = _sameDate(date, today);
    final count = counts[_dateKey(date)] ?? 0;
    return Semantics(
      button: true,
      selected: selected,
      label: '$dayNumber${count > 0 ? ', $count saída(s)' : ''}',
      child: InkWell(
        key: ValueKey('dia-${_dateKey(date)}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _selectedDay = date),
        child: SizedBox(
          height: 42,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : null,
                  borderRadius: BorderRadius.circular(10),
                  border: isToday && !selected
                      ? Border.all(color: AppColors.primary, width: 1.5)
                      : null,
                ),
                child: Text(
                  '$dayNumber',
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.15),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: count > 0 || selected
                        ? FontWeight.w800
                        : FontWeight.w500,
                    color: selected ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < count.clamp(0, 3); i++)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (count == 0) const SizedBox(height: 5),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- Cartão

  (AppStatusTone, String) _situation(FieldOuting outing) =>
      switch (outing.situation) {
        'concluida' => (AppStatusTone.green, outing.situationLabel),
        'cancelada' => (AppStatusTone.gray, outing.situationLabel),
        _ => (AppStatusTone.amber, outing.situationLabel),
      };

  bool _canDirections(FieldOuting outing) {
    final loc = outing.location;
    return loc != null &&
        !loc.online &&
        (loc.hasPoint || loc.mapsUrl.isNotEmpty);
  }

  Future<void> _directions(FieldOuting outing) async {
    final loc = outing.location;
    if (loc == null) return;
    if (loc.hasPoint) {
      await showDirectionsSheet(
        context,
        destination: LatLng(loc.lat!, loc.lng!),
        label: loc.name,
      );
    } else if (loc.mapsUrl.isNotEmpty) {
      final uri = Uri.tryParse(loc.mapsUrl);
      if (uri == null) return;
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _outingCard(
    BuildContext context,
    FieldOuting outing,
    FieldCalendarData calendar,
  ) {
    final (tone, label) = _situation(outing);
    final loc = outing.location;
    final theme = Theme.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 4, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 64),
                  child: Text(
                    outing.time.isEmpty ? 'A definir' : outing.time,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.1),
                    style: TextStyle(
                      fontSize: outing.time.isEmpty ? 15 : 24,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc?.name ?? 'Local não definido',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: AppColors.ink,
                          ),
                        ),
                        if ((loc?.address ?? '').isNotEmpty)
                          _apoio(loc!.address),
                        if ((loc?.reference ?? '').isNotEmpty)
                          _apoio('Ref.: ${loc!.reference}'),
                        if (loc != null && loc.hasPoint)
                          DistanceLabel(
                            to: LatLng(loc.lat!, loc.lng!),
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.inkWeak,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (calendar.canManage)
                  IconButton(
                    tooltip: 'Opções da saída',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: () => _showOutingSheet(outing, calendar),
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: AppColors.inkMid,
                    ),
                  )
                else
                  const SizedBox(width: 12),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AppStatusChip(label, tone, dot: true),
                if (outing.leader.isNotEmpty)
                  _MiniLabel(icon: AppIcons.pessoa, text: outing.leader),
                if (outing.recurrenceId != null)
                  const _MiniLabel(
                    icon: AppIcons.calendario,
                    text: 'Criada por padrão semanal',
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: outing.allGroups
                  ? const [_GroupChip(label: 'Todos os grupos')]
                  : outing.groups.isEmpty
                  ? const [_GroupChip(label: 'Grupo não designado')]
                  : [
                      for (final group in outing.groups)
                        _GroupChip(label: group.name, color: group.color),
                    ],
            ),
          ),
          if (outing.streetPoints.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _StreetPointsList(points: outing.streetPoints),
            ),
          if (outing.territoryCards.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Overline('Cartões alcançados a partir do local'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final card in outing.territoryCards)
                        AppStatusChip(card.label, AppStatusTone.blue),
                    ],
                  ),
                ],
              ),
            )
          else if (loc != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                'Nenhum cartão em aberto é alcançado a partir de ${loc.name}.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.inkWeak,
                ),
              ),
            ),
          if (outing.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                outing.notes,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  color: AppColors.inkMid,
                ),
              ),
            ),
          if (outing.informational)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                'Saída informativa ou online: não há trabalho de rua a '
                'registrar, só marque a situação da saída.',
                style: TextStyle(fontSize: 13, color: AppColors.inkWeak),
              ),
            ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (_canDirections(outing))
                  AppButton.secondary(
                    label: 'Como chegar',
                    icon: AppIcons.comoChegar,
                    onPressed: () => _directions(outing),
                  ),
                if (!outing.informational)
                  AppButton.secondary(
                    label: 'Onde foi trabalhado?',
                    icon: AppIcons.rota,
                    onPressed: () => showOutingWorkScreen(
                      context,
                      outingId: outing.id,
                      month: _monthKey,
                      canSave:
                          ref
                              .read(mobileAppControllerProvider)
                              .value
                              ?.canManageTerritoryCards ??
                          false,
                    ),
                  ),
                if (calendar.canManage)
                  AppButton.quiet(
                    label: 'Cartões sugeridos',
                    icon: AppIcons.cartas,
                    onPressed: () => showCardSuggestionsSheet(
                      context,
                      requestKey: 'outing-${outing.id}',
                      weekday: (outing.date ?? _selectedDay).weekday % 7,
                      loader: () => ref
                          .read(mobileAppControllerProvider.notifier)
                          .loadOutingCardSuggestions(outing.id),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _apoio(String text) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13.5,
        height: 1.3,
        color: AppColors.inkMid,
      ),
    ),
  );

  Future<void> _showOutingSheet(
    FieldOuting outing,
    FieldCalendarData calendar,
  ) async {
    final action = await showAppSheet<String>(
      context,
      title: 'Opções da saída',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Editar',
            icon: AppIcons.lapis,
            onTap: () => Navigator.pop(ctx, 'edit'),
          ),
          if (outing.situation != 'concluida')
            AppSheetItem(
              label: 'Marcar como concluída',
              icon: AppIcons.check,
              onTap: () => Navigator.pop(ctx, 'done'),
            ),
          if (outing.situation != 'cancelada')
            AppSheetItem(
              label: 'Marcar que não houve',
              icon: AppIcons.fechar,
              onTap: () => Navigator.pop(ctx, 'cancel'),
            ),
          if (outing.situation != 'pendente')
            AppSheetItem(
              label: 'Voltar para pendente',
              icon: AppIcons.pausa,
              onTap: () => Navigator.pop(ctx, 'pending'),
            ),
          AppSheetItem(
            label: 'Excluir',
            icon: AppIcons.lixeira,
            destructive: true,
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ],
      ),
    );
    if (action != null && mounted) {
      await _outingAction(action, outing, calendar);
    }
  }

  Future<void> _showMoreSheet(
    MobileAppState app,
    FieldCalendarData? calendar,
    MobileAppController controller,
  ) async {
    final canManage = calendar?.canManage == true;
    final action = await showAppSheet<String>(
      context,
      title: 'Mais ações',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canManage)
            AppSheetGroup(
              label: 'Saídas',
              children: [
                AppSheetItem(
                  label: 'Repetir saídas da semana anterior',
                  icon: AppIcons.calendario,
                  onTap: () => Navigator.pop(ctx, 'repeat'),
                ),
                AppSheetItem(
                  label: 'Gerar saídas pelos padrões',
                  icon: AppIcons.play,
                  onTap: () => Navigator.pop(ctx, 'generate'),
                ),
              ],
            ),
          AppSheetGroup(
            label: 'Programação',
            children: [
              AppSheetItem(
                label: 'Padrões fixos',
                icon: AppIcons.rota,
                arrow: true,
                onTap: () => Navigator.pop(ctx, 'patterns'),
              ),
              AppSheetItem(
                label: 'Designações de territórios',
                icon: AppIcons.cartas,
                arrow: true,
                onTap: () => Navigator.pop(ctx, 'designations'),
              ),
              AppSheetItem(
                label: 'Exportar programação',
                icon: AppIcons.linkExterno,
                onTap: () => Navigator.pop(ctx, 'export'),
              ),
            ],
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'repeat':
        await _repeatWeek(controller);
      case 'generate':
        if (calendar != null) await _generateOutings(controller);
      case 'patterns':
        setState(() => _section = 1);
      case 'designations':
        setState(() => _section = 2);
        await _loadDesignations(app);
      case 'export':
        if (!_isExportingSchedule) await _exportSchedule();
    }
  }

  // ------------------------------------------------------------------ Padrões

  Widget _patternsSection(
    BuildContext context,
    FieldCalendarData? calendar,
    MobileAppController controller,
  ) {
    if (calendar == null) return const AppSkeleton.list(count: 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Padrões fixos',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Dias e horários que se repetem; depois gere as saídas de um período.',
          style: TextStyle(fontSize: 13.5, color: AppColors.inkMid),
        ),
        if (calendar.canManage) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton.primary(
                label: 'Novo padrão',
                icon: AppIcons.mais,
                onPressed: () => _editPattern(calendar, controller),
              ),
              AppButton.secondary(
                label: 'Gerar saídas para um período',
                onPressed: calendar.patterns.any((p) => p.isActive)
                    ? () => _generateOutings(controller)
                    : null,
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (calendar.patterns.isEmpty)
          AppEmpty(
            icon: AppIcons.calendario,
            message: calendar.canManage
                ? 'Nenhum padrão cadastrado. Adicione um para automatizar a semana.'
                : 'Os padrões semanais cadastrados aparecerão aqui.',
            compact: true,
          )
        else
          AppListCard(
            children: [
              for (final pattern in calendar.patterns)
                AppListRow(
                  icon: pattern.isActive ? AppIcons.rota : AppIcons.pausa,
                  iconTone: pattern.isActive
                      ? AppStatusTone.brand
                      : AppStatusTone.gray,
                  title: pattern.name.isEmpty
                      ? pattern.description
                      : pattern.name,
                  subtitle: [
                    if (pattern.name.isNotEmpty) pattern.description,
                    pattern.location?.name ?? 'Local a definir',
                    pattern.allGroups
                        ? 'Todos os grupos'
                        : pattern.groups.map((g) => g.name).join(', '),
                  ].where((v) => v.isNotEmpty).join(' · '),
                  chip: pattern.isActive
                      ? null
                      : const AppStatusChip('Pausado', AppStatusTone.gray),
                  onTap: calendar.canManage
                      ? () => _showPatternSheet(calendar, controller, pattern)
                      : null,
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _showPatternSheet(
    FieldCalendarData calendar,
    MobileAppController controller,
    FieldOutingPattern pattern,
  ) async {
    final action = await showAppSheet<String>(
      context,
      title: pattern.name.isEmpty ? pattern.description : pattern.name,
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Editar',
            icon: AppIcons.lapis,
            onTap: () => Navigator.pop(ctx, 'edit'),
          ),
          AppSheetItem(
            label: 'Excluir padrão',
            icon: AppIcons.lixeira,
            destructive: true,
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _editPattern(calendar, controller, pattern: pattern);
    } else if (action == 'delete') {
      await _deletePattern(controller, pattern);
    }
  }

  // -------------------------------------------------------------- Designações

  Widget _designationsSection(
    BuildContext context,
    MobileAppState app,
    MobileAppController controller,
  ) {
    final data = app.fieldDesignations;
    final year =
        _selectedServiceYear ?? data?.serviceYear ?? _currentServiceYear;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Designações de territórios',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Histórico do ano de serviço.',
          style: TextStyle(fontSize: 13.5, color: AppColors.inkMid),
        ),
        const SizedBox(height: 12),
        if (data != null && data.availableYears.isNotEmpty)
          _PickRow(
            icon: AppIcons.calendario,
            label: 'Ano de serviço',
            value:
                '${data.availableYears.contains(year) ? year : data.availableYears.first}',
            onTap: () async {
              final picked = await showAppSheet<int>(
                context,
                title: 'Ano de serviço',
                builder: (ctx) => AppSheetGroup(
                  children: [
                    for (final item in data.availableYears)
                      AppSheetItem(
                        label: '$item',
                        selected: item == year,
                        onTap: () => Navigator.pop(ctx, item),
                      ),
                  ],
                ),
              );
              if (picked != null && mounted) {
                setState(() => _selectedServiceYear = picked);
                controller.refreshFieldDesignations(
                  serviceYear: picked,
                  force: true,
                );
              }
            },
          ),
        const SizedBox(height: 12),
        if (app.fieldDesignationsError != null)
          AppErrorState(
            message: app.fieldDesignationsError!,
            onRetry: () => controller.refreshFieldDesignations(
              serviceYear: year,
              force: true,
            ),
          )
        else if (data == null)
          const AppSkeleton.list(count: 4)
        else if (data.designations.isEmpty)
          const AppEmpty(
            icon: AppIcons.cartas,
            message: 'Nenhuma designação de território neste ano.',
            compact: true,
          )
        else
          AppListCard(
            children: [
              for (final designation in data.designations)
                AppListRow(
                  leading: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      designation.territoryNumber.split('.').first,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  title: 'Território ${designation.territoryNumber}',
                  subtitle: [
                    if (designation.territoryName.isNotEmpty)
                      designation.territoryName,
                    if (designation.publisher.isNotEmpty)
                      'Designado para ${designation.publisher}',
                    if (designation.assignedAt != null)
                      'Desde ${_shortDate(designation.assignedAt!)}',
                  ].join(' · '),
                  chip: designation.completedAt == null
                      ? const AppStatusChip('Em andamento', AppStatusTone.amber)
                      : AppStatusChip(
                          'Concluído ${_shortDate(designation.completedAt!)}',
                          AppStatusTone.green,
                        ),
                  showArrow: false,
                ),
            ],
          ),
        if (data != null) ...[
          const SizedBox(height: 12),
          const Text(
            'A edição das designações continua no sistema de origem.',
            style: TextStyle(fontSize: 13, color: AppColors.inkWeak),
          ),
        ],
      ],
    );
  }

  Future<void> _loadDesignations(MobileAppState app) async {
    if (app.selectedCongregationId == null || !app.canViewFieldOutings) return;
    await ref
        .read(mobileAppControllerProvider.notifier)
        .refreshFieldDesignations(
          serviceYear:
              app.fieldDesignations?.serviceYear ?? _currentServiceYear,
        );
  }

  // ------------------------------------------------------------------- Editor

  Future<void> _editOuting(
    FieldCalendarData calendar, {
    FieldOuting? outing,
  }) async {
    final payload = await _showScheduleEditor(
      calendar,
      initialDate: outing?.date ?? _selectedDay,
      initialTime: outing?.time ?? '',
      initialLeader: outing?.leader ?? '',
      initialNotes: outing?.notes ?? '',
      initialLocationId: outing?.location?.id,
      initialGroupIds: outing?.groups.map((group) => group.id).toSet() ?? {},
      initialAllGroups: outing?.allGroups ?? false,
      includeWeekdays: false,
      isEditing: outing != null,
      leaders: calendar.leaders,
    );
    if (payload == null || !mounted) return;
    try {
      await ref
          .read(mobileAppControllerProvider.notifier)
          .saveFieldOuting(payload, outingId: outing?.id);
      if (mounted) {
        _showMessage(
          outing == null
              ? 'Saída adicionada ao calendário.'
              : 'Saída atualizada.',
        );
      }
    } on Object catch (error) {
      if (mounted) _showMessage(_friendlyError(error), isError: true);
    }
  }

  Future<Map<String, Object?>?> _showScheduleEditor(
    FieldCalendarData calendar, {
    required DateTime initialDate,
    required String initialTime,
    required String initialLeader,
    required String initialNotes,
    required int? initialLocationId,
    required Set<int> initialGroupIds,
    required bool initialAllGroups,
    required bool includeWeekdays,
    required bool isEditing,
    required List<String> leaders,
    FieldOutingPattern? pattern,
  }) async {
    final nameController = TextEditingController(text: pattern?.name ?? '');
    final notesController = TextEditingController(text: initialNotes);
    DateTime date = initialDate;
    DateTime? validFrom = pattern == null ? _now() : pattern.validFrom;
    DateTime? validThrough = pattern?.validThrough;
    String time = initialTime;
    String leader = initialLeader;
    int? locationId = initialLocationId;
    bool allGroups = initialAllGroups;
    final groupIds = <int>{...initialGroupIds};
    final weekdays = <int>{...?pattern?.weekdays};
    bool patternIsActive = pattern?.isActive ?? true;
    final locations = List<FieldLocation>.of(calendar.locations);
    final selectableLeaders = [
      ...leaders,
      if (leader.isNotEmpty && !leaders.contains(leader)) leader,
    ];

    final title = includeWeekdays
        ? (pattern == null ? 'Novo padrão semanal' : 'Editar padrão')
        : (isEditing ? 'Editar saída de campo' : 'Nova saída de campo');

    final result = await showAppSheet<Map<String, Object?>>(
      context,
      title: title,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final selectedLocation = locations
              .where((local) => local.id == locationId)
              .firstOrNull;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (includeWeekdays) ...[
                  TextField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nome do padrão',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _Overline('Dias da semana'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var day = 0; day < 7; day++)
                        _TogglePill(
                          label: _weekdayShort[day],
                          selected: weekdays.contains(day),
                          onTap: () => setSheetState(() {
                            weekdays.contains(day)
                                ? weekdays.remove(day)
                                : weekdays.add(day);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _PickRow(
                    icon: AppIcons.calendario,
                    label: 'Válido a partir de',
                    value: validFrom == null
                        ? 'Sem data inicial'
                        : _longDate(validFrom!),
                    onClear: validFrom == null
                        ? null
                        : () => setSheetState(() => validFrom = null),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: validFrom ?? _now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setSheetState(() {
                          validFrom = picked;
                          if (validThrough != null &&
                              validThrough!.isBefore(picked)) {
                            validThrough = null;
                          }
                        });
                      }
                    },
                  ),
                ] else
                  _PickRow(
                    icon: AppIcons.calendario,
                    label: 'Data',
                    value: _longDate(date),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setSheetState(() => date = picked);
                    },
                  ),
                const SizedBox(height: 8),
                _PickRow(
                  icon: AppIcons.relogio,
                  label: 'Horário',
                  value: time.isEmpty ? 'Escolher horário' : time,
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _parseTime(time),
                    );
                    if (picked != null) {
                      setSheetState(() => time = _timeString(picked));
                    }
                  },
                ),
                if (includeWeekdays) ...[
                  const SizedBox(height: 8),
                  _PickRow(
                    icon: AppIcons.calendario,
                    label: 'Válido até',
                    value: validThrough == null
                        ? 'Sem data final'
                        : _longDate(validThrough!),
                    onClear: validThrough == null
                        ? null
                        : () => setSheetState(() => validThrough = null),
                    onTap: () async {
                      final firstValidDate = validFrom ?? DateTime(2020);
                      final suggestedEnd =
                          validThrough ?? _now().add(const Duration(days: 90));
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: suggestedEnd.isBefore(firstValidDate)
                            ? firstValidDate
                            : suggestedEnd,
                        firstDate: firstValidDate,
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setSheetState(() => validThrough = picked);
                      }
                    },
                  ),
                ],
                const SizedBox(height: 8),
                _PickRow(
                  icon: AppIcons.pino,
                  label: 'Ponto de encontro',
                  value: selectedLocation?.name ?? 'A definir',
                  onTap: () async {
                    final picked = await showAppSheet<int>(
                      context,
                      title: 'Ponto de encontro',
                      builder: (ctx) => AppSheetGroup(
                        children: [
                          AppSheetItem(
                            label: 'A definir',
                            selected: locationId == null,
                            onTap: () => Navigator.pop(ctx, -1),
                          ),
                          for (final local in locations)
                            AppSheetItem(
                              label: local.name,
                              selected: local.id == locationId,
                              onTap: () => Navigator.pop(ctx, local.id),
                            ),
                        ],
                      ),
                    );
                    if (picked != null) {
                      setSheetState(
                        () => locationId = picked < 0 ? null : picked,
                      );
                    }
                  },
                ),
                if (selectedLocation != null) ...[
                  if (selectedLocation.address.isNotEmpty)
                    _apoio(selectedLocation.address),
                  if (selectedLocation.reference.isNotEmpty)
                    _apoio('Ref.: ${selectedLocation.reference}'),
                ],
                if (calendar.canManageLocations &&
                    selectedLocation != null &&
                    !selectedLocation.online)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton.quiet(
                      icon: AppIcons.pino,
                      label: selectedLocation.hasPoint
                          ? 'Ajustar o ponto no mapa'
                          : 'Marcar o ponto no mapa',
                      onPressed: () async {
                        final current = selectedLocation;
                        final point = await pickLocationPoint(
                          sheetContext,
                          initial: current.hasPoint
                              ? LatLng(current.lat!, current.lng!)
                              : null,
                        );
                        if (point == null || !mounted) return;
                        try {
                          final updated = await ref
                              .read(mobileAppControllerProvider.notifier)
                              .updateFieldLocation(current.id, {
                                'name': current.name,
                                'address': current.address,
                                'reference': current.reference,
                                'maps_url': current.mapsUrl,
                                'lat': point.latitude,
                                'lng': point.longitude,
                              }, month: _monthKey);
                          setSheetState(() {
                            final index = locations.indexWhere(
                              (local) => local.id == updated.id,
                            );
                            if (index >= 0) locations[index] = updated;
                          });
                        } on Object catch (error) {
                          if (mounted) {
                            _showMessage(_friendlyError(error), isError: true);
                          }
                        }
                      },
                    ),
                  ),
                if (calendar.canManageLocations)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton.quiet(
                      icon: AppIcons.mais,
                      label: 'Adicionar ponto de encontro',
                      onPressed: () async {
                        final locationData = await _showLocationForm(
                          sheetContext,
                          fallbackCenter: locations
                              .where((local) => local.hasPoint)
                              .map((local) => LatLng(local.lat!, local.lng!))
                              .firstOrNull,
                        );
                        if (locationData == null || !mounted) return;
                        try {
                          final location = await ref
                              .read(mobileAppControllerProvider.notifier)
                              .createFieldLocation(
                                locationData,
                                month: _monthKey,
                              );
                          setSheetState(() {
                            locations.add(location);
                            locationId = location.id;
                          });
                        } on Object catch (error) {
                          if (mounted) {
                            _showMessage(_friendlyError(error), isError: true);
                          }
                        }
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                if (selectableLeaders.isNotEmpty)
                  _PickRow(
                    icon: AppIcons.pessoa,
                    label: 'Dirigente',
                    value: leader.isEmpty ? 'Sem dirigente definido' : leader,
                    onTap: () async {
                      final picked = await showAppSheet<String>(
                        context,
                        title: 'Dirigente',
                        builder: (ctx) => AppSheetGroup(
                          children: [
                            AppSheetItem(
                              label: 'Sem dirigente definido',
                              selected: leader.isEmpty,
                              onTap: () => Navigator.pop(ctx, ''),
                            ),
                            for (final name in selectableLeaders)
                              AppSheetItem(
                                label: name,
                                selected: name == leader,
                                onTap: () => Navigator.pop(ctx, name),
                              ),
                          ],
                        ),
                      );
                      if (picked != null) setSheetState(() => leader = picked);
                    },
                  )
                else
                  TextFormField(
                    initialValue: leader,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Dirigente'),
                    onChanged: (value) => setSheetState(() => leader = value),
                  ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Todos os grupos'),
                  subtitle: const Text(
                    'Esta saída ocupa o horário da congregação inteira.',
                  ),
                  value: allGroups,
                  onChanged: (value) => setSheetState(() => allGroups = value),
                ),
                if (!allGroups) ...[
                  const SizedBox(height: 6),
                  const _Overline('Designar grupos'),
                  const SizedBox(height: 8),
                  if (calendar.groups.isEmpty)
                    const Text(
                      'Nenhum grupo ativo foi cadastrado.',
                      style: TextStyle(fontSize: 13, color: AppColors.inkWeak),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final group in calendar.groups)
                          _TogglePill(
                            label: group.name,
                            dot: group.color,
                            selected: groupIds.contains(group.id),
                            onTap: () => setSheetState(() {
                              groupIds.contains(group.id)
                                  ? groupIds.remove(group.id)
                                  : groupIds.add(group.id);
                            }),
                          ),
                      ],
                    ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: notesController,
                  key: const ValueKey('outing-notes-field'),
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Observações'),
                ),
                if (includeWeekdays && pattern != null)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Padrão ativo'),
                    value: patternIsActive,
                    onChanged: (value) =>
                        setSheetState(() => patternIsActive = value),
                  ),
                const SizedBox(height: 16),
                AppButton.primary(
                  label: includeWeekdays ? 'Salvar padrão' : 'Salvar saída',
                  icon: AppIcons.check,
                  expand: true,
                  onPressed: () {
                    if (time.isEmpty) {
                      _showMessage('Escolha um horário.', isError: true);
                      return;
                    }
                    if (includeWeekdays && weekdays.isEmpty) {
                      _showMessage(
                        'Escolha ao menos um dia da semana.',
                        isError: true,
                      );
                      return;
                    }
                    final values = <String, Object?>{
                      if (includeWeekdays) ...{
                        'name': nameController.text.trim(),
                        'weekdays': weekdays.toList()..sort(),
                        'valid_from': validFrom == null
                            ? null
                            : _dateKey(validFrom!),
                        'valid_through': validThrough == null
                            ? null
                            : _dateKey(validThrough!),
                        if (pattern != null) 'is_active': patternIsActive,
                      } else
                        'date': _dateKey(date),
                      'time': time,
                      'leader': leader.trim(),
                      'notes': notesController.text.trim(),
                      'location_id': locationId,
                      'all_groups': allGroups,
                      'group_ids': allGroups
                          ? <int>[]
                          : (groupIds.toList()..sort()),
                    };
                    Navigator.pop(sheetContext, values);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
    nameController.dispose();
    notesController.dispose();
    return result;
  }

  Future<void> _editPattern(
    FieldCalendarData calendar,
    MobileAppController controller, {
    FieldOutingPattern? pattern,
  }) async {
    final payload = await _showScheduleEditor(
      calendar,
      initialDate: _selectedDay,
      initialTime: pattern?.time ?? '',
      initialLeader: pattern?.leader ?? '',
      initialNotes: pattern?.notes ?? '',
      initialLocationId: pattern?.location?.id,
      initialGroupIds: pattern?.groups.map((group) => group.id).toSet() ?? {},
      initialAllGroups: pattern?.allGroups ?? false,
      includeWeekdays: true,
      isEditing: pattern != null,
      leaders: calendar.leaders,
      pattern: pattern,
    );
    if (payload == null || !mounted) return;
    try {
      await controller.saveFieldPattern(
        payload,
        patternId: pattern?.id,
        month: _monthKey,
      );
      if (mounted) {
        _showMessage(
          pattern == null ? 'Padrão semanal criado.' : 'Padrão atualizado.',
        );
      }
    } on Object catch (error) {
      if (mounted) _showMessage(_friendlyError(error), isError: true);
    }
  }

  Future<Map<String, Object?>?> _showLocationForm(
    BuildContext parentContext, {
    LatLng? fallbackCenter,
  }) async {
    LatLng? pickedPoint;
    final nameController = TextEditingController();
    final addressController = TextEditingController();
    final mapsController = TextEditingController();
    final notesController = TextEditingController();
    final result = await showAppSheet<Map<String, Object?>>(
      parentContext,
      title: 'Novo ponto de encontro',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: addressController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Endereço'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: mapsController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Link do mapa'),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.quiet(
                  icon: AppIcons.pino,
                  label: pickedPoint == null
                      ? 'Marcar o ponto no mapa'
                      : 'Ponto marcado (toque para ajustar)',
                  onPressed: () async {
                    final point = await pickLocationPoint(
                      sheetContext,
                      initial: pickedPoint,
                      fallbackCenter:
                          fallbackCenter ?? const LatLng(-22.45, -43.1),
                    );
                    if (point != null) {
                      setSheetState(() => pickedPoint = point);
                    }
                  },
                ),
              ),
              TextField(
                controller: notesController,
                textCapitalization: TextCapitalization.sentences,
                scrollPadding: const EdgeInsets.only(bottom: 120),
                decoration: const InputDecoration(labelText: 'Observações'),
              ),
              const SizedBox(height: 16),
              AppButton.primary(
                label: 'Salvar local',
                expand: true,
                onPressed: () {
                  if (nameController.text.trim().isEmpty) {
                    _showMessage(
                      'Informe o nome do ponto de encontro.',
                      isError: true,
                    );
                    return;
                  }
                  Navigator.pop(sheetContext, {
                    'name': nameController.text.trim(),
                    'address': addressController.text.trim(),
                    'maps_url': mapsController.text.trim(),
                    'notes': notesController.text.trim(),
                    if (pickedPoint != null) 'lat': pickedPoint!.latitude,
                    if (pickedPoint != null) 'lng': pickedPoint!.longitude,
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
    nameController.dispose();
    addressController.dispose();
    mapsController.dispose();
    notesController.dispose();
    return result;
  }

  // ---------------------------------------------------------- Período e gerar

  /// Folha com "De" e "Até" (no lugar do seletor de período do Material).
  Future<DateTimeRange?> _pickPeriod({
    required String title,
    required String confirmLabel,
    required DateTimeRange initial,
  }) {
    var start = initial.start;
    var end = initial.end;
    return showAppSheet<DateTimeRange>(
      context,
      title: title,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PickRow(
                icon: AppIcons.calendario,
                label: 'De',
                value: _longDate(start),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: start,
                    firstDate: DateTime(start.year - 10),
                    lastDate: DateTime(start.year + 10, 12, 31),
                  );
                  if (picked != null) {
                    setSheetState(() {
                      start = picked;
                      if (end.isBefore(start)) end = start;
                    });
                  }
                },
              ),
              const SizedBox(height: 8),
              _PickRow(
                icon: AppIcons.calendario,
                label: 'Até',
                value: _longDate(end),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: end,
                    firstDate: start,
                    lastDate: DateTime(start.year + 10, 12, 31),
                  );
                  if (picked != null) setSheetState(() => end = picked);
                },
              ),
              const SizedBox(height: 16),
              AppButton.primary(
                label: confirmLabel,
                expand: true,
                onPressed: () =>
                    Navigator.pop(ctx, DateTimeRange(start: start, end: end)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _generateOutings(MobileAppController controller) async {
    final now = _now();
    final selected = await _pickPeriod(
      title: 'Escolha o período para gerar as saídas',
      confirmLabel: 'Gerar período',
      initial: DateTimeRange(
        start: DateTime(now.year, now.month, now.day),
        end: DateTime(now.year, now.month, now.day + 13),
      ),
    );
    if (selected == null || !mounted) return;
    try {
      final result = await controller.generateFieldOutings(
        from: _dateKey(selected.start),
        through: _dateKey(selected.end),
        month: _monthKey,
      );
      if (mounted) {
        _showMessage(
          '${result['criadas'] ?? 0} saída(s) criada(s); ${result['existentes'] ?? 0} já estavam no calendário.',
        );
      }
    } on Object catch (error) {
      if (mounted) _showMessage(_friendlyError(error), isError: true);
    }
  }

  Future<void> _repeatWeek(MobileAppController controller) async {
    try {
      final result = await controller.repeatPreviousFieldWeek(
        _dateKey(_selectedDay),
      );
      if (mounted) {
        _showMessage(
          '${result['created'] ?? 0} saída(s) repetida(s); ${result['skipped'] ?? 0} já existiam.',
        );
      }
    } on Object catch (error) {
      if (mounted) _showMessage(_friendlyError(error), isError: true);
    }
  }

  Future<void> _exportSchedule() async {
    final today = _now();
    var daysUntilSunday = DateTime.sunday - today.weekday;
    if (daysUntilSunday <= 0) daysUntilSunday += 7;
    final defaultStart = DateTime(
      today.year,
      today.month,
      today.day + daysUntilSunday,
    );
    final range = await _pickPeriod(
      title: 'Escolha o período da programação',
      confirmLabel: 'Carregar dias',
      initial: DateTimeRange(
        start: defaultStart,
        end: DateTime(
          defaultStart.year,
          defaultStart.month,
          defaultStart.day + 6,
        ),
      ),
    );
    if (range == null || !mounted) return;

    setState(() => _isExportingSchedule = true);
    try {
      final from = _dateKey(range.start);
      final through = _dateKey(range.end);
      final controller = ref.read(mobileAppControllerProvider.notifier);
      final days = await controller.fieldScheduleExportDays(
        from: from,
        through: through,
      );
      if (!mounted) return;
      if (days.isEmpty) {
        _showMessage('Nenhuma saída de campo nesse período.');
        return;
      }

      setState(() => _isExportingSchedule = false);
      final selection = await _selectScheduleDays(
        from: range.start,
        through: range.end,
        days: days,
      );
      if (selection == null || !mounted) return;

      setState(() => _isExportingSchedule = true);
      final bytes = await controller.exportFieldSchedule(
        from: selection.from,
        through: selection.through,
        days: selection.days,
        title: selection.title,
        format: selection.format,
      );
      if (!mounted) return;

      final isPdf = selection.format == 'pdf';
      await FieldScheduleShareService.shareFile(
        bytes: bytes,
        fileName:
            'programacao-campo-${selection.from}-a-${selection.through}.${isPdf ? 'pdf' : 'png'}',
        mimeType: isPdf ? 'application/pdf' : 'image/png',
        title:
            'Programação de campo · ${_longDate(range.start)} a ${_longDate(range.end)}',
      );
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage(
          error.message == null
              ? 'O iPhone não conseguiu abrir o compartilhamento do arquivo.'
              : 'O iPhone não conseguiu compartilhar: ${error.message}',
          isError: true,
        );
      }
    } on Object catch (error) {
      if (mounted) {
        final message = error is StateError
            ? error.message.toString()
            : error is MissingPluginException
            ? 'O compartilhamento não está disponível nesta instalação. Atualize o aplicativo.'
            : MobileApi.messageForError(error);
        _showMessage(message, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isExportingSchedule = false);
    }
  }

  Future<_ScheduleExportSelection?> _selectScheduleDays({
    required DateTime from,
    required DateTime through,
    required List<FieldScheduleExportDay> days,
  }) async {
    final selectedDays = days.map((day) => day.dateKey).toSet();
    final titleController = TextEditingController();
    final selection = await showAppSheet<_ScheduleExportSelection>(
      context,
      title: 'Exportar programação',
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          _ScheduleExportSelection build(String format) =>
              _ScheduleExportSelection(
                from: _dateKey(from),
                through: _dateKey(through),
                days: _orderedSelectedDays(days, selectedDays),
                title: titleController.text.trim(),
                format: format,
              );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Text(
                  '${_longDate(from)} a ${_longDate(through)}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.inkMid,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    AppButton.quiet(
                      label: 'Marcar todos',
                      onPressed: () => setSheetState(
                        () => selectedDays.addAll(days.map((d) => d.dateKey)),
                      ),
                    ),
                    AppButton.quiet(
                      label: 'Desmarcar',
                      onPressed: () => setSheetState(selectedDays.clear),
                    ),
                  ],
                ),
              ),
              for (final day in days)
                _DayCheckRow(
                  title: _dayTitle(day.date),
                  subtitle:
                      '${day.outingsCount} saída(s)${day.times.isEmpty ? '' : ' · ${day.times.join(', ')}'}',
                  checked: selectedDays.contains(day.dateKey),
                  onTap: () => setSheetState(() {
                    if (!selectedDays.remove(day.dateKey)) {
                      selectedDays.add(day.dateKey);
                    }
                  }),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: titleController,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Título da programação',
                    hintText: 'Arranjo para o serviço de campo',
                    counterText: '',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: AppButton.secondary(
                  label: 'Imagem para mensagem',
                  expand: true,
                  onPressed: selectedDays.isEmpty
                      ? null
                      : () => Navigator.of(sheetContext).pop(build('image')),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: AppButton.primary(
                  label: 'Compartilhar PDF',
                  expand: true,
                  onPressed: selectedDays.isEmpty
                      ? null
                      : () => Navigator.of(sheetContext).pop(build('pdf')),
                ),
              ),
            ],
          );
        },
      ),
    );
    titleController.dispose();
    return selection;
  }

  List<String> _orderedSelectedDays(
    List<FieldScheduleExportDay> days,
    Set<String> selectedDays,
  ) => days
      .where((day) => selectedDays.contains(day.dateKey))
      .map((day) => day.dateKey)
      .toList(growable: false);

  // ------------------------------------------------------------------- Ações

  Future<void> _outingAction(
    String action,
    FieldOuting outing,
    FieldCalendarData calendar,
  ) async {
    final controller = ref.read(mobileAppControllerProvider.notifier);
    try {
      switch (action) {
        case 'edit':
          await _editOuting(calendar, outing: outing);
        case 'done':
          await controller.setFieldOutingSituation(
            outing.id,
            'concluida',
            month: _monthKey,
          );
        case 'cancel':
          await controller.setFieldOutingSituation(
            outing.id,
            'cancelada',
            month: _monthKey,
          );
        case 'pending':
          await controller.setFieldOutingSituation(
            outing.id,
            'pendente',
            month: _monthKey,
          );
        case 'delete':
          final confirm = await AppDialog.confirm(
            context,
            title: 'Excluir saída?',
            message: 'A programação e os vínculos desta saída serão removidos.',
            confirmLabel: 'Excluir',
            destructive: true,
          );
          if (confirm) {
            await controller.deleteFieldOuting(outing.id, month: _monthKey);
            if (mounted) _showMessage('Saída excluída.');
          }
      }
    } on Object catch (error) {
      if (mounted) _showMessage(_friendlyError(error), isError: true);
    }
  }

  Future<void> _deletePattern(
    MobileAppController controller,
    FieldOutingPattern pattern,
  ) async {
    final confirm = await AppDialog.confirm(
      context,
      title: 'Excluir padrão semanal?',
      message: 'As saídas já criadas no calendário serão preservadas.',
      confirmLabel: 'Excluir padrão',
      destructive: true,
    );
    if (!confirm) return;
    try {
      await controller.deleteFieldPattern(pattern.id, month: _monthKey);
      if (mounted) {
        _showMessage('Padrão excluído; as saídas existentes foram mantidas.');
      }
    } on Object catch (error) {
      if (mounted) _showMessage(_friendlyError(error), isError: true);
    }
  }

  void _changeMonth(int difference) {
    setState(() {
      _month = DateTime(_month.year, _month.month + difference);
      if (_selectedDay.year != _month.year ||
          _selectedDay.month != _month.month) {
        _selectedDay = DateTime(_month.year, _month.month, 1);
      }
    });
    unawaited(
      ref
          .read(mobileAppControllerProvider.notifier)
          .refreshFieldCalendar(month: _monthKey),
    );
  }

  void _showMessage(String text, {bool isError = false}) {
    showAppToast(
      context,
      text,
      tone: isError ? AppStatusTone.red : AppStatusTone.green,
    );
  }

  String _friendlyError(Object error) {
    if (error is DioException) {
      final response = error.response?.data;
      if (response is Map) {
        final errors = response['errors'];
        if (errors is Map) {
          for (final value in errors.values) {
            if (value is List && value.isNotEmpty && value.first is String) {
              return value.first as String;
            }
          }
        }
        final message = response['message'];
        if (message is String &&
            message.isNotEmpty &&
            message != 'The given data was invalid.') {
          return message;
        }
      }
      return MobileApi.messageForError(error);
    }
    return 'Não foi possível salvar agora. Confira a conexão e tente novamente.';
  }

  int get _currentServiceYear {
    final today = _now();
    return today.month >= 9 ? today.year + 1 : today.year;
  }

  static bool _sameDate(DateTime? first, DateTime second) =>
      first != null &&
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  static String _dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static String _shortDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  static String _longDate(DateTime date) =>
      '${date.day} de ${_monthNames[date.month - 1]} de ${date.year}';

  /// "Sábado, 26 de dezembro".
  static String _dayTitle(DateTime date) =>
      '${_capital(_weekdayNames[date.weekday % 7])}, ${date.day} de ${_monthNames[date.month - 1]}';

  static String _capital(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  static TimeOfDay _parseTime(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return const TimeOfDay(hour: 9, minute: 0);
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }

  static String _timeString(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  static const _monthNames = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];
  static const _weekdayNames = [
    'domingo',
    'segunda-feira',
    'terça-feira',
    'quarta-feira',
    'quinta-feira',
    'sexta-feira',
    'sábado',
  ];
  static const _weekdays = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];
  static const _weekdayShort = [
    'Dom',
    'Seg',
    'Ter',
    'Qua',
    'Qui',
    'Sex',
    'Sáb',
  ];
}

/// Rótulo de grupo de informação (11 w700 caixa alta).
class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
      color: AppColors.inkWeak,
    ),
  );
}

/// Trechos a que a saída se refere: cartão, ponto de entrada e ruas; quando o
/// ponto tem local próprio, endereço e referência para reconhecê-lo.
class _StreetPointsList extends StatelessWidget {
  const _StreetPointsList({required this.points});

  final List<FieldOutingStreetPoint> points;

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(
      fontSize: 13.5,
      height: 1.3,
      color: AppColors.inkMid,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Overline('Trechos desta saída'),
        for (final point in points)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.label,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                if (point.streets.isNotEmpty)
                  Text(point.streets.join(', '), style: muted),
                if ((point.location?.address ?? '').isNotEmpty)
                  Text(point.location!.address, style: muted),
                if ((point.location?.reference ?? '').isNotEmpty)
                  Text('Ref.: ${point.location!.reference}', style: muted),
              ],
            ),
          ),
      ],
    );
  }
}

/// Ícone pequeno e texto (dirigente, padrão semanal).
class _MiniLabel extends StatelessWidget {
  const _MiniLabel({required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppIcon(icon, size: 16, color: AppColors.inkWeak),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
        ),
      ),
    ],
  );
}

/// Grupo da saída: a cor vem do cadastro do grupo.
class _GroupChip extends StatelessWidget {
  const _GroupChip({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = color ?? AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: base.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: base, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Linha de escolha com rótulo e valor; toque abre o seletor.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: AppColors.borderStrong),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          child: Row(
            children: [
              AppIcon(icon, size: 20, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkWeak,
                      ),
                    ),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'Remover',
                  onPressed: onClear,
                  icon: const AppIcon(AppIcons.fechar, size: 18),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: AppIcon(
                    AppIcons.chevronDireita,
                    size: 18,
                    color: AppColors.arrow,
                    strokeWidth: 2,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Pílula de escolha (dia da semana, grupo).
class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.dot,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dot;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.borderStrong,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dot != null) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Dia da exportação com caixa de marcar.
class _DayCheckRow extends StatelessWidget {
  const _DayCheckRow({
    required this.title,
    required this.subtitle,
    required this.checked,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: checked ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: checked ? AppColors.primary : AppColors.borderStrong,
                  width: 1.5,
                ),
              ),
              child: checked
                  ? const AppIcon(
                      AppIcons.check,
                      size: 16,
                      color: Colors.white,
                      strokeWidth: 2.6,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.inkMid,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ScheduleExportSelection {
  const _ScheduleExportSelection({
    required this.from,
    required this.through,
    required this.days,
    required this.title,
    required this.format,
  });

  final String from;
  final String through;
  final List<String> days;
  final String title;
  final String format;
}
