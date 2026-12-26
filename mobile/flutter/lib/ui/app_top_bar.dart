/// Barra de topo: branca, 52 de altura, fio embaixo.
///
/// Uso: `Scaffold(appBar: AppTopBar(title: 'Casa em casa', onBack: ..., bellCount: 2, onBell: ...))`.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'app_chip.dart';
import 'app_icon.dart';

class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    super.key,
    required this.title,
    this.onBack,
    this.showBack = false,
    this.bellCount,
    this.onBell,
    this.actions = const <Widget>[],
  });

  final String title;

  /// Mostra o botão voltar; sem [onBack], volta pela navegação.
  final bool showBack;
  final VoidCallback? onBack;

  /// null = sem sino; 0 = sino sem contador; >0 = com contador.
  final int? bellCount;
  final VoidCallback? onBell;
  final List<Widget> actions;

  static const double height = 52;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final back = showBack || onBack != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: height - 1,
            child: Row(
              children: [
                if (back)
                  IconButton(
                    tooltip: 'Voltar',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: onBack ?? () => Navigator.maybePop(context),
                    icon: const AppIcon(
                      AppIcons.voltar,
                      size: 24,
                      color: AppColors.ink,
                      strokeWidth: 2.2,
                    ),
                  )
                else
                  const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).appBarTheme.titleTextStyle,
                  ),
                ),
                ...actions,
                if (bellCount != null)
                  Semantics(
                    button: true,
                    label: bellCount! > 0
                        ? 'Pendências, $bellCount'
                        : 'Pendências',
                    child: InkResponse(
                      onTap: onBell,
                      radius: 24,
                      child: SizedBox(
                        width: 48,
                        height: 44,
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            const AppIcon(
                              AppIcons.sino,
                              size: 22,
                              color: AppColors.ink,
                            ),
                            if (bellCount! > 0)
                              Positioned(
                                right: 2,
                                top: 1,
                                child: AppCountBadge(bellCount!),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
