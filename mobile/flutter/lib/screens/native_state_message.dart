import 'package:flutter/material.dart';

import '../ui/ui.dart';

/// Mensagem centralizada para vazio, erro e aviso das telas de consulta.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.graySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 28, color: AppColors.inkMid),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.inkMid,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    ),
  );
}

/// Texto do erro de carregamento: StateError traz a mensagem do app.
String loadErrorText(Object? error) => error is StateError
    ? error.message.toString()
    : 'Verifique a conexão e tente novamente.';

/// Estado de erro das telas de consulta: texto do erro e "Tentar de novo".
class LoadErrorView extends StatelessWidget {
  const LoadErrorView({required this.error, required this.onRetry, super.key});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => AppErrorState(
    message: 'Não foi possível carregar. ${loadErrorText(error)}',
    onRetry: onRetry,
  );
}

/// Cabeçalho com navegação de mês (setas anterior/próximo).
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.label,
    required this.previous,
    required this.next,
    required this.onMonth,
  });

  final String label;
  final String? previous;
  final String? next;
  final ValueChanged<String> onMonth;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _Arrow(
        tooltip: 'Mês anterior',
        icon: AppIcons.voltar,
        onTap: previous == null ? null : () => onMonth(previous!),
      ),
      Expanded(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
      ),
      _Arrow(
        tooltip: 'Próximo mês',
        icon: AppIcons.chevronDireita,
        onTap: next == null ? null : () => onMonth(next!),
      ),
    ],
  );
}

class _Arrow extends StatelessWidget {
  const _Arrow({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final String icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    icon: AppIcon(
      icon,
      size: 22,
      strokeWidth: 2.2,
      color: onTap == null ? AppColors.borderStrong : AppColors.primary,
    ),
  );
}

/// Cartão de título de grupo: rótulo em caixa alta (11 w700) sobre o conteúdo.
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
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
}
