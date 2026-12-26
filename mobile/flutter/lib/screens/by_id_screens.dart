/// Abre cartão de rua ou condomínio só com o número (busca, QR, pendências).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'letters_screen.dart';
import 'street_card_detail_screen.dart';

class StreetCardByIdScreen extends ConsumerWidget {
  const StreetCardByIdScreen({required this.id, super.key});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    for (final card in app.streetCards) {
      if (card.id == id) return StreetCardDetailScreen(card: card);
    }
    return _Loading(
      title: 'Cartão de rua',
      loading: app.isLoadingStreetCards,
      error: app.streetCardsError,
      load: () => ref
          .read(mobileAppControllerProvider.notifier)
          .refreshStreetCards(force: true),
    );
  }
}

class CondominiumByIdScreen extends ConsumerWidget {
  const CondominiumByIdScreen({required this.id, super.key});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    for (final item in app.condominiums) {
      if (item.id == id) return CondominiumLettersScreen(condominium: item);
    }
    return _Loading(
      title: 'Condomínio',
      loading: app.isLoadingLetters,
      error: app.lettersError,
      load: () => ref
          .read(mobileAppControllerProvider.notifier)
          .refreshCondominiums(force: true),
    );
  }
}

class _Loading extends StatefulWidget {
  const _Loading({
    required this.title,
    required this.loading,
    required this.error,
    required this.load,
  });

  final String title;
  final bool loading;
  final String? error;
  final Future<void> Function() load;

  @override
  State<_Loading> createState() => _LoadingState();
}

class _LoadingState extends State<_Loading> {
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await widget.load();
    if (mounted) setState(() => _asked = true);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: widget.title,
    body: widget.loading || !_asked
        ? const AppSkeleton.list(count: 4)
        : AppErrorState(
            message: widget.error ?? 'Não achei este item na congregação. Ele pode ter sido arquivado.',
            onRetry: _load,
          ),
  );
}
