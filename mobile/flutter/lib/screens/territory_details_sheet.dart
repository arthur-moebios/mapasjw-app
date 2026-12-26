import 'package:flutter/material.dart';

import '../models/mobile_models.dart';
import '../ui/ui.dart';

/// Resumo compacto da situação de um cartão: situação, abertura, conclusão,
/// quem concluiu e, se houver, a conclusão forçada com a observação.
class TerritorySituationSummary extends StatelessWidget {
  const TerritorySituationSummary({
    required this.situation,
    required this.situationLabel,
    this.openedAt,
    this.concludedAt,
    this.concludedBy,
    this.forcedCompletion = false,
    this.completionNote,
    super.key,
  });

  factory TerritorySituationSummary.fromTerritory(Territory territory) =>
      TerritorySituationSummary(
        situation: territory.situation,
        situationLabel: territory.situationLabel,
        openedAt: territory.openedAt,
        concludedAt: territory.concludedAt,
        concludedBy: territory.concludedBy,
        forcedCompletion: territory.forcedCompletion,
        completionNote: territory.completionNote,
      );

  factory TerritorySituationSummary.fromDetails(TerritoryDetails details) =>
      TerritorySituationSummary(
        situation: details.situation,
        situationLabel: details.displaySituation,
        openedAt: details.openedAt,
        concludedAt: details.concludedAt,
        concludedBy: details.concludedBy,
        forcedCompletion: details.forcedCompletion,
        completionNote: details.completionNote,
      );

  final String situation;
  final String situationLabel;
  final DateTime? openedAt;
  final DateTime? concludedAt;
  final String? concludedBy;
  final bool forcedCompletion;
  final String? completionNote;

  static Color colorFor(String situation) => switch (situation) {
    'em_andamento' => AppColors.mapInProgress,
    'concluido' => AppColors.mapDone,
    _ => AppColors.mapAvailable,
  };

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 13.5,
      height: 1.4,
      color: AppColors.inkMid,
    );
    final concluded = concludedAt != null
        ? 'Concluído em ${formatDatePtBr(concludedAt)}'
              '${concludedBy == null ? '' : ' por $concludedBy'}'
        : null;
    final tone = switch (situation) {
      'em_andamento' => AppStatusTone.amber,
      'concluido' => AppStatusTone.green,
      _ => AppStatusTone.gray,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppStatusChip(situationLabel, tone, dot: true),
            if (forcedCompletion)
              const AppStatusChip('Conclusão forçada', AppStatusTone.amber),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          openedAt == null
              ? 'Sem data de abertura'
              : 'Aberto em ${formatDatePtBr(openedAt)}',
          style: style,
        ),
        if (concluded != null) Text(concluded, style: style),
        if (completionNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Observação: $completionNote', style: style),
          ),
      ],
    );
  }
}

/// Abre a folha com os detalhes completos do cartão. Use [details] quando já
/// estiverem carregados, ou [loader] para buscá-los ao abrir.
Future<void> showTerritoryDetailsSheet(
  BuildContext context, {
  required String title,
  TerritoryDetails? details,
  Future<TerritoryDetails> Function()? loader,
}) {
  assert(details != null || loader != null);
  return showAppSheet<void>(
    context,
    title: title,
    builder: (sheetContext) =>
        _TerritoryDetailsSheet(details: details, loader: loader),
  );
}

class _TerritoryDetailsSheet extends StatefulWidget {
  const _TerritoryDetailsSheet({this.details, this.loader});

  final TerritoryDetails? details;
  final Future<TerritoryDetails> Function()? loader;

  @override
  State<_TerritoryDetailsSheet> createState() => _TerritoryDetailsSheetState();
}

class _TerritoryDetailsSheetState extends State<_TerritoryDetailsSheet> {
  late Future<TerritoryDetails> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.details != null
        ? Future.value(widget.details)
        : widget.loader!();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TerritoryDetails>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: AppSkeleton.lines(count: 5),
        );
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return AppErrorState(
          message: 'Não foi possível carregar os detalhes do cartão.',
          onRetry: () => setState(_load),
        );
      }
      return TerritoryDetailsBody(details: snapshot.data!);
    },
  );
}

class TerritoryDetailsBody extends StatelessWidget {
  const TerritoryDetailsBody({required this.details, super.key});

  final TerritoryDetails details;

  @override
  Widget build(BuildContext context) {
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: AppColors.inkWeak,
        ),
      ),
    );
    Widget empty(String text) => Text(
      text,
      style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
    );
    Widget leadIcon(String icon, Color color, Color bg) => Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: AppIcon(icon, size: 20, color: color),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (details.group != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                details.group!,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkMid,
                ),
              ),
            ),
          TerritorySituationSummary.fromDetails(details),
          heading('Locais'),
          if (details.locations.isEmpty)
            empty('Nenhum local cadastrado neste cartão.')
          else
            AppListCard(
              children: [
                for (final location in details.locations)
                  AppListRow(
                    title: location.name,
                    subtitle: [
                      location.address,
                      location.neighborhood,
                    ].where((part) => part.isNotEmpty).join(' · '),
                    leading: leadIcon(
                      location.worked ? AppIcons.check : AppIcons.pino,
                      location.worked ? AppColors.green : AppColors.inkWeak,
                      location.worked
                          ? AppColors.greenSoft
                          : AppColors.graySoft,
                    ),
                    chip: location.worked
                        ? const AppStatusChip('Trabalhado', AppStatusTone.green)
                        : const AppStatusChip('Pendente', AppStatusTone.gray),
                    showArrow: false,
                  ),
              ],
            ),
          heading('Histórico de ciclos'),
          if (details.cycles.isEmpty)
            empty('Nenhum ciclo registrado.')
          else
            AppListCard(
              children: [
                for (final cycle in details.cycles)
                  AppListRow(
                    title:
                        'Aberto em ${formatDatePtBr(cycle.openedAt)} → '
                        '${cycle.closedAt == null ? 'em andamento' : 'concluído em ${formatDatePtBr(cycle.closedAt)}'}',
                    subtitle: cycle.concludedBy == null
                        ? null
                        : 'Concluído por ${cycle.concludedBy}',
                    leading: leadIcon(
                      cycle.closedAt == null ? AppIcons.rota : AppIcons.check,
                      cycle.closedAt == null
                          ? AppColors.amber
                          : AppColors.green,
                      cycle.closedAt == null
                          ? AppColors.amberSoft
                          : AppColors.greenSoft,
                    ),
                    showArrow: false,
                  ),
              ],
            ),
          heading('Últimas passagens'),
          if (details.recentPasses.isEmpty)
            empty('Nenhuma passagem recente.')
          else
            AppListCard(
              children: [
                for (final pass in details.recentPasses)
                  AppListRow(
                    title:
                        '${formatDatePtBr(pass.date)}'
                        '${pass.publisher == null ? '' : ' · ${pass.publisher}'}',
                    subtitle: [
                      if (pass.outingLeader != null)
                        'Dirigente: ${pass.outingLeader}',
                      if (pass.location != null) 'Local: ${pass.location}',
                    ].join(' · '),
                    leading: leadIcon(
                      AppIcons.pessoa,
                      AppColors.primary,
                      AppColors.primarySoft,
                    ),
                    showArrow: false,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
