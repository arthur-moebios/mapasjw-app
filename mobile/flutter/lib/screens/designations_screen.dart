import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'letters_common.dart';

/// Designações: quem trabalha cada território, com busca e filtro por pessoa.
class DesignationsScreen extends ConsumerStatefulWidget {
  const DesignationsScreen({super.key});

  @override
  ConsumerState<DesignationsScreen> createState() => _DesignationsScreenState();
}

class _DesignationsScreenState extends ConsumerState<DesignationsScreen> {
  final TextEditingController _searchController = TextEditingController();
  Future<MobileDesignationsData>? _dataFuture;
  MobileDesignationsData? _last;
  int? _congregationId;
  String _search = '';
  bool _groupByPerson = false;
  int? _personId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final congregationId = app.selectedCongregationId;

    if (_congregationId != congregationId) {
      _congregationId = congregationId;
      _last = null;
      _personId = null;
      _dataFuture = congregationId == null
          ? null
          : ref
                .read(mobileAppControllerProvider.notifier)
                .loadNativeDesignations();
    }

    if (congregationId == null) {
      return const AppPage(
        title: 'Designações',
        body: AppEmpty(
          icon: AppIcons.pessoas,
          message: 'Escolha uma congregação para ver as designações.',
        ),
      );
    }
    return AppPage(
      title: 'Designações',
      body: FutureBuilder<MobileDesignationsData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          final data = snapshot.data ?? _last;
          if (snapshot.data != null) _last = snapshot.data;
          if (data == null) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const AppSkeleton.cards();
            }
            final error = snapshot.error;
            return AppErrorState(
              message: error is StateError ? error.message.toString() : 'Não deu para carregar as designações. Confira a conexão e tente de novo.',
              onRetry: _reload,
            );
          }
          return _content(data);
        },
      ),
    );
  }

  Future<void> _pickPerson(List<MobileDesignation> all) async {
    final people = <int, String>{};
    for (final item in all) {
      people[item.personId] = item.person;
    }
    final ordered = people.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    final picked = await showAppSheet<int?>(
      context,
      title: 'Filtrar por pessoa',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Todas as pessoas',
            selected: _personId == null,
            onTap: () => Navigator.of(ctx).pop(-1),
          ),
          for (final p in ordered)
            AppSheetItem(
              label: p.value,
              selected: _personId == p.key,
              onTap: () => Navigator.of(ctx).pop(p.key),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _personId = picked == -1 ? null : picked);
  }

  Widget _content(MobileDesignationsData data) {
    final query = normalizeLetterSearch(_search);
    final assignments = data.assignments
        .where((item) {
          if (_personId != null && item.personId != _personId) return false;
          return query.isEmpty ||
              normalizeLetterSearch(
                '${item.person} ${item.condominium} ${item.place} ${item.level}',
              ).contains(query);
        })
        .toList(growable: false);
    final groups = <String, List<MobileDesignation>>{};
    for (final item in assignments) {
      final key = _groupByPerson
          ? 'person:${item.personId}'
          : 'condominium:${item.condominiumId}';
      groups.putIfAbsent(key, () => []).add(item);
    }
    final personName = _personId == null
        ? null
        : data.assignments
              .where((a) => a.personId == _personId)
              .map((a) => a.person)
              .firstOrNull;

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              '${data.assignments.length} locais · ${data.peopleCount} pessoas · ${data.condominiumsCount} condomínios',
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: LetterSearchField(
              controller: _searchController,
              hint: 'Buscar pessoa ou local',
              onChanged: (value) => setState(() => _search = value),
            ),
          ),
          AppFilterBar<bool>(
            options: const [
              AppFilterOption(false, 'Por território'),
              AppFilterOption(true, 'Por pessoa'),
            ],
            selected: _groupByPerson,
            onChanged: (value) => setState(() => _groupByPerson = value),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppButton.secondary(
                key: const ValueKey('filtro-pessoa'),
                label: personName ?? 'Pessoa: todas',
                icon: AppIcons.pessoa,
                onPressed: () => _pickPerson(data.assignments),
              ),
            ),
          ),
          if (assignments.isEmpty)
            const AppEmpty(
              icon: AppIcons.busca,
              message: 'Nenhuma designação com essa busca.',
            )
          else
            for (final group in groups.values)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _GroupCard(items: group, byPerson: _groupByPerson),
              ),
        ],
      ),
    );
  }

  Future<void> _reload() async {
    setState(() {
      _dataFuture = ref
          .read(mobileAppControllerProvider.notifier)
          .loadNativeDesignations();
    });
    try {
      await _dataFuture;
    } on Object {
      // O erro aparece na tela.
    }
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.items, required this.byPerson});

  final List<MobileDesignation> items;
  final bool byPerson;

  @override
  Widget build(BuildContext context) {
    final first = items.first;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    byPerson ? first.person : first.condominium,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  items.length == 1
                      ? '1 designação'
                      : '${items.length} designações',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.inkWeak,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _row(items[i]),
          ],
        ],
      ),
    );
  }

  Widget _row(MobileDesignation item) {
    final date = item.since?.split('-').reversed.join('/');
    return AppListRow(
      icon: byPerson ? AppIcons.pino : AppIcons.pessoa,
      title: byPerson ? item.place : item.person,
      subtitle: byPerson
          ? '${item.condominium} · ${item.level}'
          : '${item.level} · ${item.condominium}',
      chip: date == null ? null : AppStatusChip(date, AppStatusTone.gray),
      showArrow: false,
    );
  }
}
