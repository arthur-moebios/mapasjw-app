import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../models/mobile_models.dart';
import '../services/field_schedule_share_service.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'field_dates.dart';

/// Exportar a programação de campo: período, dias, título, prévia da imagem e
/// envio (imagem ou PDF) pelo compartilhamento do aparelho.
///
/// [now] só existe para os testes (relógio injetável).
class FieldScheduleExportScreen extends ConsumerStatefulWidget {
  const FieldScheduleExportScreen({this.now, super.key});

  final DateTime Function()? now;

  @override
  ConsumerState<FieldScheduleExportScreen> createState() =>
      _FieldScheduleExportScreenState();
}

class _FieldScheduleExportScreenState
    extends ConsumerState<FieldScheduleExportScreen> {
  static const _previewDelay = Duration(milliseconds: 700);

  final _titleController = TextEditingController();
  Timer? _previewTimer;
  late DateTime _from;
  late DateTime _through;

  List<FieldScheduleExportDay>? _days;
  final Set<String> _selected = {};
  bool _loadingDays = false;
  Object? _daysError;
  int _daysRequest = 0;

  Uint8List? _previewBytes;
  String? _previewSignature;
  bool _loadingPreview = false;
  bool _previewFailed = false;
  int _previewRequest = 0;

  /// Formato que está sendo enviado ('image' ou 'pdf'); null quando nenhum.
  String? _sharing;
  int? _observedCongregationId;

  @override
  void initState() {
    super.initState();
    final today = widget.now?.call() ?? DateTime.now();
    var daysUntilSunday = DateTime.sunday - today.weekday;
    if (daysUntilSunday <= 0) daysUntilSunday += 7;
    _from = DateTime(today.year, today.month, today.day + daysUntilSunday);
    _through = DateTime(_from.year, _from.month, _from.day + 6);
    _observedCongregationId = ref
        .read(mobileAppControllerProvider)
        .value
        ?.selectedCongregationId;
    scheduleMicrotask(() {
      if (mounted && _hasCongregation) unawaited(_loadDays());
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _titleController.dispose();
    super.dispose();
  }

  bool get _hasCongregation {
    final app = ref.read(mobileAppControllerProvider).value;
    return app != null &&
        !(app.isSuperAdmin && app.selectedCongregationId == null);
  }

  List<String> get _orderedSelected => [
    for (final day in _days ?? const <FieldScheduleExportDay>[])
      if (_selected.contains(day.dateKey)) day.dateKey,
  ];

  String get _title => _titleController.text.trim();

  /// Identifica o que a prévia mostra; se mudou, os bytes não valem mais.
  String get _signature =>
      '${fieldDateKey(_from)}|${fieldDateKey(_through)}|${_orderedSelected.join(',')}|$_title';

  bool get _previewIsCurrent =>
      _previewBytes != null && _previewSignature == _signature;

  // ---------------------------------------------------------------- Carregar

  Future<void> _loadDays() async {
    final request = ++_daysRequest;
    _previewTimer?.cancel();
    _previewRequest++;
    setState(() {
      _loadingDays = true;
      _daysError = null;
      _days = null;
      _selected.clear();
      _previewBytes = null;
      _previewSignature = null;
      _loadingPreview = false;
      _previewFailed = false;
    });
    try {
      final days = await ref
          .read(mobileAppControllerProvider.notifier)
          .fieldScheduleExportDays(
            from: fieldDateKey(_from),
            through: fieldDateKey(_through),
          );
      if (!mounted || request != _daysRequest) return;
      setState(() {
        _days = days;
        _selected.addAll(days.map((day) => day.dateKey));
        _loadingDays = false;
      });
      if (days.isNotEmpty) unawaited(_loadPreview());
    } on Object catch (error) {
      if (!mounted || request != _daysRequest) return;
      setState(() {
        _daysError = error;
        _loadingDays = false;
      });
    }
  }

  /// Pede a prévia depois de um instante sem mudança (dias ou título).
  void _schedulePreview() {
    _previewTimer?.cancel();
    _previewRequest++;
    if (_selected.isEmpty) {
      setState(() {
        _loadingPreview = false;
        _previewFailed = false;
      });
      return;
    }
    setState(() => _loadingPreview = true);
    _previewTimer = Timer(_previewDelay, () {
      if (mounted) unawaited(_loadPreview());
    });
  }

  Future<void> _loadPreview() async {
    if (_selected.isEmpty) return;
    final request = ++_previewRequest;
    final signature = _signature;
    setState(() {
      _loadingPreview = true;
      _previewFailed = false;
    });
    try {
      final bytes = await _export('image');
      if (!mounted || request != _previewRequest) return;
      setState(() {
        _previewBytes = bytes;
        _previewSignature = signature;
        _loadingPreview = false;
      });
    } on Object {
      if (!mounted || request != _previewRequest) return;
      // A imagem anterior mostra outros dias: some em vez de enganar.
      setState(() {
        _previewBytes = null;
        _previewSignature = null;
        _loadingPreview = false;
        _previewFailed = true;
      });
    }
  }

  Future<Uint8List> _export(String format) => ref
      .read(mobileAppControllerProvider.notifier)
      .exportFieldSchedule(
        from: fieldDateKey(_from),
        through: fieldDateKey(_through),
        days: _orderedSelected,
        title: _title,
        format: format,
      );

  // ----------------------------------------------------------------- Período

  Future<void> _pickFrom() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(_from.year - 10),
      lastDate: DateTime(_from.year + 10, 12, 31),
    );
    if (picked == null || !mounted) return;
    final span = DateTime.utc(
      _through.year,
      _through.month,
      _through.day,
    ).difference(DateTime.utc(_from.year, _from.month, _from.day)).inDays;
    setState(() {
      _from = picked;
      // Passou do fim: o período anda junto, com a mesma quantidade de dias.
      if (_through.isBefore(_from)) {
        _through = DateTime(picked.year, picked.month, picked.day + span);
      }
    });
    unawaited(_loadDays());
  }

  Future<void> _pickThrough() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _through,
      firstDate: _from,
      lastDate: DateTime(_from.year + 10, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _through = picked);
    unawaited(_loadDays());
  }

  void _toggle(String key) {
    setState(() {
      if (!_selected.remove(key)) _selected.add(key);
    });
    _schedulePreview();
  }

  void _setAll(bool on) {
    setState(() {
      _selected.clear();
      if (on) _selected.addAll((_days ?? const []).map((d) => d.dateKey));
    });
    _schedulePreview();
  }

  // ------------------------------------------------------------------ Enviar

  Future<void> _share(String format) async {
    if (_sharing != null || _selected.isEmpty) return;
    setState(() => _sharing = format);
    final pdf = format == 'pdf';
    final period = '${fieldDateKey(_from)}-a-${fieldDateKey(_through)}';
    final title =
        'Programação de campo · ${fieldLongDate(_from)} a ${fieldLongDate(_through)}';
    try {
      final bytes = !pdf && _previewIsCurrent
          ? _previewBytes!
          : await _export(format);
      if (!mounted) return;
      await FieldScheduleShareService.shareFile(
        bytes: bytes,
        fileName: 'programacao-campo-$period.${pdf ? 'pdf' : 'png'}',
        mimeType: pdf ? 'application/pdf' : 'image/png',
        title: title,
      );
    } on PlatformException catch (error) {
      if (mounted) {
        _message(
          error.message == null
              ? 'O celular não conseguiu abrir o compartilhamento do arquivo.'
              : 'O celular não conseguiu compartilhar: ${error.message}',
        );
      }
    } on Object catch (error) {
      if (mounted) {
        _message(
          error is StateError
              ? error.message.toString()
              : error is MissingPluginException
              ? 'O compartilhamento não está disponível nesta instalação. Atualize o aplicativo.'
              : MobileApi.messageForError(error),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = null);
    }
  }

  void _message(String text) =>
      showAppToast(context, text, tone: AppStatusTone.red);

  // ------------------------------------------------------------------- Tela

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    if (_observedCongregationId != app.selectedCongregationId) {
      _observedCongregationId = app.selectedCongregationId;
      if (app.selectedCongregationId != null) {
        scheduleMicrotask(() {
          if (mounted) unawaited(_loadDays());
        });
      }
    }

    if (app.isSuperAdmin && app.selectedCongregationId == null) {
      return const AppPage(
        title: 'Exportar programação',
        body: AppEmpty(
          icon: AppIcons.pessoas,
          message: 'Selecione a congregação para exportar a programação.',
        ),
      );
    }

    final days = _days;
    final hasDays = days != null && days.isNotEmpty;
    return AppPage(
      title: 'Exportar programação',
      body: RefreshIndicator(
        onRefresh: _loadDays,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            const _Overline('Período'),
            const SizedBox(height: 8),
            AppPickRow(
              icon: AppIcons.calendario,
              label: 'De',
              value: fieldLongDate(_from),
              onTap: _pickFrom,
            ),
            const SizedBox(height: 8),
            AppPickRow(
              icon: AppIcons.calendario,
              label: 'Até',
              value: fieldLongDate(_through),
              onTap: _pickThrough,
            ),
            const SizedBox(height: 22),
            if (_loadingDays)
              const AppSkeleton.cards(count: 2)
            else if (_daysError != null)
              AppErrorState(
                message: _daysError is StateError
                    ? (_daysError as StateError).message.toString()
                    : MobileApi.messageForError(_daysError!),
                onRetry: _loadDays,
              )
            else if (days != null && days.isEmpty)
              const AppEmpty(
                icon: AppIcons.calendario,
                message: 'Nenhuma saída de campo neste período.',
                compact: true,
              )
            else if (hasDays)
              ..._content(days),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(List<FieldScheduleExportDay> days) {
    final canShare = _selected.isNotEmpty && _sharing == null;
    return [
      const _Overline('Dias na programação'),
      Wrap(
        children: [
          AppButton.quiet(
            label: 'Marcar todos',
            onPressed: () => _setAll(true),
          ),
          AppButton.quiet(label: 'Desmarcar', onPressed: () => _setAll(false)),
        ],
      ),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final day in days)
              _DayCheckRow(
                title: fieldDayTitle(day.date),
                subtitle: [
                  day.outingsCount == 1
                      ? '1 saída'
                      : '${day.outingsCount} saídas',
                  if (day.times.isNotEmpty) day.times.join(', '),
                ].join(' · '),
                checked: _selected.contains(day.dateKey),
                onTap: () => _toggle(day.dateKey),
              ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      const _Overline('Título da programação'),
      const SizedBox(height: 8),
      TextField(
        controller: _titleController,
        maxLength: 120,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => _schedulePreview(),
        decoration: const InputDecoration(
          hintText: 'Arranjo para o serviço de campo',
          counterText: '',
        ),
      ),
      const SizedBox(height: 22),
      const _Overline('Prévia'),
      const SizedBox(height: 8),
      _preview(),
      const SizedBox(height: 22),
      AppButton.primary(
        label: 'Compartilhar imagem',
        expand: true,
        loading: _sharing == 'image',
        onPressed: canShare ? () => _share('image') : null,
      ),
      const SizedBox(height: 10),
      AppButton.secondary(
        label: 'Compartilhar PDF',
        expand: true,
        loading: _sharing == 'pdf',
        onPressed: canShare ? () => _share('pdf') : null,
      ),
    ];
  }

  Widget _preview() {
    final bytes = _selected.isEmpty ? null : _previewBytes;
    return AppCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loadingPreview)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: AppColors.primary,
                backgroundColor: AppColors.primarySoft,
              ),
            ),
          if (bytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                bytes,
                key: const ValueKey('previa-imagem'),
                semanticLabel: 'Prévia da programação',
                fit: BoxFit.fitWidth,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const _PreviewNote('Não foi possível mostrar a prévia.'),
              ),
            )
          else if (_selected.isEmpty)
            const _PreviewNote('Marque ao menos um dia para ver a prévia.')
          else if (!_previewFailed)
            const SizedBox(height: 120),
          if (_previewFailed)
            const _PreviewNote(
              'Não foi possível montar a prévia. Você ainda pode compartilhar.',
            ),
        ],
      ),
    );
  }
}

class _PreviewNote extends StatelessWidget {
  const _PreviewNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
    ),
  );
}

/// Rótulo de grupo de informação (11 w700 caixa alta).
class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
      color: AppColors.inkWeak,
    ),
  );
}

/// Dia da exportação com caixa de marcar.
class _DayCheckRow extends StatelessWidget {
  const _DayCheckRow({
    required this.title,
    required this.subtitle,
    required this.checked,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      checked: checked,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: checked ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: checked
                          ? AppColors.primary
                          : AppColors.borderStrong,
                      width: 1.5,
                    ),
                  ),
                  child: checked
                      ? const AppIcon(
                          AppIcons.check,
                          size: 16,
                          color: Colors.white,
                          strokeWidth: 2.6,
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
