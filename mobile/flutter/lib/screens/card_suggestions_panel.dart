import 'dart:async';

import 'package:flutter/material.dart';

import '../models/mobile_models.dart';
import '../ui/ui.dart';

const _weekdayNames = [
  'domingo',
  'segunda-feira',
  'terça-feira',
  'quarta-feira',
  'quinta-feira',
  'sexta-feira',
  'sábado',
];

/// Painel "Cartões sugeridos" de uma saída de campo (somente leitura).
///
/// Recarrega quando [requestKey] muda, aguardando [debounce] para não
/// consultar o servidor a cada tecla digitada.
class CardSuggestionsPanel extends StatefulWidget {
  const CardSuggestionsPanel({
    required this.loader,
    required this.requestKey,
    required this.weekday,
    this.debounce = const Duration(milliseconds: 500),
    super.key,
  });

  final Future<CardSuggestions> Function() loader;
  final Object requestKey;

  /// Dia da semana da saída, 0 = domingo ... 6 = sábado.
  final int weekday;
  final Duration debounce;

  @override
  State<CardSuggestionsPanel> createState() => _CardSuggestionsPanelState();
}

class _CardSuggestionsPanelState extends State<CardSuggestionsPanel> {
  Timer? _timer;
  Future<CardSuggestions>? _future;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _future = widget.loader();
  }

  @override
  void didUpdateWidget(CardSuggestionsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.requestKey != widget.requestKey) {
      _timer?.cancel();
      _timer = Timer(widget.debounce, _reload);
    }
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _requestId++;
      _future = widget.loader();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      key: ValueKey('card-suggestions-$_requestId'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<CardSuggestions>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: AppSkeleton.cards(count: 2),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return AppErrorState(
                message: 'Não foi possível carregar as sugestões.',
                onRetry: _reload,
              );
            }
            final data = snapshot.data!;
            final regions = data.regionsForWeekday(widget.weekday);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (regions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppIcon(
                          AppIcons.pino,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Região do dirigente: ${regions.join(', ')} '
                            '(${_weekdayNames[widget.weekday % 7]})',
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: AppColors.inkMid,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (data.suggestions.isEmpty)
                  const AppEmpty(
                    icon: AppIcons.cartas,
                    message: 'Nenhum cartão para sugerir no momento.',
                    compact: true,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: AppListCard(
                      children: [
                        for (final suggestion in data.suggestions)
                          _SuggestionTile(suggestion: suggestion),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.suggestion});

  final CardSuggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final apoio = [
      if (suggestion.group != null) suggestion.group!,
      suggestion.idleLabel,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            suggestion.label,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            apoio,
            style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
          ),
          if (suggestion.nearRegion != null) ...[
            const SizedBox(height: 6),
            AppStatusChip(
              'Perto: ${suggestion.nearRegion}',
              AppStatusTone.blue,
            ),
          ],
          if (suggestion.reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              suggestion.reason,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: AppColors.inkWeak,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Abre as sugestões de uma saída já existente em uma folha.
Future<void> showCardSuggestionsSheet(
  BuildContext context, {
  required Future<CardSuggestions> Function() loader,
  required Object requestKey,
  required int weekday,
}) => showAppSheet<void>(
  context,
  title: 'Cartões sugeridos',
  builder: (sheetContext) => CardSuggestionsPanel(
    loader: loader,
    requestKey: requestKey,
    weekday: weekday,
  ),
);
