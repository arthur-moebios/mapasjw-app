import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../location/distance.dart';
import '../location/my_location.dart';
import '../location/ui/directions.dart';
import '../models/field_locations.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';
import 'location_point_picker.dart';
import 'native_state_message.dart';

/// Locais de campo (pontos de encontro), com desativados em destaque.
class FieldLocationsScreen extends ConsumerStatefulWidget {
  const FieldLocationsScreen({super.key});

  @override
  ConsumerState<FieldLocationsScreen> createState() =>
      _FieldLocationsScreenState();
}

class _FieldLocationsScreenState extends ConsumerState<FieldLocationsScreen> {
  Future<FieldLocationsPage>? _future;
  FieldLocationsPage? _last;
  int? _congregationId;

  @override
  void initState() {
    super.initState();
    _startFor(
      ref.read(mobileAppControllerProvider).value?.selectedCongregationId,
    );
  }

  void _startFor(int? congregationId) {
    _congregationId = congregationId;
    _future = congregationId == null ? null : _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int?>(
      mobileAppControllerProvider.select(
        (value) => value.value?.selectedCongregationId,
      ),
      (previous, next) {
        if (next != _congregationId) setState(() => _startFor(next));
      },
    );
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final congregationId = app.selectedCongregationId;
    // Quem não pode editar não vê a ação (permissão do cadastro e do servidor).
    final canEdit = app.canManageFieldLocations || (_last?.canManage ?? false);

    return AppPage(
      title: 'Locais de campo',
      actions: [
        if (canEdit)
          IconButton(
            key: const ValueKey('local-novo'),
            tooltip: 'Novo local',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: () => _edit(null),
            icon: const AppIcon(AppIcons.mais, size: 24, strokeWidth: 2.2),
          ),
      ],
      body: congregationId == null
          ? const AppEmpty(
              icon: AppIcons.pessoas,
              message: 'Selecione uma congregação para consultar os locais.',
            )
          : FutureBuilder<FieldLocationsPage>(
              future: _future,
              builder: (context, snapshot) {
                final page = snapshot.hasData ? snapshot.data : _last;
                if (page == null) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: AppSkeleton.list(count: 5),
                    );
                  }
                  return AppErrorState(
                    message: loadErrorText(snapshot.error),
                    onRetry: _reload,
                  );
                }
                return RefreshIndicator(
                  onRefresh: _reload,
                  child: page.locations.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 80),
                            AppEmpty(
                              icon: AppIcons.pino,
                              message: 'Nenhum local cadastrado. Os pontos de encontro do campo aparecem aqui.',
                            ),
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                          children: [
                            AppListCard(
                              children: [
                                for (final location in page.locations)
                                  _LocationRow(
                                    key: ValueKey('local-${location.id}'),
                                    location: location,
                                    canManage: canEdit,
                                    onEdit: () => _edit(location),
                                  ),
                              ],
                            ),
                          ],
                        ),
                );
              },
            ),
    );
  }

  Future<FieldLocationsPage> _load() async {
    final page = await ref
        .read(mobileAppControllerProvider.notifier)
        .loadFieldLocations();
    if (mounted) setState(() => _last = page);
    return page;
  }

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
    try {
      await _future;
    } catch (_) {
      // O erro já aparece na tela, com "Tentar de novo".
    }
  }

  Future<void> _edit(FieldLocation? location) async {
    final data = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocationFormPage(location: location),
      ),
    );
    if (data == null || !mounted) return;
    final controller = ref.read(mobileAppControllerProvider.notifier);
    final now = DateTime.now();
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    try {
      if (location == null) {
        await controller.createFieldLocation(data, month: month);
      } else {
        await controller.updateFieldLocation(location.id, data, month: month);
      }
      if (mounted) {
        showAppToast(context, 'Local salvo.', tone: AppStatusTone.green);
      }
      await _reload();
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        error is StateError
            ? error.message.toString()
            : MobileApi.messageForError(error),
        tone: AppStatusTone.red,
      );
    }
  }
}

class _LocationRow extends ConsumerWidget {
  const _LocationRow({
    required this.location,
    required this.canManage,
    required this.onEdit,
    super.key,
  });

  final FieldLocation location;
  final bool canManage;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = location.active;
    final me = ref.watch(myLocationProvider).position;
    final point = location.hasPoint
        ? LatLng(location.lat!, location.lng!)
        : null;
    final support = [
      if (location.address.isNotEmpty) location.address,
      if (location.reference.isNotEmpty) 'Ref.: ${location.reference}',
      if (me != null && point != null)
        'a ${formatDistance(distanceBetween(me, point))}',
    ].join(' · ');
    return Opacity(
      opacity: active ? 1 : .65,
      child: AppListRow(
        title: location.name,
        subtitle: support.isEmpty ? null : support,
        icon: location.online ? AppIcons.pessoas : AppIcons.pino,
        iconTone: active ? AppStatusTone.brand : AppStatusTone.gray,
        chip: !active
            ? const AppStatusChip('Desativado', AppStatusTone.red)
            : location.online
            ? const AppStatusChip('Online', AppStatusTone.blue)
            : null,
        chipBelow: true,
        trailing: point == null
            ? null
            : IconButton(
                tooltip: 'Como chegar',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: () => showDirectionsSheet(
                  context,
                  destination: point,
                  label: location.name,
                ),
                icon: const AppIcon(
                  AppIcons.comoChegar,
                  size: 22,
                  color: AppColors.primary,
                ),
              ),
        showArrow: false,
        onTap: () => _actions(context, point),
      ),
    );
  }

  Future<void> _actions(BuildContext context, LatLng? point) =>
      showAppSheet<void>(
        context,
        title: location.name,
        builder: (ctx) => AppSheetGroup(
          children: [
            if (point != null)
              AppSheetItem(
                label: 'Como chegar',
                icon: AppIcons.comoChegar,
                onTap: () {
                  Navigator.pop(ctx);
                  showDirectionsSheet(
                    context,
                    destination: point,
                    label: location.name,
                  );
                },
              ),
            if (location.mapsUrl.isNotEmpty)
              AppSheetItem(
                label: 'Abrir o link do mapa',
                icon: AppIcons.linkExterno,
                external: true,
                onTap: () {
                  Navigator.pop(ctx);
                  final uri = Uri.tryParse(location.mapsUrl);
                  if (uri != null) {
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
            if (canManage)
              AppSheetItem(
                label: 'Editar local',
                icon: AppIcons.lapis,
                onTap: () {
                  Navigator.pop(ctx);
                  onEdit();
                },
              ),
            if (point == null && location.mapsUrl.isEmpty && !canManage)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Este local não tem ponto no mapa.',
                  style: TextStyle(color: AppColors.inkMid),
                ),
              ),
          ],
        ),
      );
}

/// Criar e editar um local em tela própria, com ponto no mapa, endereço
/// sugerido pelo servidor e leitura do link do Google Maps.
class _LocationFormPage extends ConsumerStatefulWidget {
  const _LocationFormPage({this.location});

  final FieldLocation? location;

  @override
  ConsumerState<_LocationFormPage> createState() => _LocationFormPageState();
}

class _LocationFormPageState extends ConsumerState<_LocationFormPage> {
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _reference;
  late final TextEditingController _maps;
  late bool _active;
  late bool _online;
  LatLng? _point;
  String? _suggested;
  String? _nameError;
  String? _linkMessage;
  bool _readingLink = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final location = widget.location;
    _name = TextEditingController(text: location?.name ?? '');
    _address = TextEditingController(text: location?.address ?? '');
    _reference = TextEditingController(text: location?.reference ?? '');
    _maps = TextEditingController(text: location?.mapsUrl ?? '');
    _active = location?.active ?? true;
    _online = location?.online ?? false;
    if (location != null && location.hasPoint) {
      _point = LatLng(location.lat!, location.lng!);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _reference.dispose();
    _maps.dispose();
    super.dispose();
  }

  Future<void> _suggest(LatLng point) async {
    try {
      final json = await ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.getJson(
              '/mobile/field-locations/address',
              token: token,
              congregationId: cong,
              query: {'lat': point.latitude, 'lng': point.longitude},
            ),
          );
      final value = json['address'];
      if (mounted) {
        setState(
          () => _suggested = value is String && value.trim().isNotEmpty
              ? value.trim()
              : null,
        );
      }
    } on Object {
      if (mounted) setState(() => _suggested = null);
    }
  }

  void _setPoint(LatLng point, {String? address}) {
    setState(() {
      _point = point;
      _suggested = address;
    });
    if (address == null) unawaited(_suggest(point));
  }

  Future<void> _readLink() async {
    final link = _maps.text.trim();
    if (link.isEmpty) return;
    setState(() {
      _readingLink = true;
      _linkMessage = null;
    });
    try {
      final json = await ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.sendJson(
              'POST',
              '/mobile/field-locations/resolve-link',
              token: token,
              congregationId: cong,
              body: {'link': link},
            ),
          );
      final lat = (json['lat'] as num?)?.toDouble();
      final lng = (json['lng'] as num?)?.toDouble();
      if (!mounted) return;
      if (lat == null || lng == null) {
        setState(() {
          _readingLink = false;
          _linkMessage = 'Não consegui ler a posição desse link.';
        });
        return;
      }
      setState(() {
        _readingLink = false;
        _linkMessage = 'Posição lida do link.';
      });
      _setPoint(LatLng(lat, lng));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _readingLink = false;
        _linkMessage = MobileApi.messageForError(error);
      });
    }
  }

  Future<void> _pickOnMap() async {
    final picked = await pickLocationWithAddress(
      context,
      initial: _point,
      fallbackCenter:
          ref.read(myLocationProvider).position ?? const LatLng(-22.45, -43.1),
    );
    if (picked == null || !mounted) return;
    _setPoint(picked.point, address: picked.address);
  }

  Future<void> _useMyPosition() async {
    setState(() => _locating = true);
    final position = await askMyPosition(context, ref);
    if (!mounted) return;
    setState(() => _locating = false);
    if (position != null) _setPoint(position);
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Informe o nome do local.');
      return;
    }
    final point = _point;
    Navigator.pop(context, <String, Object?>{
      'name': _name.text.trim(),
      'address': _address.text.trim(),
      'reference': _reference.text.trim(),
      'maps_url': _maps.text.trim(),
      'lat': ?point?.latitude,
      'lng': ?point?.longitude,
      'virtual': _online,
      if (widget.location != null) 'active': _active,
    });
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.location != null;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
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
    return AppPage(
      title: editing ? 'Editar local' : 'Novo local',
      footer: AppButton.primary(
        key: const ValueKey('local-salvar'),
        label: 'Salvar local',
        expand: true,
        onPressed: _save,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          label('Local'),
          TextField(
            key: const ValueKey('local-nome'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Nome',
              errorText: _nameError,
            ),
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _address,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Endereço'),
          ),
          if (_suggested != null && _suggested != _address.text.trim())
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sugestão: $_suggested',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.inkMid,
                      ),
                    ),
                  ),
                  AppButton.quiet(
                    key: const ValueKey('local-usar-sugestao'),
                    label: 'Usar',
                    onPressed: () =>
                        setState(() => _address.text = _suggested!),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _reference,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Referência'),
          ),
          label('Ponto no mapa'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AppIcon(
                      AppIcons.pino,
                      size: 20,
                      color: _point == null
                          ? AppColors.inkWeak
                          : AppColors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _point == null
                            ? 'Sem ponto no mapa ainda.'
                            : 'Ponto marcado no mapa',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        key: const ValueKey('local-no-mapa'),
                        label: 'No mapa',
                        icon: AppIcons.mapa,
                        onPressed: _pickOnMap,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppButton.secondary(
                        key: const ValueKey('usar-minha-posicao'),
                        label: 'Estou aqui',
                        icon: AppIcons.localizacao,
                        loading: _locating,
                        onPressed: _locating ? null : _useMyPosition,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('local-link'),
            controller: _maps,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Link do Google Maps',
              hintText: 'Cole o link de compartilhar',
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  _linkMessage ?? '',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.inkMid,
                  ),
                ),
              ),
              AppButton.quiet(
                key: const ValueKey('local-ler-link'),
                label: 'Ler a posição do link',
                loading: _readingLink,
                onPressed: _readingLink ? null : _readLink,
              ),
            ],
          ),
          label('Opções'),
          AppListCard(
            children: [
              _SwitchRow(
                label: 'Reunião online',
                detail: 'Sem ponto no mapa (Zoom, Meet…)',
                value: _online,
                onChanged: (v) => setState(() => _online = v),
              ),
              if (editing)
                _SwitchRow(
                  label: 'Local ativo',
                  detail: 'Desativados não aparecem nas saídas',
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.detail,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.inkMid,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              activeTrackColor: AppColors.primary,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    ),
  );
}
