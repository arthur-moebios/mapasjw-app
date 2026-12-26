/// Título de seção (H1 21 w800), com chevron que abre a folha de seções.
///
/// Uso: `SectionTitle('Cartões de rua', onTap: abrirFolha, subtitle: '110 cartões', trailing: ...)`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.onTap,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 8),
  });

  final String title;

  /// Com [onTap] aparece o chevron e o título inteiro vira alvo de toque.
  final VoidCallback? onTap;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: AppColors.ink,
            ),
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 6),
          const AppIcon(
            AppIcons.chevronBaixo,
            size: 20,
            color: AppColors.primary,
            strokeWidth: 2.2,
          ),
        ],
      ],
    );
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onTap != null)
                  Semantics(
                    button: true,
                    label: '$title, trocar de seção',
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onTap,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: heading,
                        ),
                      ),
                    ),
                  )
                else
                  heading,
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.inkMid,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}
