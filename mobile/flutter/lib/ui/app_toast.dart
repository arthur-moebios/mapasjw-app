/// Aviso rápido (SnackBar flutuante escuro, raio 12).
///
/// Uso: `showAppToast(context, 'Salvo.', tone: AppStatusTone.green, action: AppToastAction('Desfazer', desfazer))`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

class AppToastAction {
  const AppToastAction(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;
}

void showAppToast(
  BuildContext context,
  String text, {
  AppStatusTone? tone,
  AppToastAction? action,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final icon = switch (tone) {
    AppStatusTone.green => (AppIcons.check, const Color(0xFF7FDCA5)),
    AppStatusTone.red => (AppIcons.alerta, const Color(0xFFFF9C94)),
    AppStatusTone.amber => (AppIcons.alerta, const Color(0xFFF3C97A)),
    AppStatusTone.blue => (AppIcons.sino, const Color(0xFF9CC6F2)),
    _ => null,
  };
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: Duration(seconds: action == null ? 4 : 6),
        content: Row(
          children: [
            if (icon != null) ...[
              AppIcon(icon.$1, size: 20, color: icon.$2, strokeWidth: 2.2),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(text)),
          ],
        ),
        action: action == null
            ? null
            : SnackBarAction(label: action.label, onPressed: action.onPressed),
      ),
    );
}
