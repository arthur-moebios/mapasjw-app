/// Filtros em pílulas com contagem. Quando não cabem, quebram em linhas
/// (nunca rolam de lado).
///
/// Uso: `AppFilterBar<String>(options: [AppFilterOption('todos', 'Todos', count: 105)], selected: 'todos', onChanged: ...)`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppFilterOption<T> {
  const AppFilterOption(this.value, this.label, {this.count});

  final T value;
  final String label;
  final int? count;
}

class AppFilterBar<T> extends StatelessWidget {
  const AppFilterBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
  });

  final List<AppFilterOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, box) => Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final o in options)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth),
                child: _Pill(
                  label: o.label,
                  count: o.count,
                  selected: o.value == selected,
                  onTap: () => onChanged(o.value),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.borderStrong,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      maxLines: 1,
                      style: TextStyle(
                        color: selected
                            ? Colors.white.withValues(alpha: .8)
                            : AppColors.inkWeak,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
