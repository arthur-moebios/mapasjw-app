/// Estados de tela: vazio, erro com "Tentar de novo", esqueleto e faixa sem
/// conexão.
///
/// Uso: `AppEmpty(icon: AppIcons.check, message: 'Tudo em dia por aqui.')`;
/// `AppErrorState(message: '...', onRetry: recarregar)`; `AppSkeleton.list()`; `AppOfflineBanner()`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_buttons.dart';
import 'app_icon.dart';

class AppEmpty extends StatelessWidget {
  const AppEmpty({
    super.key,
    required this.message,
    this.icon = AppIcons.check,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String message;
  final String icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Sem o preenchimento vertical grande (para dentro de cartão).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 24,
          vertical: compact ? 20 : 40,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 30, color: AppColors.arrow, strokeWidth: 1.6),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppColors.inkMid,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              AppButton.secondary(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Tentar de novo',
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: const AppIcon(
                AppIcons.alerta,
                size: 28,
                color: AppColors.danger,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppColors.ink,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              AppButton.primary(label: retryLabel, onPressed: onRetry),
            ],
          ],
        ),
      ),
    );
  }
}

enum _SkeletonKind { lines, cards, list }

/// Esqueleto cinza que pulsa de leve (parado se o sistema pede menos
/// movimento).
class AppSkeleton extends StatefulWidget {
  const AppSkeleton.lines({super.key, this.count = 4})
    : _kind = _SkeletonKind.lines;
  const AppSkeleton.cards({super.key, this.count = 3})
    : _kind = _SkeletonKind.cards;
  const AppSkeleton.list({super.key, this.count = 5})
    : _kind = _SkeletonKind.list;

  final int count;
  final _SkeletonKind _kind;

  @override
  State<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends State<AppSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _c.value = .5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _bar(double h, {double? w, double r = 6}) => Container(
    height: h,
    width: w,
    decoration: BoxDecoration(
      color: AppColors.graySoft,
      borderRadius: BorderRadius.circular(r),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final body = switch (widget._kind) {
      _SkeletonKind.lines => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < widget.count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FractionallySizedBox(
                widthFactor: i.isOdd ? .7 : 1,
                child: _bar(14),
              ),
            ),
        ],
      ),
      _SkeletonKind.cards => Column(
        children: [
          for (var i = 0; i < widget.count; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(16, w: 140),
                  const SizedBox(height: 12),
                  _bar(12),
                  const SizedBox(height: 8),
                  FractionallySizedBox(widthFactor: .6, child: _bar(12)),
                ],
              ),
            ),
        ],
      ),
      _SkeletonKind.list => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            for (var i = 0; i < widget.count; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    _bar(40, w: 40, r: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _bar(14),
                          const SizedBox(height: 8),
                          FractionallySizedBox(
                            widthFactor: .55,
                            child: _bar(11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    };
    return Semantics(
      label: 'Carregando',
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) =>
              Opacity(opacity: .55 + .45 * _c.value, child: child),
          child: body,
        ),
      ),
    );
  }
}

/// Faixa fina de "sem conexão".
class AppOfflineBanner extends StatelessWidget {
  const AppOfflineBanner({
    super.key,
    this.message = 'Sem conexão. Mostrando o que estava salvo.',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.amberSoft,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const AppIcon(
            AppIcons.nuvemCortada,
            size: 18,
            color: AppColors.amber,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.3,
                color: AppColors.amber,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
