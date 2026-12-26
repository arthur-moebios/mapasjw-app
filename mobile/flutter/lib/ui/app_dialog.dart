/// Diálogos do app (nunca o AlertDialog cru do Material): botões de largura
/// igual, ação destrutiva em vermelho.
///
/// Uso: `await AppDialog.confirm(context, title: 'Apagar?', message: '...', destructive: true)`;
/// `AppDialog.notice(context, title:, message:)`; `AppDialog.askText(context, title:, label:)`.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'app_buttons.dart';

class AppDialog {
  const AppDialog._();

  /// true = confirmou; false = cancelou ou tocou fora.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    String? message,
    String confirmLabel = 'Confirmar',
    String cancelLabel = 'Cancelar',
    bool destructive = false,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => _Shell(
        title: title,
        message: message,
        actions: [
          AppButton.secondary(
            label: cancelLabel,
            onPressed: () => Navigator.of(ctx).pop(false),
            expand: true,
          ),
          destructive
              ? AppButton.danger(
                  label: confirmLabel,
                  onPressed: () => Navigator.of(ctx).pop(true),
                  expand: true,
                )
              : AppButton.primary(
                  label: confirmLabel,
                  onPressed: () => Navigator.of(ctx).pop(true),
                  expand: true,
                ),
        ],
      ),
    );
    return r ?? false;
  }

  /// Aviso com um só botão.
  static Future<void> notice(
    BuildContext context, {
    required String title,
    String? message,
    String buttonLabel = 'Entendi',
  }) => showDialog<void>(
    context: context,
    builder: (ctx) => _Shell(
      title: title,
      message: message,
      actions: [
        AppButton.primary(
          label: buttonLabel,
          onPressed: () => Navigator.of(ctx).pop(),
          expand: true,
        ),
      ],
    ),
  );

  /// Espera [work] e devolve o resultado. O diálogo só aparece se demorar.
  /// null = cancelou; [instead] = a pessoa preferiu a outra saída.
  static Future<T?> waitFor<T extends Object>(
    BuildContext context,
    Future<T> work, {
    required String title,
    required String insteadLabel,
    required T instead,
    String? message,
    String cancelLabel = 'Cancelar',
    Duration after = const Duration(milliseconds: 600),
  }) async {
    final slow = Completer<T?>();
    final timer = Timer(after, () => slow.complete(null));
    final T? quick;
    try {
      quick = await Future.any([work, slow.future]);
    } finally {
      timer.cancel();
    }
    if (quick != null || !context.mounted) return quick;
    return showDialog<T>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _Waiting<T>(
        work: work,
        title: title,
        message: message,
        cancelLabel: cancelLabel,
        insteadLabel: insteadLabel,
        instead: instead,
      ),
    );
  }

  /// Pede um texto. null = cancelou.
  static Future<String?> askText(
    BuildContext context, {
    required String title,
    String? message,
    String? label,
    String? hint,
    String initial = '',
    String confirmLabel = 'Salvar',
    String cancelLabel = 'Cancelar',
    int maxLines = 1,
    int? maxLength,
    bool allowEmpty = false,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
  }) => showDialog<String>(
    context: context,
    builder: (ctx) => _AskText(
      title: title,
      message: message,
      label: label,
      hint: hint,
      initial: initial,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      maxLines: maxLines,
      maxLength: maxLength,
      allowEmpty: allowEmpty,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
    ),
  );
}

class _Shell extends StatelessWidget {
  const _Shell({
    required this.title,
    required this.actions,
    this.message,
    this.body,
  });

  final String title;
  final String? message;
  final Widget? body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: AppColors.ink,
                ),
              ),
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    message!,
                    style: const TextStyle(
                      fontSize: 14.5,
                      height: 1.4,
                      color: AppColors.inkMid,
                    ),
                  ),
                ),
              if (body != null)
                Padding(padding: const EdgeInsets.only(top: 14), child: body),
              const SizedBox(height: 18),
              if (actions.length == 1)
                actions.first
              else if (MediaQuery.textScalerOf(context).scale(15) > 17.5 ||
                  MediaQuery.sizeOf(context).width < 340)
                // Texto grande ou tela estreita: botões empilhados, o
                // principal em cima, para o rótulo nunca quebrar no meio.
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    actions[1],
                    const SizedBox(height: 10),
                    actions[0],
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: actions[0]),
                    const SizedBox(width: 10),
                    Expanded(child: actions[1]),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Waiting<T extends Object> extends StatefulWidget {
  const _Waiting({
    required this.work,
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.insteadLabel,
    required this.instead,
  });

  final Future<T> work;
  final String title;
  final String? message;
  final String cancelLabel;
  final String insteadLabel;
  final T instead;

  @override
  State<_Waiting<T>> createState() => _WaitingState<T>();
}

class _WaitingState<T extends Object> extends State<_Waiting<T>> {
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.work.then(_close, onError: (Object _) => _close(widget.instead));
  }

  /// Fecha uma vez só: o trabalho pode terminar enquanto o diálogo já sai.
  void _close(T? value) {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) => _closed = _closed || didPop,
    child: _Shell(
      title: widget.title,
      message: widget.message,
      body: const LinearProgressIndicator(),
      actions: [
        AppButton.secondary(
          label: widget.cancelLabel,
          onPressed: () => _close(null),
          expand: true,
        ),
        AppButton.primary(
          label: widget.insteadLabel,
          onPressed: () => _close(widget.instead),
          expand: true,
        ),
      ],
    ),
  );
}

class _AskText extends StatefulWidget {
  const _AskText({
    required this.title,
    required this.message,
    required this.label,
    required this.hint,
    required this.initial,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.maxLines,
    required this.maxLength,
    required this.allowEmpty,
    required this.keyboardType,
    required this.inputFormatters,
  });

  final String title;
  final String? message;
  final String? label;
  final String? hint;
  final String initial;
  final String confirmLabel;
  final String cancelLabel;
  final int maxLines;
  final int? maxLength;
  final bool allowEmpty;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<_AskText> createState() => _AskTextState();
}

class _AskTextState extends State<_AskText> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _Shell(
      title: widget.title,
      message: widget.message,
      body: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _c,
        builder: (context, v, _) => TextField(
          controller: _c,
          autofocus: true,
          minLines: 1,
          maxLines: widget.maxLines,
          maxLength: widget.maxLength,
          keyboardType: widget.keyboardType,
          inputFormatters: widget.inputFormatters,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
          ),
          onSubmitted: (_) => _done(),
        ),
      ),
      actions: [
        AppButton.secondary(
          label: widget.cancelLabel,
          onPressed: () => Navigator.of(context).pop(),
          expand: true,
        ),
        AppButton.primary(
          label: widget.confirmLabel,
          onPressed: _done,
          expand: true,
        ),
      ],
    );
  }

  void _done() {
    final t = _c.text.trim();
    if (t.isEmpty && !widget.allowEmpty) return;
    Navigator.of(context).pop(t);
  }
}
