/// Cartão branco (raio 16, linha #D3DAE2, sombra leve) e seu cabeçalho.
///
/// Uso: `AppCard(child: ...)`; `AppCardHeader('Precisa de você', linkLabel: 'Ver todas (3)', onLink: ...)`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: radius,
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class AppCardHeader extends StatelessWidget {
  const AppCardHeader(
    this.title, {
    super.key,
    this.linkLabel,
    this.onLink,
    this.divider = true,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 4, 0),
  });

  final String title;

  /// Ex.: "Ver todas" ou "Ver todas (3)".
  final String? linkLabel;
  final VoidCallback? onLink;
  final bool divider;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: padding,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  if (linkLabel != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth * .55),
                      child: TextButton(
                        onPressed: onLink,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          textStyle: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        child: Text(
                          linkLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (divider) const Divider(height: 1, color: AppColors.border),
      ],
    );
  }
}
