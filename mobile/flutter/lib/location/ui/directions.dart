/// "Como chegar": abre o destino no app de mapas que a pessoa preferir.
///
/// Uso: `showDirectionsSheet(context, destination: ponto, label: 'Rua das Flores, 120')`
/// e `DistanceLabel(to: ponto)` ("a 350 m de você").
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/pending_route_store.dart';
import '../../state/mobile_app_controller.dart';
import '../../ui/ui.dart';
import '../distance.dart';
import '../my_location.dart';
import 'location_help.dart';

enum DirectionsApp { google, waze, apple }

enum DirectionsMode { drive, walk }

/// Só para testes: faz de conta que é (ou não) um iPhone.
bool? debugDirectionsIOS;

/// Só para testes: no lugar de abrir o link de verdade.
Future<bool> Function(Uri uri)? debugDirectionsLauncher;

const String _appKey = 'directions_app';
const String _modeKey = 'directions_mode';

String _coords(LatLng p) =>
    '${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';

/// Link https do destino: abre o app se estiver instalado, senão o site.
Uri directionsUri(
  DirectionsApp app,
  LatLng destination, {
  DirectionsMode mode = DirectionsMode.drive,
}) {
  final to = _coords(destination);
  return switch (app) {
    DirectionsApp.google => Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$to'
      '&travelmode=${mode == DirectionsMode.walk ? 'walking' : 'driving'}',
    ),
    DirectionsApp.waze => Uri.parse('https://waze.com/ul?ll=$to&navigate=yes'),
    DirectionsApp.apple => Uri.parse(
      'https://maps.apple.com/?daddr=$to'
      '&dirflg=${mode == DirectionsMode.walk ? 'w' : 'd'}',
    ),
  };
}

String _appName(DirectionsApp app) => switch (app) {
  DirectionsApp.google => 'Google Maps',
  DirectionsApp.waze => 'Waze',
  DirectionsApp.apple => 'Mapas da Apple',
};

bool get _isIOS => debugDirectionsIOS ?? Platform.isIOS;

/// Folha com Google Maps, Waze e (no iPhone) Mapas da Apple.
Future<void> showDirectionsSheet(
  BuildContext context, {
  required LatLng destination,
  String? label,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final store = container.read(routeStoreProvider);
  DirectionsApp? lastApp;
  var mode = DirectionsMode.drive;
  try {
    final savedApp = await store.cacheGet(_appKey);
    lastApp = DirectionsApp.values.where((a) => a.name == savedApp).firstOrNull;
    mode = (await store.cacheGet(_modeKey)) == 'walk'
        ? DirectionsMode.walk
        : DirectionsMode.drive;
  } on Object {
    // Sem preferência guardada.
  }
  if (!context.mounted) return;

  final apps = [
    DirectionsApp.google,
    DirectionsApp.waze,
    if (_isIOS) DirectionsApp.apple,
  ];
  if (lastApp != null && apps.remove(lastApp)) apps.insert(0, lastApp);

  await showAppSheet<void>(
    context,
    title: 'Como chegar',
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setState) => Column(
        key: const ValueKey('como-chegar'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null && label.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.3,
                  color: AppColors.inkMid,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: _ModePill(
                    key: const ValueKey('como-chegar-carro'),
                    label: 'De carro',
                    selected: mode == DirectionsMode.drive,
                    onTap: () {
                      setState(() => mode = DirectionsMode.drive);
                      unawaited(_save(store, _modeKey, 'drive'));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ModePill(
                    key: const ValueKey('como-chegar-a-pe'),
                    label: 'A pé',
                    selected: mode == DirectionsMode.walk,
                    onTap: () {
                      setState(() => mode = DirectionsMode.walk);
                      unawaited(_save(store, _modeKey, 'walk'));
                    },
                  ),
                ),
              ],
            ),
          ),
          AppSheetGroup(
            children: [
              for (final app in apps)
                AppSheetItem(
                  key: ValueKey('como-chegar-${app.name}'),
                  label: _appName(app),
                  icon: AppIcons.comoChegar,
                  external: true,
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    unawaited(_save(store, _appKey, app.name));
                    final uri = directionsUri(app, destination, mode: mode);
                    final launch =
                        debugDirectionsLauncher ??
                        (Uri u) =>
                            launchUrl(u, mode: LaunchMode.externalApplication);
                    final opened = await launch(uri);
                    if (!opened && context.mounted) {
                      showAppToast(
                        context,
                        'Não foi possível abrir o ${_appName(app)}.',
                        tone: AppStatusTone.red,
                      );
                    }
                  },
                ),
            ],
          ),
          AppSheetGroup(
            label: 'Copiar',
            children: [
              if (label != null && label.trim().isNotEmpty)
                AppSheetItem(
                  key: const ValueKey('como-chegar-copiar-endereco'),
                  label: 'Copiar endereço',
                  onTap: () => _copy(sheetContext, label.trim()),
                ),
              AppSheetItem(
                key: const ValueKey('como-chegar-copiar-coordenadas'),
                label: 'Copiar coordenadas',
                onTap: () => _copy(sheetContext, _coords(destination)),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _save(RouteStore store, String key, String value) async {
  try {
    await store.cachePut(key, value);
  } on Object {
    // A escolha só vale desta vez.
  }
}

Future<void> _copy(BuildContext sheetContext, String text) async {
  final messenger = ScaffoldMessenger.maybeOf(sheetContext);
  Navigator.of(sheetContext).pop();
  await Clipboard.setData(ClipboardData(text: text));
  if (messenger != null && messenger.mounted) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Copiado.')));
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 88),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderStrong,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.primary : AppColors.ink,
          ),
        ),
      ),
    ),
  );
}

/// "a 350 m de você". Só mostra se a posição já é conhecida: não liga o GPS
/// sozinho. Com [askOnTap], enquanto não há posição mostra "Ver a distância",
/// que pede a localização por toque.
class DistanceLabel extends ConsumerWidget {
  const DistanceLabel({
    required this.to,
    this.style,
    this.askOnTap = false,
    super.key,
  });

  final LatLng to;
  final TextStyle? style;
  final bool askOnTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myLocationProvider.select((s) => s.position));
    final base =
        style ??
        const TextStyle(fontSize: 13.5, color: AppColors.inkMid, height: 1.3);
    if (me != null) {
      return Text(
        'a ${formatDistance(distanceBetween(me, to))} de você',
        key: const ValueKey('distancia'),
        style: base,
      );
    }
    if (!askOnTap) return const SizedBox.shrink();
    return InkWell(
      key: const ValueKey('distancia-pedir'),
      onTap: () async {
        if (!await ensureLocation(context, ref)) return;
        await ref.read(myLocationProvider.notifier).locate();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Text(
            'Ver a distância até você',
            style: base.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
