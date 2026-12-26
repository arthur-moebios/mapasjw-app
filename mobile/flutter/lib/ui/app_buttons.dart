/// Botões do app (altura 48, raio 12, texto w700). O botão nunca muda de
/// largura ao carregar: o texto continua ocupando o espaço, só some.
///
/// Uso: `AppButton.primary(label: 'Salvar', onPressed: salvar, loading: salvando, icon: AppIcons.check)`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

enum _Kind { primary, secondary, danger, quiet }

class AppButton extends StatelessWidget {
  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : _kind = _Kind.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : _kind = _Kind.secondary;

  const AppButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : _kind = _Kind.danger;

  const AppButton.quiet({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : _kind = _Kind.quiet;

  final String label;
  final VoidCallback? onPressed;

  /// Conteúdo SVG (ver [AppIcons]).
  final String? icon;
  final bool loading;

  /// Ocupa toda a largura disponível.
  final bool expand;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (_kind) {
      _Kind.primary => (Colors.white, AppColors.primary),
      _Kind.danger => (Colors.white, AppColors.danger),
      _Kind.secondary => (AppColors.ink, Colors.white),
      _Kind.quiet => (AppColors.primary, Colors.transparent),
    };
    final content = Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: loading ? 0 : 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                AppIcon(icon!, size: 18, color: null),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (loading)
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
          ),
      ],
    );
    final enabled = onPressed != null && !loading;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final text = (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
        .copyWith(fontSize: 15, fontWeight: FontWeight.w700);
    const min = Size(64, 48);
    final press = enabled ? onPressed : null;
    final Widget button = switch (_kind) {
      _Kind.primary || _Kind.danger => FilledButton(
        onPressed: press,
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: loading ? bg : null,
          disabledForegroundColor: loading ? fg : null,
          minimumSize: min,
          textStyle: text,
          shape: shape,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        ),
        child: content,
      ),
      _Kind.secondary => OutlinedButton(
        onPressed: press,
        style: OutlinedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledForegroundColor: loading ? fg : null,
          minimumSize: min,
          textStyle: text,
          shape: shape,
          side: const BorderSide(color: AppColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        ),
        child: content,
      ),
      _Kind.quiet => TextButton(
        onPressed: press,
        style: TextButton.styleFrom(
          foregroundColor: fg,
          disabledForegroundColor: loading ? fg : null,
          minimumSize: min,
          textStyle: text,
          shape: shape,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
        child: content,
      ),
    };
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
