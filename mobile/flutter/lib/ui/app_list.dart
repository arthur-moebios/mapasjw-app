/// Linhas de lista no padrão do site: ícone tonal 40x40 (raio 12) ou miniatura,
/// título (até 2 linhas), apoio, chip e seta.
///
/// Uso: `AppListCard(children: [AppListRow(icon: AppIcons.carrinho, title: ..., onTap: ...)])`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_card.dart';
import 'app_icon.dart';

class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconTone = AppStatusTone.brand,
    this.leading,
    this.chip,
    this.chipBelow = false,
    this.trailing,
    this.showArrow = true,
    this.onTap,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;

  /// Conteúdo SVG (ver [AppIcons]) desenhado numa caixa tonal.
  final String? icon;
  final AppStatusTone iconTone;

  /// Miniatura (ou qualquer widget) no lugar do ícone.
  final Widget? leading;

  /// Normalmente um [AppStatusChip].
  final Widget? chip;

  /// Chip embaixo do apoio em vez de ao lado (automático com texto grande ou tela estreita).
  final bool chipBelow;
  final Widget? trailing;
  final bool showArrow;
  final VoidCallback? onTap;

  /// Desabilitada: texto esmaecido e sem toque.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tone = AppToneColors.of(iconTone);
    final Widget? lead =
        leading ??
        (icon == null
            ? null
            : Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tone.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: AppIcon(icon!, size: 20, color: tone.fg),
              ));
    final below =
        chip != null &&
        (chipBelow ||
            MediaQuery.sizeOf(context).width < 360 ||
            MediaQuery.textScalerOf(context).scale(10) > 11.5);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            if (lead != null) ...[lead, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: AppColors.ink,
                    ),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.3,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ),
                  if (below)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: chip,
                    ),
                ],
              ),
            ),
            if (chip != null && !below) ...[const SizedBox(width: 8), chip!],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (showArrow && onTap != null) ...[
              const SizedBox(width: 4),
              const AppIcon(
                AppIcons.chevronDireita,
                size: 18,
                color: AppColors.arrow,
                strokeWidth: 2,
              ),
            ],
          ],
        ),
      ),
    );
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: InkWell(onTap: enabled ? onTap : null, child: row),
    );
  }
}

/// Cartão com linhas separadas por fio.
class AppListCard extends StatelessWidget {
  const AppListCard({super.key, required this.children, this.margin});

  final List<Widget> children;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      margin: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            children[i],
          ],
        ],
      ),
    );
  }
}
