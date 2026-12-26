/// Trajeto na tela: faixa permanente enquanto grava e a tela do trajeto.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../../state/mobile_app_controller.dart';
import '../../ui/ui.dart';
import '../distance.dart';
import '../location_access.dart';
import '../my_location.dart';
import 'app_map.dart';
import 'location_help.dart';

/// Chave (no cache do aparelho) de "já viu a explicação da gravação".
const String _introSeenKey = 'route_intro_seen';

// --- formatação -------------------------------------------------------------

/// "14:05" ou "1:02:05".
String formatClock(int seconds) {
  final s = math.max(0, seconds);
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// "14 min", "1 h 05 min" ou "menos de 1 min".
String formatMinutes(int seconds) {
  final s = math.max(0, seconds);
  if (s < 60) return 'menos de 1 min';
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  if (h == 0) return '$m min';
  return '$h h ${m.toString().padLeft(2, '0')} min';
}

/// Segundos de gravação agora (acumulado + o trecho em andamento).
int liveRouteSeconds(MobileAppState s, [DateTime? now]) {
  final since = s.routeActiveSince;
  final extra = since == null
      ? 0
      : math.max(0, (now ?? DateTime.now()).difference(since).inSeconds);
  return s.routeActiveSeconds + extra;
}

// --- faixa ------------------------------------------------------------------

/// Faixa "Gravando · 1,2 km · 14 min"; some quando não há trajeto. Em pausa
/// (ou com o GPS caído) fica âmbar. Tocar abre a [RouteScreen].
class RouteBanner extends ConsumerStatefulWidget {
  const RouteBanner({this.onTap, super.key});

  /// Sem isto, abre a [RouteScreen] por cima da tela atual.
  final VoidCallback? onTap;

  @override
  ConsumerState<RouteBanner> createState() => _RouteBannerState();
}

class _RouteBannerState extends ConsumerState<RouteBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _open() {
    final custom = widget.onTap;
    if (custom != null) return custom();
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const RouteScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(mobileAppControllerProvider).asData?.value;
    if (s == null) return const SizedBox.shrink();
    final interrupted = !s.isTracking && s.routeInterrupted;
    if (!s.isTracking && !interrupted) return const SizedBox.shrink();

    final paused = s.isTracking && s.isRoutePaused;
    final amber = paused || interrupted;
    final distance = formatDistance(
      interrupted ? s.interruptedRoute!.meters : s.routeMeters,
    );
    final text = interrupted
        ? 'Trajeto interrompido · $distance · toque para continuar'
        : '${paused ? 'Pausado' : 'Gravando'} · $distance · '
              '${formatMinutes(liveRouteSeconds(s))}';
    final fg = amber ? AppColors.amber : Colors.white;
    return Material(
      key: const ValueKey('trajeto-faixa'),
      color: amber ? AppColors.amberSoft : AppColors.primary,
      child: InkWell(
        onTap: _open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                FadeTransition(
                  opacity: Tween<double>(begin: .35, end: 1).animate(_pulse),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: amber ? AppColors.amber : Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AppIcon(
                  AppIcons.chevronDireita,
                  size: 16,
                  color: fg,
                  strokeWidth: 2.2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --- tela -------------------------------------------------------------------

/// Tela do trajeto: mapa ao vivo com o caminho percorrido, distância, tempo,
/// pontos a enviar e os botões de iniciar, pausar, continuar e encerrar.
///
/// Sem parâmetros, grava um trajeto automático (os cartões são reconhecidos
/// sozinhos). Com [streetCardId], grava o percurso daquele cartão; com
/// [testMode], como teste (só administrador).
class RouteScreen extends ConsumerStatefulWidget {
  const RouteScreen({
    this.streetCardId,
    this.testMode = false,
    this.title,
    super.key,
  });

  final int? streetCardId;
  final bool testMode;
  final String? title;

  @override
  ConsumerState<RouteScreen> createState() => _RouteScreenState();
}

/// A tela do trajeto está à vista agora (a faixa seria repetição).
final routeScreenVisibleProvider = NotifierProvider<RouteScreenVisible, bool>(
  RouteScreenVisible.new,
);

class RouteScreenVisible extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state != value) state = value;
  }
}

class _RouteScreenState extends ConsumerState<RouteScreen> {
  RouteScreenVisible? _visibility;

  /// À vista = no topo da pilha e na aba escolhida.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    final RouteScreenVisible visibility = ref.read(
      routeScreenVisibleProvider.notifier,
    );
    _visibility = visibility;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) visibility.set(visible);
    });
  }

  final AppMapController _map = AppMapController();
  final GlobalKey _panelKey = GlobalKey();
  List<LatLng> _track = const [];
  // Só aparece com trajeto em andamento ou interrompido.
  List<LatLng> _shown = const [];
  double _panelHeight = 260;
  bool _busy = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTrack());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_controller.refreshStreetCards(includeGeometry: true));
      }
    });
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = ref.read(mobileAppControllerProvider).asData?.value;
      if (mounted && s != null && s.isTracking && !s.isRoutePaused) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    final visibility = _visibility;
    if (visibility != null) {
      Future<void>.microtask(() {
        try {
          visibility.set(false);
        } on Object {
          // O contêiner já foi descartado (fim do app ou do teste).
        }
      });
    }
    super.dispose();
  }

  Future<void> _loadTrack() async {
    try {
      final track = await ref
          .read(mobileAppControllerProvider.notifier)
          .routeTrack();
      if (mounted) setState(() => _track = track);
    } on Object {
      // Sem trilha ainda: o mapa mostra só a posição.
    }
  }

  void _measurePanel() {
    final box = _panelKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize && box.size.height != _panelHeight) {
      setState(() => _panelHeight = box.size.height);
    }
  }

  MobileAppController get _controller =>
      ref.read(mobileAppControllerProvider.notifier);

  Future<bool> _intro() async {
    final store = ref.read(routeStoreProvider);
    String? seen;
    try {
      seen = await store.cacheGet(_introSeenKey);
    } on Object {
      seen = null;
    }
    if (seen == '1' && !widget.testMode) return true;
    if (!mounted) return false;
    final go = await showAppSheet<bool>(
      context,
      title: 'Registrar o trajeto',
      builder: (ctx) => Padding(
        key: const ValueKey('trajeto-explicacao'),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.testMode
                  ? 'O teste ficará associado somente ao cartão de rua e poderá ser apagado por um administrador. O registro continuará com a tela bloqueada até você encerrar.'
                  : widget.streetCardId != null
                  ? 'O Mapas JW registrará o caminho percorrido para este cartão de rua. O registro continuará com a tela bloqueada até você encerrar.'
                  : 'O Mapas JW registrará o caminho percorrido e reconhecerá os cartões de rua. O registro continuará com a tela bloqueada até você encerrar.',
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: AppColors.inkMid,
              ),
            ),
            const SizedBox(height: 16),
            AppButton.primary(
              key: const ValueKey('trajeto-explicacao-seguir'),
              label: widget.testMode ? 'Iniciar teste' : 'Iniciar trajeto',
              expand: true,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: 4),
            AppButton.quiet(
              label: 'Agora não',
              expand: true,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ),
    );
    if (go != true) return false;
    try {
      await store.cachePut(_introSeenKey, '1');
    } on Object {
      // Vai perguntar de novo da próxima vez.
    }
    return true;
  }

  Future<void> _start() async {
    if (_busy) return;
    if (!await _intro() || !mounted) return;
    final ok = await ensureLocation(context, ref, precise: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    LocationOutcome outcome;
    try {
      outcome = widget.streetCardId == null
          ? await _controller.beginAutomaticRoute()
          : await _controller.beginStreetCardRoute(
              widget.streetCardId!,
              testMode: widget.testMode,
            );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (outcome.issue != LocationIssue.none) {
      await showLocationHelp(context, outcome.issue, precise: true);
    } else if (outcome.message != null) {
      showAppToast(context, outcome.message!, tone: AppStatusTone.red);
    } else {
      ref.read(myLocationProvider.notifier).setFollowing(true);
      unawaited(_loadTrack());
    }
  }

  Future<void> _pause() async {
    await _controller.pauseRoute();
  }

  Future<void> _resume() async {
    final s = ref.read(mobileAppControllerProvider).asData?.value;
    if (s?.routeGpsLost == true) {
      final ok = await ensureLocation(context, ref, precise: true);
      if (!ok || !mounted) return;
    }
    await _controller.resumeRoute();
  }

  Future<void> _stop() async {
    final s = ref.read(mobileAppControllerProvider).asData?.value;
    if (s == null) return;
    final ok = await AppDialog.confirm(
      context,
      title: 'Encerrar o trajeto?',
      message: 'O que foi gravado será enviado.',
      confirmLabel: 'Encerrar',
    );
    if (!ok || !mounted) return;
    final meters = s.routeMeters;
    final seconds = liveRouteSeconds(s);
    final points = s.routePoints;
    setState(() => _busy = true);
    try {
      await _controller.stopRoute();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    ref.read(myLocationProvider.notifier).setFollowing(false);
    await showRouteSummary(
      context,
      meters: meters,
      seconds: seconds,
      points: points,
    );
  }

  Future<void> _continueInterrupted() async {
    final outcome = await _controller.continueInterruptedRoute();
    if (!mounted) return;
    if (outcome.issue != LocationIssue.none) {
      await showLocationHelp(context, outcome.issue, precise: true);
    } else if (outcome.message != null) {
      showAppToast(context, outcome.message!, tone: AppStatusTone.red);
    } else {
      ref.read(myLocationProvider.notifier).setFollowing(true);
    }
  }

  Future<void> _finishInterrupted() async {
    final saved = ref.read(mobileAppControllerProvider).asData?.value;
    final route = saved?.interruptedRoute;
    final message = await _controller.finishInterruptedRoute();
    if (!mounted) return;
    if (message != null) {
      showAppToast(context, message, tone: AppStatusTone.red);
    } else if (route != null) {
      await showRouteSummary(
        context,
        meters: route.meters,
        seconds: route.activeSeconds,
        points: route.points,
      );
    }
  }

  /// A trilha gravada até onde a pessoa está: entre um ponto gravado e o
  /// próximo ficaria um vão até o ponto azul.
  List<LatLng> _trail(MobileAppState s, LatLng? me) {
    final live = s.isTracking && !s.isRoutePaused && !s.routeGpsLost;
    if (!live || me == null || _shown.isEmpty) return _shown;
    return distanceBetween(_shown.last, me) < 60 ? [..._shown, me] : _shown;
  }

  Set<gm.Polyline> _lines(
    MobileAppState s,
    LatLng? reference,
    List<LatLng> trail,
  ) {
    final lines = <gm.Polyline>{};
    // As ruas dos cartões, por perto, em cinza claro.
    var shown = 0;
    for (final card in s.streetCards) {
      if (widget.streetCardId != null && card.id != widget.streetCardId) {
        continue;
      }
      for (final line in card.streetLines) {
        if (line.coordinates.length < 2) continue;
        if (widget.streetCardId == null &&
            (reference == null ||
                distanceBetween(
                      reference,
                      line.coordinates[line.coordinates.length ~/ 2],
                    ) >
                    1500)) {
          continue;
        }
        if (shown++ >= 400) break;
        lines.add(
          gm.Polyline(
            polylineId: gm.PolylineId('rua-${card.id}-$shown'),
            points: [for (final p in line.coordinates) toMap(p)],
            color: AppColors.borderStrong,
            width: 4,
          ),
        );
      }
    }
    if (trail.length >= 2) {
      lines.add(
        gm.Polyline(
          polylineId: const gm.PolylineId('trilha'),
          points: [for (final p in trail) toMap(p)],
          color: AppColors.primary,
          width: 6,
          zIndex: 2,
          startCap: gm.Cap.roundCap,
          endCap: gm.Cap.roundCap,
          jointType: gm.JointType.round,
        ),
      );
    }
    return lines;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      mobileAppControllerProvider.select((s) => s.asData?.value.routePoints),
      (before, now) {
        if (now != null && now != before) unawaited(_loadTrack());
      },
    );
    final s = ref.watch(mobileAppControllerProvider).asData?.value;
    if (s == null) {
      return AppPage(
        title: widget.title ?? 'Trajeto',
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: AppSkeleton.cards(count: 2),
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measurePanel();
    });

    _shown = (s.isTracking || s.routeInterrupted) ? _track : const [];
    final me = ref.watch(myLocationProvider).position;
    final reference = _shown.lastOrNull ?? s.currentPosition ?? me;
    final firstStreet = s.streetCards
        .expand((card) => card.streetLines)
        .map((line) => line.coordinates.firstOrNull)
        .whereType<LatLng>()
        .firstOrNull;
    final initial =
        reference ?? firstStreet ?? const LatLng(-15.7801, -47.9292);

    return AppPage(
      title: widget.title ?? (widget.testMode ? 'Trajeto de teste' : 'Trajeto'),
      body: Stack(
        children: [
          Positioned.fill(
            child: AppMap(
              initialTarget: initial,
              initialZoom: 16,
              fitTo: _shown.length >= 2 ? _shown : const [],
              // Sem posição ainda, mostra as ruas de onde o mapa abre.
              polylines: _lines(s, reference ?? firstStreet, _trail(s, me)),
              controller: _map,
              padding: EdgeInsets.only(bottom: _panelHeight),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: KeyedSubtree(
              key: _panelKey,
              child: _Panel(
                state: s,
                busy: _busy,
                testMode: widget.testMode,
                onStart: _start,
                onPause: _pause,
                onResume: _resume,
                onStop: _stop,
                onContinueInterrupted: _continueInterrupted,
                onFinishInterrupted: _finishInterrupted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.state,
    required this.busy,
    required this.testMode,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onContinueInterrupted,
    required this.onFinishInterrupted,
  });

  final MobileAppState state;
  final bool busy;
  final bool testMode;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final VoidCallback onContinueInterrupted;
  final VoidCallback onFinishInterrupted;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final tracking = s.isTracking;
    final interrupted = !tracking && s.routeInterrupted;
    final route = interrupted ? s.interruptedRoute! : null;
    final meters = interrupted ? route!.meters : s.routeMeters;
    final seconds = interrupted ? route!.activeSeconds : liveRouteSeconds(s);
    final pending = interrupted ? route!.pending : s.pendingRoutePoints;

    final (label, tone, dot) = _status(s, interrupted);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .12),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: AppStatusChip(
                    label,
                    tone,
                    dot: dot,
                    key: const ValueKey('trajeto-estado'),
                  ),
                ),
                if (testMode) ...[
                  const SizedBox(width: 8),
                  const AppStatusChip('Teste', AppStatusTone.gray),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    key: const ValueKey('trajeto-distancia'),
                    label: 'Distância',
                    value: formatDistance(meters),
                  ),
                ),
                Expanded(
                  child: _Stat(
                    key: const ValueKey('trajeto-tempo'),
                    label: 'Tempo',
                    value: formatClock(seconds),
                  ),
                ),
                Expanded(
                  child: _Stat(
                    key: const ValueKey('trajeto-pendentes'),
                    label: 'A enviar',
                    value: '$pending',
                  ),
                ),
              ],
            ),
            if (tracking && s.routeGpsLost && s.trackingMessage != null) ...[
              const SizedBox(height: 10),
              _Note(s.trackingMessage!, AppColors.amber, AppColors.amberSoft),
            ] else if (tracking && s.isOffline) ...[
              const SizedBox(height: 10),
              const _Note(
                'Sem internet. Os pontos ficam guardados e são enviados quando o sinal voltar.',
                AppColors.blue,
                AppColors.blueSoft,
              ),
            ] else if (tracking && s.routeWeakSignal && !s.isRoutePaused) ...[
              const SizedBox(height: 10),
              const _Note(
                'O sinal de GPS está fraco. Vá para um lugar mais aberto.',
                AppColors.amber,
                AppColors.amberSoft,
              ),
            ],
            const SizedBox(height: 14),
            if (interrupted)
              Row(
                children: [
                  Expanded(
                    child: AppButton.secondary(
                      key: const ValueKey('trajeto-encerrar'),
                      label: 'Encerrar',
                      onPressed: onFinishInterrupted,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: AppButton.primary(
                      key: const ValueKey('trajeto-continuar'),
                      label: 'Continuar',
                      icon: AppIcons.play,
                      onPressed: onContinueInterrupted,
                    ),
                  ),
                ],
              )
            else if (!tracking)
              AppButton.primary(
                key: const ValueKey('trajeto-iniciar'),
                label: testMode ? 'Iniciar teste' : 'Iniciar trajeto',
                icon: AppIcons.play,
                expand: true,
                loading: busy || s.isStartingRoute,
                onPressed: onStart,
              )
            else
              Row(
                children: [
                  Expanded(
                    child: AppButton.secondary(
                      key: const ValueKey('trajeto-encerrar'),
                      label: 'Encerrar',
                      icon: AppIcons.parar,
                      loading: busy,
                      onPressed: onStop,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: s.isRoutePaused
                        ? AppButton.primary(
                            key: const ValueKey('trajeto-continuar'),
                            label: 'Continuar',
                            icon: AppIcons.play,
                            onPressed: onResume,
                          )
                        : AppButton.primary(
                            key: const ValueKey('trajeto-pausar'),
                            label: 'Pausar',
                            icon: AppIcons.pausa,
                            onPressed: onPause,
                          ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  (String, AppStatusTone, bool) _status(MobileAppState s, bool interrupted) {
    if (interrupted) return ('Trajeto interrompido', AppStatusTone.amber, true);
    if (!s.isTracking) {
      return ('Pronto para começar', AppStatusTone.gray, false);
    }
    if (s.routeGpsLost) {
      return ('Localização desligada', AppStatusTone.amber, true);
    }
    if (s.isRoutePaused) return ('Pausado', AppStatusTone.amber, true);
    if (s.routeWeakSignal) return ('GPS fraco', AppStatusTone.amber, true);
    if (s.isOffline) {
      return ('Sem internet, guardando', AppStatusTone.blue, true);
    }
    return ('Gravando', AppStatusTone.green, true);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label.toUpperCase(),
        maxLines: 1,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: AppColors.inkWeak,
        ),
      ),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          value,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
      ),
    ],
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text, this.fg, this.bg);

  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13.5,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: fg,
      ),
    ),
  );
}

/// Resumo ao encerrar: distância, tempo e o que foi enviado ou ainda está
/// guardado no aparelho.
Future<void> showRouteSummary(
  BuildContext context, {
  required double meters,
  required int seconds,
  required int points,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  return showAppSheet<void>(
    context,
    title: 'Trajeto encerrado',
    builder: (ctx) => UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) {
          final pending =
              ref
                  .watch(mobileAppControllerProvider)
                  .asData
                  ?.value
                  .pendingRoutePoints ??
              0;
          final sent = math.max(0, points - pending);
          return Padding(
            key: const ValueKey('trajeto-resumo'),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        label: 'Distância',
                        value: formatDistance(meters),
                      ),
                    ),
                    Expanded(
                      child: _Stat(label: 'Tempo', value: formatClock(seconds)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(label: 'Enviados', value: '$sent'),
                    ),
                    Expanded(
                      child: _Stat(label: 'A enviar', value: '$pending'),
                    ),
                  ],
                ),
                if (pending > 0) ...[
                  const SizedBox(height: 12),
                  const _Note(
                    'O que falta fica guardado no aparelho e é enviado quando houver internet.',
                    AppColors.blue,
                    AppColors.blueSoft,
                  ),
                ],
                const SizedBox(height: 16),
                AppButton.primary(
                  key: const ValueKey('trajeto-resumo-fechar'),
                  label: 'Fechar',
                  expand: true,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
