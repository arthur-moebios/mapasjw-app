/// Folha de baixo do app: alça, título 18, conteúdo rolável (até 85% da
/// altura), respeita teclado e área segura e fecha arrastando.
///
/// Uso: `showAppSheet<void>(context, title: 'Casa em casa', builder: (ctx) => Column(children: [AppSheetGroup(label: 'Operação', children: [AppSheetItem(label: 'Cartões', selected: true, onTap: ...)])]))`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

Future<T?> showAppSheet<T>(
  BuildContext context, {
  String? title,
  required WidgetBuilder builder,
  bool isDismissible = true,
}) {
  final h = MediaQuery.sizeOf(context).height;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: false,
    isDismissible: isDismissible,
    enableDrag: true,
    backgroundColor: Colors.white,
    showDragHandle: false,
    constraints: BoxConstraints(maxHeight: h * .85),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final mq = MediaQuery.of(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: mq.viewInsets.bottom > 0
                      ? 8
                      : mq.viewPadding.bottom + 8,
                ),
                child: builder(ctx),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Grupo de itens com rótulo em caixa alta.
class AppSheetGroup extends StatelessWidget {
  const AppSheetGroup({super.key, this.label, required this.children});

  final String? label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
            child: Text(
              label!.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: AppColors.inkWeak,
              ),
            ),
          ),
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1)
            const Divider(height: 1, color: AppColors.border),
        ],
      ],
    );
  }
}

/// Item de 52 de altura. Selecionado: verde com ✓.
class AppSheetItem extends StatelessWidget {
  const AppSheetItem({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.arrow = false,
    this.external = false,
    this.destructive = false,
    this.onTap,
  });

  final String label;
  final String? icon;
  final bool selected;

  /// Seta à direita (leva a outra tela).
  final bool arrow;

  /// Ícone de link externo (abre no navegador).
  final bool external;
  final bool destructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? AppColors.danger
        : (selected ? AppColors.primary : AppColors.ink);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  AppIcon(icon!, size: 20, color: color),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
                if (selected)
                  const AppIcon(
                    AppIcons.check,
                    size: 20,
                    color: AppColors.primary,
                    strokeWidth: 2.2,
                  )
                else if (external)
                  const AppIcon(
                    AppIcons.linkExterno,
                    size: 18,
                    color: AppColors.arrow,
                    strokeWidth: 2,
                  )
                else if (arrow)
                  const AppIcon(
                    AppIcons.chevronDireita,
                    size: 18,
                    color: AppColors.arrow,
                    strokeWidth: 2,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
