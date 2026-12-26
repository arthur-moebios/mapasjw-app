/// Linha de escolha com rótulo e valor; o toque abre o seletor (data, local).
///
/// Uso: `AppPickRow(icon: AppIcons.calendario, label: 'De', value: '26 de dezembro de 2026', onTap: ...)`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

class AppPickRow extends StatelessWidget {
  const AppPickRow({
    super.key,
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
