import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../data/mobile_api.dart';
import '../location/ui/directions.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';
import 'location_point_picker.dart';

/// Dica mostrada junto aos mapas que aceitam marcar pontos.
const String mapPointLongPressHint =
    'Toque e segure no mapa para marcar um ponto';

/// Sentido horário do matiz (0-360) usado pelo marcador padrão do Google Maps.
double mapPointMarkerHue(Color color) {
  final hsv = HSVColor.fromColor(color);
  return hsv.hue;
}

/// Pontos que ficam dentro (ou perto) da área desenhada pelo cartão.
List<MapPoint> mapPointsNear(
  List<MapPoint> points,
  Iterable<LatLng> area, {
  double margin = 0.0015,
}) {
  final coordinates = area.toList(growable: false);
  if (coordinates.isEmpty) return const [];
  var minLat = coordinates.first.latitude;
  var maxLat = minLat;
  var minLng = coordinates.first.longitude;
  var maxLng = minLng;
  for (final c in coordinates) {
    if (c.latitude < minLat) minLat = c.latitude;
    if (c.latitude > maxLat) maxLat = c.latitude;
    if (c.longitude < minLng) minLng = c.longitude;
    if (c.longitude > maxLng) maxLng = c.longitude;
  }
  return points
      .where(
        (p) =>
            p.position.latitude >= minLat - margin &&
            p.position.latitude <= maxLat + margin &&
            p.position.longitude >= minLng - margin &&
            p.position.longitude <= maxLng + margin,
      )
      .toList(growable: false);
}

/// Pega a localização atual e abre o formulário de novo ponto.
Future<void> addMapPointAtCurrentLocation(
  BuildContext context,
  WidgetRef ref,
) async {
  final position = await askMyPosition(context, ref);
  if (position == null || !context.mounted) return;
  await showMapPointFormSheet(context, position: position);
}

/// Formulário para marcar um ponto novo ou editar/remover um existente.
/// Devolve `true` se o ponto foi salvo.
Future<bool> showMapPointFormSheet(
  BuildContext context, {
  required LatLng position,
  MapPoint? existing,
}) async =>
    await showAppSheet<bool>(
      context,
      title: existing == null ? 'Adicionar ponto' : 'Editar ponto',
      builder: (_) => MapPointFormSheet(position: position, existing: existing),
    ) ??
    false;

/// Detalhes de um ponto; quem pode gerenciar vê Editar e Apagar.
Future<void> showMapPointDetailsSheet(BuildContext context, MapPoint point) =>
    showAppSheet<void>(
      context,
      builder: (_) => MapPointDetailsSheet(point: point),
    );

class MapPointDetailsSheet extends ConsumerWidget {
  const MapPointDetailsSheet({required this.point, super.key});

  final MapPoint point;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canManage =
        ref
            .watch(mobileAppControllerProvider)
            .asData
            ?.value
            .canManageMapPoints ??
        false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _TypeDot(color: point.color, icon: point.icon),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  point.title.isNotEmpty ? point.title : point.type,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: point.color.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                point.type,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: HSLColor.fromColor(point.color)
                      .withLightness(.3)
                      .toColor(),
                ),
              ),
            ),
          ),
          if (point.address.isNotEmpty) _Line(AppIcons.pino, point.address),
          if (point.notes.isNotEmpty) _Line(AppIcons.lapis, point.notes),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: DistanceLabel(
              to: point.position,
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ),
          const SizedBox(height: 14),
          AppButton.secondary(
            key: const ValueKey('map-point-directions'),
            label: 'Como chegar',
            icon: AppIcons.comoChegar,
            expand: true,
            onPressed: () => showDirectionsSheet(
              context,
              destination: point.position,
              label: point.title.isNotEmpty ? point.title : point.type,
            ),
          ),
          if (canManage) ...[
            const SizedBox(height: 8),
            AppButton.primary(
              key: const ValueKey('map-point-edit'),
              label: 'Editar ponto',
              icon: AppIcons.lapis,
              expand: true,
              onPressed: () {
                Navigator.pop(context);
                showMapPointFormSheet(
                  context,
                  position: point.position,
                  existing: point,
                );
              },
            ),
            const SizedBox(height: 8),
            AppButton.danger(
              key: const ValueKey('map-point-remove'),
              label: 'Apagar ponto',
              icon: AppIcons.lixeira,
              onPressed: () => _confirmRemove(context, ref, point),
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(icon, size: 18, color: AppColors.inkWeak),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.35,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

Future<bool> _confirmRemove(
  BuildContext context,
  WidgetRef ref,
  MapPoint point,
) async {
  final confirmed = await AppDialog.confirm(
    context,
    title: 'Apagar este ponto?',
    message:
        'O ponto “${point.title.isNotEmpty ? point.title : point.type}” '
        'sairá do mapa para todos. Isso não pode ser desfeito.',
    confirmLabel: 'Apagar',
    destructive: true,
  );
  if (!confirmed || !context.mounted) return false;
  final navigator = Navigator.of(context);
  try {
    await ref
        .read(mobileAppControllerProvider.notifier)
        .deleteMapPoint(point.id);
    navigator.pop();
    if (context.mounted) showAppToast(context, 'Ponto apagado.');
    return true;
  } on Object catch (error) {
    if (context.mounted) {
      showAppToast(
        context,
        MobileApi.messageForError(error),
        tone: AppStatusTone.red,
      );
    }
    return false;
  }
}

class MapPointFormSheet extends ConsumerStatefulWidget {
  const MapPointFormSheet({required this.position, this.existing, super.key});

  final LatLng position;
  final MapPoint? existing;

  @override
  ConsumerState<MapPointFormSheet> createState() => _MapPointFormSheetState();
}

class _MapPointFormSheetState extends ConsumerState<MapPointFormSheet> {
  late final TextEditingController _title;
  late final TextEditingController _address;
  late final TextEditingController _notes;
  late LatLng _position = widget.position;
  int? _typeId;
  bool _saving = false;
  bool _locating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _title = TextEditingController(text: existing?.title ?? '');
    _address = TextEditingController(text: existing?.address ?? '');
    _notes = TextEditingController(text: existing?.notes ?? '');
    _typeId = existing?.typeId;
  }

  @override
  void dispose() {
    _title.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Tipo escolhido; sem escolha, "Não bater" (ou o primeiro da lista).
  int? _effectiveTypeId(List<MapPointType> types) =>
      _typeId ??
      types.where((type) => type.isDoNotVisit).firstOrNull?.id ??
      types.firstOrNull?.id;

  Future<void> _useMyPosition() async {
    setState(() => _locating = true);
    final position = await askMyPosition(context, ref);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (position != null) _position = position;
    });
  }

  Future<void> _pickOnMap() async {
    final picked = await pickLocationWithAddress(
      context,
      initial: _position,
      fallbackCenter: _position,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _position = picked.point;
      if (_address.text.trim().isEmpty && picked.address != null) {
        _address.text = picked.address!;
      }
    });
  }

  Future<void> _save() async {
    final types =
        ref.read(mobileAppControllerProvider).asData?.value.mapPointTypes ??
        const <MapPointType>[];
    final typeId = _effectiveTypeId(types);
    if (typeId == null) {
      setState(() => _error = 'Escolha o tipo do ponto.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final isEdit = widget.existing != null;
    try {
      await ref.read(mobileAppControllerProvider.notifier).saveMapPoint({
        'type_id': typeId,
        'title': _title.text.trim(),
        'address': _address.text.trim(),
        'notes': _notes.text.trim(),
        'latitude': _position.latitude,
        'longitude': _position.longitude,
      }, pointId: widget.existing?.id);
      navigator.pop(true);
      if (mounted) {
        showAppToast(
          context,
          isEdit ? 'Ponto atualizado.' : 'Ponto marcado no mapa.',
          tone: AppStatusTone.green,
        );
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = MobileApi.messageForError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final types =
        ref.watch(mobileAppControllerProvider).asData?.value.mapPointTypes ??
        const <MapPointType>[];
    final existing = widget.existing;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: AppColors.inkWeak,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppIcon(AppIcons.pino, size: 18, color: AppColors.inkWeak),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ponto marcado no mapa',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.inkMid,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  key: const ValueKey('map-point-use-here'),
                  label: existing == null ? 'Minha posição' : 'Mover para cá',
                  icon: AppIcons.localizacao,
                  loading: _locating,
                  onPressed: _saving || _locating ? null : _useMyPosition,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton.secondary(
                  key: const ValueKey('map-point-pick'),
                  label: 'No mapa',
                  icon: AppIcons.mapa,
                  onPressed: _saving ? null : _pickOnMap,
                ),
              ),
            ],
          ),
          label('Tipo de ponto'),
          if (types.isEmpty)
            const Text(
              'Nenhum tipo de ponto disponível.',
              style: TextStyle(color: AppColors.inkMid),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final type in types)
                  _TypeChoice(
                    key: ValueKey('map-point-type-${type.id}'),
                    type: type,
                    selected: _effectiveTypeId(types) == type.id,
                    onTap: _saving
                        ? null
                        : () => setState(() => _typeId = type.id),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('map-point-title'),
            scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 72),
            controller: _title,
            enabled: !_saving,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 191,
            decoration: const InputDecoration(
              labelText: 'Título (opcional)',
              hintText: 'Ex.: Casa do portão azul',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('map-point-address'),
            scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 72),
            controller: _address,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            maxLength: 191,
            decoration: const InputDecoration(
              labelText: 'Endereço (opcional)',
              hintText: 'Rua e número',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('map-point-notes'),
            scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 72),
            controller: _notes,
            enabled: !_saving,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 4,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Observação (opcional)',
              hintText: 'Algo que os outros precisam saber',
              counterText: '',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                key: const ValueKey('map-point-error'),
                style: const TextStyle(color: AppColors.danger, fontSize: 14),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  label: 'Cancelar',
                  onPressed: _saving ? null : () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton.primary(
                  key: const ValueKey('map-point-save'),
                  label: 'Salvar',
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
            ],
          ),
          if (existing != null) ...[
            const SizedBox(height: 4),
            AppButton.danger(
              key: const ValueKey('map-point-form-remove'),
              label: 'Apagar ponto',
              icon: AppIcons.lixeira,
              onPressed: _saving
                  ? null
                  : () => _confirmRemove(context, ref, existing),
            ),
          ],
        ],
      ),
    );
  }
}

class _TypeChoice extends StatelessWidget {
  const _TypeChoice({
    required this.type,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final MapPointType type;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected
                  ? type.color.withValues(alpha: .16)
                  : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? type.color : AppColors.borderStrong,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (type.icon != null)
                  Text(type.icon!)
                else
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: type.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 7),
                Text(
                  type.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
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

class _TypeDot extends StatelessWidget {
  const _TypeDot({required this.color, this.icon});

  final Color color;
  final String? icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(12),
    ),
    alignment: Alignment.center,
    child: icon != null
        ? Text(icon!, style: const TextStyle(fontSize: 18))
        : AppIcon(AppIcons.pino, size: 20, color: color),
  );
}
