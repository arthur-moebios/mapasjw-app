import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../data/pending_route_store.dart';
import '../location/current_position.dart';
import '../location/location_access.dart';
import '../location/route_recorder.dart';
import '../models/attendance.dart';
import '../models/cart.dart';
import '../models/field_locations.dart';
import '../models/field_public_view.dart';
import '../models/follow_up.dart';
import '../models/mobile_models.dart';
import '../models/my_cart_day.dart';
import '../models/outing_work.dart';
import '../models/programacoes.dart';
import '../models/publication_citation.dart';
import '../services/route_tracking_service.dart';

final mobileApiProvider = Provider<MobileApi>((ref) => MobileApi());

final routeStoreProvider = Provider<RouteStore>(
  (ref) => PendingRouteStore.instance,
);

final routeTrackingServiceProvider = Provider<RouteTrackingService>((ref) {
  final service = RouteTrackingService(
    api: ref.watch(mobileApiProvider),
    store: ref.watch(routeStoreProvider),
  );
  ref.onDispose(() => service.dispose());
  return service;
});

/// Links do app (login pelo Google). Nulo desliga a escuta (testes).
final appLinksProvider = Provider<AppLinks?>((ref) => AppLinks());

/// Só para testes: força o comportamento do iPhone fora dele.
@visibleForTesting
bool? debugIsIOS;

bool get _isIOS => debugIsIOS ?? Platform.isIOS;

const String sessionExpiredMessage = 'Sua sessão expirou. Entre de novo.';
const String _bootstrapCacheKey = 'bootstrap';

/// Resultado de uma tentativa de iniciar o trajeto ou achar a posição: a
/// mensagem (nula se deu certo) e o problema que a tela pode resolver.
class LocationOutcome {
  const LocationOutcome({this.message, this.issue = LocationIssue.none});

  final String? message;
  final LocationIssue issue;

  bool get ok => message == null;
}

final mobileAppControllerProvider =
    AsyncNotifierProvider<MobileAppController, MobileAppState>(
      MobileAppController.new,
    );

class MobileAppState {
  const MobileAppState({
    this.isAuthenticated = false,
    this.isSigningIn = false,
    this.isAccountPending = false,
    this.isLoadingTerritories = false,
    this.isLoadingMapPoints = false,
    this.isLoadingLetters = false,
    this.isLoadingStreetCards = false,
    this.isLoadingFieldCalendar = false,
    this.isLoadingFieldDesignations = false,
    this.isMapsConfigured = false,
    this.isLoadingMapsConfig = false,
    this.isLocating = false,
    this.isSuperAdmin = false,
    this.canViewTerritories = false,
    this.canViewLetters = false,
    this.canViewStreetCards = false,
    this.canManageTerritoryCards = false,
    this.canRecordRoutes = false,
    this.canViewFieldOutings = false,
    this.canManageFieldOutings = false,
    this.canManageFieldLocations = false,
    this.canUpdateLetterStatus = false,
    this.canManageTerritoryDesignations = false,
    this.canViewPeople = false,
    this.canManageInvitations = false,
    this.invitationsUrl,
    this.canViewAttendance = false,
    this.canViewProgramacoes = false,
    this.canViewCart = false,
    this.canManageCart = false,
    this.canViewFieldView = false,
    this.hasMyCartDay = false,
    this.myCartDay,
    this.isCartDayOnly = false,
    this.userId,
    this.userName = '',
    this.userEmail = '',
    this.selectedCongregationId,
    this.selectedTerritoryId,
    this.congregations = const [],
    this.territories = const [],
    this.mapPoints = const [],
    this.mapPointTypes = const [],
    this.canManageMapPoints = false,
    this.condominiums = const [],
    this.streetCards = const [],
    this.fieldCalendar,
    this.fieldDesignations,
    this.isStartingRoute = false,
    this.isTracking = false,
    this.isTestTracking = false,
    this.trackingTerritoryId,
    this.trackingStreetCardId,
    this.currentPosition,
    this.currentAccuracy,
    this.pendingRoutePoints = 0,
    this.isRoutePaused = false,
    this.routeMeters = 0,
    this.routeStartedAt,
    this.routeActiveSeconds = 0,
    this.routeActiveSince,
    this.routePoints = 0,
    this.routeWeakSignal = false,
    this.routeGpsLost = false,
    this.interruptedRoute,
    this.isOffline = false,
    this.isConnectionLost = false,
    this.locationIssue = LocationIssue.none,
    this.errorMessage,
    this.mapPointsError,
    this.lettersError,
    this.streetCardsError,
    this.fieldCalendarError,
    this.fieldDesignationsError,
    this.mapsConfigError,
    this.trackingMessage,
  });

  final bool isAuthenticated;
  final bool isSigningIn;

  /// Conta criada pelo Google sem convite: autenticada, mas sem congregação.
  final bool isAccountPending;
  final bool isLoadingTerritories;
  final bool isLoadingMapPoints;
  final bool isLoadingLetters;
  final bool isLoadingStreetCards;
  final bool isLoadingFieldCalendar;
  final bool isLoadingFieldDesignations;
  final bool isMapsConfigured;
  final bool isLoadingMapsConfig;
  final bool isLocating;
  final bool isSuperAdmin;
  final bool canViewTerritories;
  final bool canViewLetters;
  final bool canViewStreetCards;
  final bool canManageTerritoryCards;
  final bool canRecordRoutes;
  final bool canViewFieldOutings;
  final bool canManageFieldOutings;
  final bool canManageFieldLocations;
  final bool canUpdateLetterStatus;
  final bool canManageTerritoryDesignations;
  final bool canViewPeople;

  /// Pode gerar convites; [invitationsUrl] é a página do site onde se convida.
  final bool canManageInvitations;
  final String? invitationsUrl;
  final bool canViewAttendance;

  /// `prog.view` / `tpl.view`: o bootstrap precisa expor `can_view_programacoes`
  /// e `can_view_cart`; sem isso as entradas ficam ocultas.
  final bool canViewProgramacoes;
  final bool canViewCart;

  /// `can_manage_cart` do bootstrap: libera "Designar por dia".
  final bool canManageCart;

  /// `can_view_field_view` (`cec.campo.ver` ou `cec.view`): tela "Campo" só
  /// leitura, para quem não tem a tela completa de saídas.
  final bool canViewFieldView;

  /// `has_my_cart_day` do bootstrap: a conta está ligada a uma pessoa da escala
  /// do carrinho; libera "Meu dia no carrinho".
  final bool hasMyCartDay;
  final MyCartDaySummary? myCartDay;

  /// Modo restrito: sem conta, só com o token `mcd_` do acesso por telefone.
  /// Só a tela "Meu dia" existe nesse modo.
  final bool isCartDayOnly;
  final int? userId;
  final String userName;
  final String userEmail;
  final int? selectedCongregationId;
  final int? selectedTerritoryId;
  final List<Congregation> congregations;
  final List<Territory> territories;
  final List<MapPoint> mapPoints;
  final List<MapPointType> mapPointTypes;
  final bool canManageMapPoints;
  final List<CondominiumSummary> condominiums;
  final List<StreetCardSummary> streetCards;
  final FieldCalendarData? fieldCalendar;
  final FieldDesignationsData? fieldDesignations;
  final bool isStartingRoute;
  final bool isTracking;
  final bool isTestTracking;
  final int? trackingTerritoryId;
  final int? trackingStreetCardId;
  final LatLng? currentPosition;
  final double? currentAccuracy;
  final int pendingRoutePoints;

  /// Trajeto em pausa (o GPS fica desligado até continuar).
  final bool isRoutePaused;
  final double routeMeters;
  final DateTime? routeStartedAt;

  /// Segundos de gravação até [routeActiveSince], sem contar pausas.
  final int routeActiveSeconds;

  /// Preenchido só quando está gravando: a tela soma o tempo desde aqui.
  final DateTime? routeActiveSince;
  final int routePoints;

  /// "GPS fraco": sem ponto bom há 30 s ou 5 leituras ruins seguidas.
  final bool routeWeakSignal;

  /// O GPS ou a permissão caiu: o trajeto ficou em pausa esperando a pessoa.
  final bool routeGpsLost;

  /// Trajeto que ficou pela metade (app fechado, serviço morto).
  final RouteSnapshot? interruptedRoute;
  bool get routeInterrupted => interruptedRoute != null;

  /// Sem conexão: a tela mostra os últimos dados salvos.
  final bool isOffline;

  /// Sem conexão e sem dados salvos: manter o login e oferecer "tentar de novo".
  final bool isConnectionLost;
  final LocationIssue locationIssue;
  final String? errorMessage;
  final String? mapPointsError;
  final String? lettersError;
  final String? streetCardsError;
  final String? fieldCalendarError;
  final String? fieldDesignationsError;
  final String? mapsConfigError;
  final String? trackingMessage;

  Territory? get selectedTerritory {
    for (final territory in territories) {
      if (territory.id == selectedTerritoryId) return territory;
    }
    return null;
  }

  Congregation? get selectedCongregation {
    for (final congregation in congregations) {
      if (congregation.id == selectedCongregationId) return congregation;
    }
    return null;
  }

  MobileAppState copyWith({
    bool? isAuthenticated,
    bool? isSigningIn,
    bool? isAccountPending,
    bool? isLoadingTerritories,
    bool? isLoadingMapPoints,
    bool? isLoadingLetters,
    bool? isLoadingStreetCards,
    bool? isLoadingFieldCalendar,
    bool? isLoadingFieldDesignations,
    bool? isMapsConfigured,
    bool? isLoadingMapsConfig,
    bool? isLocating,
    bool? isSuperAdmin,
    bool? canViewTerritories,
    bool? canViewLetters,
    bool? canViewStreetCards,
    bool? canManageTerritoryCards,
    bool? canRecordRoutes,
    bool? canViewFieldOutings,
    bool? canManageFieldOutings,
    bool? canManageFieldLocations,
    bool? canUpdateLetterStatus,
    bool? canManageTerritoryDesignations,
    bool? canViewPeople,
    bool? canManageInvitations,
    String? invitationsUrl,
    bool? canViewAttendance,
    bool? canViewProgramacoes,
    bool? canViewCart,
    bool? canManageCart,
    bool? canViewFieldView,
    bool? hasMyCartDay,
    MyCartDaySummary? myCartDay,
    bool clearMyCartDay = false,
    bool? isCartDayOnly,
    int? userId,
    String? userName,
    String? userEmail,
    int? selectedCongregationId,
    bool clearSelectedCongregation = false,
    int? selectedTerritoryId,
    bool clearSelectedTerritory = false,
    List<Congregation>? congregations,
    List<Territory>? territories,
    List<MapPoint>? mapPoints,
    List<MapPointType>? mapPointTypes,
    bool? canManageMapPoints,
    List<CondominiumSummary>? condominiums,
    List<StreetCardSummary>? streetCards,
    FieldCalendarData? fieldCalendar,
    bool clearFieldCalendar = false,
    FieldDesignationsData? fieldDesignations,
    bool clearFieldDesignations = false,
    bool? isStartingRoute,
    bool? isTracking,
    bool? isTestTracking,
    int? trackingTerritoryId,
    bool clearTrackingTerritory = false,
    int? trackingStreetCardId,
    bool clearTrackingStreetCard = false,
    LatLng? currentPosition,
    bool clearCurrentPosition = false,
    double? currentAccuracy,
    int? pendingRoutePoints,
    bool? isRoutePaused,
    double? routeMeters,
    DateTime? routeStartedAt,
    int? routeActiveSeconds,
    DateTime? routeActiveSince,
    int? routePoints,
    bool? routeWeakSignal,
    bool? routeGpsLost,
    bool clearRoute = false,
    bool clearRouteActiveSince = false,
    RouteSnapshot? interruptedRoute,
    bool clearInterruptedRoute = false,
    bool? isOffline,
    bool? isConnectionLost,
    LocationIssue? locationIssue,
    String? errorMessage,
    String? mapPointsError,
    bool clearMapPointsError = false,
    bool clearError = false,
    String? lettersError,
    bool clearLettersError = false,
    String? streetCardsError,
    bool clearStreetCardsError = false,
    String? fieldCalendarError,
    bool clearFieldCalendarError = false,
    String? fieldDesignationsError,
    bool clearFieldDesignationsError = false,
    String? mapsConfigError,
    bool clearMapsConfigError = false,
    String? trackingMessage,
    bool clearTrackingMessage = false,
  }) {
    return MobileAppState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isSigningIn: isSigningIn ?? this.isSigningIn,
      isAccountPending: isAccountPending ?? this.isAccountPending,
      isLoadingTerritories: isLoadingTerritories ?? this.isLoadingTerritories,
      isLoadingMapPoints: isLoadingMapPoints ?? this.isLoadingMapPoints,
      isLoadingLetters: isLoadingLetters ?? this.isLoadingLetters,
      isLoadingStreetCards: isLoadingStreetCards ?? this.isLoadingStreetCards,
      isLoadingFieldCalendar:
          isLoadingFieldCalendar ?? this.isLoadingFieldCalendar,
      isLoadingFieldDesignations:
          isLoadingFieldDesignations ?? this.isLoadingFieldDesignations,
      isMapsConfigured: isMapsConfigured ?? this.isMapsConfigured,
      isLoadingMapsConfig: isLoadingMapsConfig ?? this.isLoadingMapsConfig,
      isLocating: isLocating ?? this.isLocating,
      isSuperAdmin: isSuperAdmin ?? this.isSuperAdmin,
      canViewTerritories: canViewTerritories ?? this.canViewTerritories,
      canViewLetters: canViewLetters ?? this.canViewLetters,
      canViewStreetCards: canViewStreetCards ?? this.canViewStreetCards,
      canManageTerritoryCards:
          canManageTerritoryCards ?? this.canManageTerritoryCards,
      canRecordRoutes: canRecordRoutes ?? this.canRecordRoutes,
      canViewFieldOutings: canViewFieldOutings ?? this.canViewFieldOutings,
      canManageFieldOutings:
          canManageFieldOutings ?? this.canManageFieldOutings,
      canManageFieldLocations:
          canManageFieldLocations ?? this.canManageFieldLocations,
      canUpdateLetterStatus:
          canUpdateLetterStatus ?? this.canUpdateLetterStatus,
      canManageTerritoryDesignations:
          canManageTerritoryDesignations ?? this.canManageTerritoryDesignations,
      canViewPeople: canViewPeople ?? this.canViewPeople,
      canManageInvitations: canManageInvitations ?? this.canManageInvitations,
      invitationsUrl: invitationsUrl ?? this.invitationsUrl,
      canViewAttendance: canViewAttendance ?? this.canViewAttendance,
      canViewProgramacoes: canViewProgramacoes ?? this.canViewProgramacoes,
      canViewCart: canViewCart ?? this.canViewCart,
      canManageCart: canManageCart ?? this.canManageCart,
      canViewFieldView: canViewFieldView ?? this.canViewFieldView,
      hasMyCartDay: hasMyCartDay ?? this.hasMyCartDay,
      myCartDay: clearMyCartDay ? null : myCartDay ?? this.myCartDay,
      isCartDayOnly: isCartDayOnly ?? this.isCartDayOnly,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userEmail: userEmail ?? this.userEmail,
      selectedCongregationId: clearSelectedCongregation
          ? null
          : selectedCongregationId ?? this.selectedCongregationId,
      selectedTerritoryId: clearSelectedTerritory
          ? null
          : selectedTerritoryId ?? this.selectedTerritoryId,
      congregations: congregations ?? this.congregations,
      territories: territories ?? this.territories,
      mapPoints: mapPoints ?? this.mapPoints,
      mapPointTypes: mapPointTypes ?? this.mapPointTypes,
      canManageMapPoints: canManageMapPoints ?? this.canManageMapPoints,
      condominiums: condominiums ?? this.condominiums,
      streetCards: streetCards ?? this.streetCards,
      fieldCalendar: clearFieldCalendar
          ? null
          : fieldCalendar ?? this.fieldCalendar,
      fieldDesignations: clearFieldDesignations
          ? null
          : fieldDesignations ?? this.fieldDesignations,
      isStartingRoute: isStartingRoute ?? this.isStartingRoute,
      isTracking: isTracking ?? this.isTracking,
      isTestTracking: isTestTracking ?? this.isTestTracking,
      trackingTerritoryId: clearTrackingTerritory
          ? null
          : trackingTerritoryId ?? this.trackingTerritoryId,
      trackingStreetCardId: clearTrackingStreetCard
          ? null
          : trackingStreetCardId ?? this.trackingStreetCardId,
      currentPosition: clearCurrentPosition
          ? null
          : currentPosition ?? this.currentPosition,
      currentAccuracy: currentAccuracy ?? this.currentAccuracy,
      pendingRoutePoints: pendingRoutePoints ?? this.pendingRoutePoints,
      isRoutePaused: clearRoute ? false : isRoutePaused ?? this.isRoutePaused,
      routeMeters: clearRoute ? 0 : routeMeters ?? this.routeMeters,
      routeStartedAt: clearRoute ? null : routeStartedAt ?? this.routeStartedAt,
      routeActiveSeconds: clearRoute
          ? 0
          : routeActiveSeconds ?? this.routeActiveSeconds,
      routeActiveSince: clearRoute || clearRouteActiveSince
          ? null
          : routeActiveSince ?? this.routeActiveSince,
      routePoints: clearRoute ? 0 : routePoints ?? this.routePoints,
      routeWeakSignal: clearRoute
          ? false
          : routeWeakSignal ?? this.routeWeakSignal,
      routeGpsLost: clearRoute ? false : routeGpsLost ?? this.routeGpsLost,
      interruptedRoute: clearInterruptedRoute
          ? null
          : interruptedRoute ?? this.interruptedRoute,
      isOffline: isOffline ?? this.isOffline,
      isConnectionLost: isConnectionLost ?? this.isConnectionLost,
      locationIssue: locationIssue ?? this.locationIssue,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      mapPointsError: clearMapPointsError
          ? null
          : mapPointsError ?? this.mapPointsError,
      lettersError: clearLettersError
          ? null
          : lettersError ?? this.lettersError,
      streetCardsError: clearStreetCardsError
          ? null
          : streetCardsError ?? this.streetCardsError,
      fieldCalendarError: clearFieldCalendarError
          ? null
          : fieldCalendarError ?? this.fieldCalendarError,
      fieldDesignationsError: clearFieldDesignationsError
          ? null
          : fieldDesignationsError ?? this.fieldDesignationsError,
      mapsConfigError: clearMapsConfigError
          ? null
          : mapsConfigError ?? this.mapsConfigError,
      trackingMessage: clearTrackingMessage
          ? null
          : trackingMessage ?? this.trackingMessage,
    );
  }
}

class MobileAppController extends AsyncNotifier<MobileAppState> {
  static const MethodChannel _googleMapsChannel = MethodChannel(
    'br.com.mapasjw.cartas/google_maps',
  );
  static const _tokenKey = 'mapasjw_access_token';
  static const _expiresKey = 'mapasjw_access_expires_at';
  static const _verifierKey = 'mapasjw_pkce_verifier';
  static const _cartDayTokenKey = 'mapasjw_cart_day_token';
  static const _cartDayExpiresKey = 'mapasjw_cart_day_expires_at';
  static const _cartWomenOnlyKey = 'mapasjw_cart_women_only';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  late MobileApi _api;
  late RouteTrackingService _tracking;
  late RouteStore _store;
  AppLinks? _appLinks;
  StreamSubscription<Uri>? _appLinksSubscription;
  StreamSubscription<RouteTrackingEvent>? _trackingSubscription;
  StreamSubscription<void>? _sessionExpiredSubscription;
  _ResumeObserver? _resumeObserver;
  Timer? _retryTimer;
  bool _bootstrapOffline = false;
  Uri? _pendingOAuthUri;
  String? _lastProcessedOAuthUri;
  String? _token;

  /// Token `mcd_` do acesso por telefone (modo restrito).
  String? _cartDayToken;
  bool _routeStartInProgress = false;
  int? _territoriesLoadedForCongregation;
  int? _mapPointsLoadedForCongregation;
  int? _lettersLoadedForCongregation;
  int? _streetCardsLoadedForCongregation;
  int? _streetCardsGeometryLoadedForCongregation;
  bool _streetGeometryWanted = false;
  int? _fieldCalendarLoadedForCongregation;
  String? _fieldCalendarLoadedMonth;
  int _fieldCalendarRequestId = 0;
  int? _fieldDesignationsLoadedForCongregation;
  int? _fieldDesignationsLoadedYear;
  int? _mapsConfigLoadingForCongregation;

  @override
  Future<MobileAppState> build() async {
    _api = ref.watch(mobileApiProvider);
    _tracking = ref.watch(routeTrackingServiceProvider);
    _store = ref.watch(routeStoreProvider);
    _trackingSubscription ??= _tracking.events.listen(_applyTrackingEvent);
    _sessionExpiredSubscription ??= MobileApi.sessionExpired.listen(
      (_) => unawaited(_handleSessionExpired()),
    );
    _resumeObserver ??= _ResumeObserver(() => unawaited(_onAppResumed()));
    WidgetsBinding.instance.addObserver(_resumeObserver!);
    ref.onDispose(() {
      unawaited(_appLinksSubscription?.cancel());
      unawaited(_trackingSubscription?.cancel());
      unawaited(_sessionExpiredSubscription?.cancel());
      _sessionExpiredSubscription = null;
      _retryTimer?.cancel();
      final observer = _resumeObserver;
      if (observer != null) WidgetsBinding.instance.removeObserver(observer);
      _resumeObserver = null;
    });

    _appLinks = ref.watch(appLinksProvider);
    final links = _appLinks;
    if (links != null) {
      _appLinksSubscription ??= links.uriLinkStream.listen(_handleOAuthUri);

      final initialUri = await links.getInitialLink();
      if (initialUri != null && _isOAuthCallback(initialUri)) {
        _lastProcessedOAuthUri = initialUri.toString();
        return _completeOAuthCallback(initialUri);
      }
    }

    if (_pendingOAuthUri != null) {
      final pendingUri = _pendingOAuthUri!;
      _pendingOAuthUri = null;
      _lastProcessedOAuthUri = pendingUri.toString();
      return _completeOAuthCallback(pendingUri);
    }

    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) {
      // Sem conta: um token `mcd_` salvo abre direto o modo restrito.
      final cartToken = await _readCartDayToken();
      if (cartToken != null) {
        _cartDayToken = cartToken;
        return const MobileAppState(isCartDayOnly: true);
      }
      return const MobileAppState();
    }
    _token = token;

    try {
      final loadedState = await _loadBootstrap(token);
      _afterAuthenticated(loadedState);
      if (_pendingOAuthUri != null) {
        final pendingUri = _pendingOAuthUri!;
        _pendingOAuthUri = null;
        scheduleMicrotask(() => _handleOAuthUri(pendingUri));
      }
      return loadedState;
    } on Object catch (error) {
      return _stateAfterBootstrapFailure(error);
    }
  }

  /// Decide o que mostrar quando o bootstrap falha. Só um 401 (ou uma conta
  /// recusada) tira a pessoa do app; falta de internet ou servidor fora do ar
  /// mantém o login e usa o último bootstrap salvo.
  Future<MobileAppState> _stateAfterBootstrapFailure(Object error) async {
    // Conta em espera: mantém o token para "Verificar novamente".
    if (MobileApi.isAccountPending(error)) {
      return const MobileAppState(isAccountPending: true);
    }
    final status = error is DioException ? error.response?.statusCode : null;
    if (status == 401) {
      await _clearCredentials();
      return const MobileAppState(errorMessage: sessionExpiredMessage);
    }
    if (status == 403) {
      await _clearCredentials();
      return MobileAppState(errorMessage: MobileApi.messageForError(error));
    }

    _startRetryTimer();
    final cached = await _cachedBootstrap();
    if (cached != null) {
      _bootstrapOffline = true;
      return _stateFromBootstrap(cached).copyWith(isOffline: true);
    }
    return const MobileAppState(
      isConnectionLost: true,
      errorMessage:
          'Sem conexão. Verifique a internet e toque em tentar de novo.',
    );
  }

  /// Roda [action] com a API, o token e a congregação atuais. Telas novas usam
  /// isto em vez de editar o controlador. Um 401 já leva para a entrada.
  Future<T> withAccount<T>(
    Future<T> Function(MobileApi api, String token, int congregationId) action,
  ) {
    final token = _token;
    if (token == null) {
      throw StateError('Sua sessão expirou. Entre de novo.');
    }
    final congregationId = state.asData?.value.selectedCongregationId;
    if (congregationId == null) {
      throw StateError('Selecione uma congregação para continuar.');
    }
    return action(_api, token, congregationId);
  }

  /// "Tentar de novo" (e a repetição automática a cada 30 s, e ao voltar
  /// para o app): refaz o bootstrap com o token guardado.
  Future<void> retryConnection() async {
    final token = _token ?? await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) {
      _stopRetryTimer();
      state = const AsyncData(MobileAppState());
      return;
    }
    _token = token;
    try {
      final loaded = await _loadBootstrap(token);
      _bootstrapOffline = false;
      _stopRetryTimer();
      // O estado de agora: a pessoa pode ter começado a gravar na espera.
      final now = state.asData?.value;
      state = AsyncData(
        loaded.copyWith(
          isRoutePaused: now?.isRoutePaused,
          isTracking: now?.isTracking,
        ),
      );
      _afterAuthenticated(loaded);
    } on Object catch (error) {
      final status = error is DioException ? error.response?.statusCode : null;
      if (status == 401 || status == 403 || MobileApi.isAccountPending(error)) {
        _stopRetryTimer();
        state = AsyncData(await _stateAfterBootstrapFailure(error));
        return;
      }
      final now = state.asData?.value;
      if (now != null && !now.isOffline && now.isAuthenticated) {
        state = AsyncData(now.copyWith(isOffline: true));
        _bootstrapOffline = true;
      }
    }
  }

  void _startRetryTimer() {
    _retryTimer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(retryConnection()),
    );
  }

  void _stopRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> _onAppResumed() async {
    if (state.asData == null) return;
    if (_bootstrapOffline || state.asData?.value.isConnectionLost == true) {
      await retryConnection();
    }
    if (state.asData?.value.isAuthenticated == true) {
      unawaited(_tracking.nudge());
    }
  }

  /// 401 em qualquer chamada da conta: volta para a entrada com um aviso e
  /// guarda os pontos do trajeto para enviar quando a pessoa entrar de novo.
  Future<void> _handleSessionExpired() async {
    final current = state.asData?.value;
    if (current == null || !current.isAuthenticated) return;
    _stopRetryTimer();
    _bootstrapOffline = false;
    await _clearCredentials();
    state = const AsyncData(
      MobileAppState(errorMessage: sessionExpiredMessage),
    );
  }

  /// Depois de entrar (ou reabrir): confere trajeto interrompido, pede o
  /// estado do serviço e envia o que ficou pendente (de qualquer cartão).
  void _afterAuthenticated(MobileAppState loaded) {
    final userId = loaded.userId;
    if (userId == null) return;
    unawaited(_preloadSections());
    unawaited(_tracking.requestCurrentStatus());
    unawaited(() async {
      try {
        await _tracking.restore(userId: userId);
        await _tracking.flushPending(userId: userId);
        final pending = await _tracking.pendingCount(userId);
        final current = state.asData?.value;
        if (current != null && current.pendingRoutePoints != pending) {
          state = AsyncData(current.copyWith(pendingRoutePoints: pending));
        }
      } on Object {
        // Sem rede ou sem permissão: a fila continua no aparelho.
      }
    }());
  }

  Future<Map<String, dynamic>?> _cachedBootstrap() async {
    try {
      final raw = await _store.cacheGet(_bootstrapCacheKey);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on Object {
      return null;
    }
  }

  Future<void> signInWithGoogle() async {
    final current = state.asData?.value ?? const MobileAppState();
    state = AsyncData(current.copyWith(isSigningIn: true, clearError: true));

    final verifier = _createVerifier();
    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    await _storage.write(key: _verifierKey, value: verifier);

    final apiUri = Uri.parse(MobileApi.baseUrl);
    final signInUri = Uri.https(apiUri.host, '/auth/google/redirect', {
      'mobile': '1',
      'mobile_challenge': challenge,
    });

    final opened = await launchUrl(
      signInUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened) {
      state = AsyncData(
        current.copyWith(
          isSigningIn: false,
          errorMessage: 'Não foi possível abrir o Google. Tente novamente.',
        ),
      );
    }
  }

  Future<void> _handleOAuthUri(Uri uri) async {
    if (!_isOAuthCallback(uri)) return;
    if (_lastProcessedOAuthUri == uri.toString()) return;
    if (state.asData == null) {
      _pendingOAuthUri = uri;
      return;
    }

    _lastProcessedOAuthUri = uri.toString();
    final next = await _completeOAuthCallback(uri);
    state = AsyncData(next);
    _afterAuthenticated(next);
  }

  bool _isOAuthCallback(Uri uri) =>
      uri.scheme == 'br.com.mapasjw.cartas' &&
      uri.host == 'auth' &&
      uri.path == '/callback';

  Future<MobileAppState> _completeOAuthCallback(Uri uri) async {
    final current = state.asData?.value ?? const MobileAppState();
    final code = uri.queryParameters['code'];
    if (uri.queryParameters.containsKey('error')) {
      return current.copyWith(
        isSigningIn: false,
        errorMessage: 'O login foi cancelado. Você pode tentar novamente.',
      );
    }
    if (code == null || code.isEmpty) {
      return current.copyWith(
        isSigningIn: false,
        errorMessage: 'O Google não concluiu o login. Tente novamente.',
      );
    }

    try {
      final verifier = await _storage.read(key: _verifierKey);
      if (verifier == null) {
        throw StateError('O login expirou. Tente novamente.');
      }

      final tokenResult = await _api.exchangeMobileCode(
        code: code,
        verifier: verifier,
        deviceName: _isIOS ? 'iPhone Mapas JW' : 'Android Mapas JW',
      );
      final token = tokenResult['access_token'] as String?;
      if (token == null || token.isEmpty) {
        throw StateError('Não foi possível iniciar a sessão.');
      }

      _token = token;
      // A conta passa a valer: o token do acesso por telefone sai do aparelho.
      await _dropCartDayToken(revoke: true);
      await _storage.write(key: _tokenKey, value: token);
      await _storage.write(
        key: _expiresKey,
        value: tokenResult['expires_at'] as String?,
      );
      await _storage.delete(key: _verifierKey);
      return await _loadBootstrap(token);
    } on Object catch (error) {
      await _storage.delete(key: _verifierKey);
      if (MobileApi.isAccountPending(error)) {
        return const MobileAppState(isAccountPending: true);
      }
      return current.copyWith(
        isSigningIn: false,
        errorMessage: MobileApi.messageForError(error),
      );
    }
  }

  Future<MobileAppState> _loadBootstrap(String token) async {
    final bootstrap = await _api.bootstrap(token);
    try {
      await _store.cachePut(_bootstrapCacheKey, jsonEncode(bootstrap));
    } on Object {
      // O cache é só um reforço para abrir sem internet.
    }
    _forgetLoaded();
    return _stateFromBootstrap(bootstrap);
  }

  /// Marca tudo como não carregado (conta nova, outra congregação).
  void _forgetLoaded() {
    _territoriesLoadedForCongregation = null;
    _mapPointsLoadedForCongregation = null;
    _lettersLoadedForCongregation = null;
    _streetCardsLoadedForCongregation = null;
    _streetCardsGeometryLoadedForCongregation = null;
    _fieldCalendarLoadedForCongregation = null;
    _fieldCalendarLoadedMonth = null;
    _fieldDesignationsLoadedForCongregation = null;
    _fieldDesignationsLoadedYear = null;
  }

  /// Adianta em segundo plano as listas mais usadas. A abertura do app não
  /// espera por isto: com sinal fraco, eram cinco cargas em fila antes da
  /// primeira tela. Cada tela também pede o que lhe faltar.
  Future<void> _preloadSections() async {
    try {
      await future;
      if (!ref.mounted) return;
      final current = state.asData?.value;
      if (current == null || current.selectedCongregationId == null) return;
      await Future.wait([
        if (current.canViewStreetCards) refreshStreetCards(),
        if (current.canViewLetters) refreshCondominiums(),
        if (current.canViewFieldOutings)
          refreshFieldCalendar(month: _monthKey(DateTime.now())),
        if (current.canViewTerritories) refreshTerritories(),
        if (current.canViewTerritories) refreshMapPoints(),
      ]);
    } on Object {
      // Só adianta: a tela que precisar mostra o próprio erro.
    }
  }

  /// Monta o estado só com o bootstrap (sem chamadas extras).
  MobileAppState _stateFromBootstrap(Map<String, dynamic> bootstrap) {
    final user = Map<String, dynamic>.from(
      bootstrap['user'] as Map? ?? const {},
    );
    final congregations = (bootstrap['congregations'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Congregation.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
    final isSuperAdmin = bootstrap['is_superadmin'] == true;
    // Superadmin também abre direto na própria congregação, se ela existir na lista.
    final homeId = (bootstrap['selected_congregation_id'] as num?)?.toInt();
    final selectedId =
        isSuperAdmin && !congregations.any((item) => item.id == homeId)
        ? null
        : homeId;

    return MobileAppState(
      isAuthenticated: true,
      userId: (user['id'] as num?)?.toInt(),
      userName: user['name'] as String? ?? '',
      userEmail: user['email'] as String? ?? '',
      isSuperAdmin: isSuperAdmin,
      canViewTerritories: bootstrap['can_view_territories'] == true,
      canViewLetters: bootstrap['can_view_letters'] == true,
      canViewStreetCards: bootstrap['can_view_street_cards'] == true,
      canManageTerritoryCards: bootstrap['can_manage_territory_cards'] == true,
      canRecordRoutes: bootstrap['can_record_routes'] == true,
      canViewFieldOutings: bootstrap['can_view_field_outings'] == true,
      canManageFieldOutings: bootstrap['can_manage_field_outings'] == true,
      canManageFieldLocations: bootstrap['can_manage_field_locations'] == true,
      canUpdateLetterStatus: bootstrap['can_update_letter_status'] == true,
      canManageTerritoryDesignations:
          bootstrap['can_manage_territory_designations'] == true,
      canViewPeople: bootstrap['can_view_people'] == true,
      canManageInvitations: bootstrap['can_manage_invitations'] == true,
      invitationsUrl: bootstrap['invitations_url'] as String?,
      canViewAttendance: bootstrap['can_view_attendance'] == true,
      canViewProgramacoes: bootstrap['can_view_programacoes'] == true,
      canViewCart: bootstrap['can_view_cart'] == true,
      canManageCart: bootstrap['can_manage_cart'] == true,
      canViewFieldView: bootstrap['can_view_field_view'] == true,
      hasMyCartDay: bootstrap['has_my_cart_day'] == true,
      myCartDay: bootstrap['my_cart_day'] is Map
          ? MyCartDaySummary.fromJson(
              Map<String, dynamic>.from(bootstrap['my_cart_day'] as Map),
            )
          : null,
      isMapsConfigured: !_isIOS,
      selectedCongregationId: selectedId,
      congregations: congregations,
    );
  }

  Future<void> selectCongregation(int congregationId) async {
    final current = state.requireValue;
    if (current.isTracking || _routeStartInProgress) return;
    if (!current.congregations.any(
      (congregation) => congregation.id == congregationId,
    )) {
      return;
    }
    final token = _token;
    if (token == null) return;
    _forgetLoaded();
    state = AsyncData(
      current.copyWith(
        selectedCongregationId: congregationId,
        clearSelectedTerritory: true,
        territories: const [],
        mapPoints: const [],
        mapPointTypes: const [],
        canManageMapPoints: false,
        condominiums: const [],
        streetCards: const [],
        isMapsConfigured: !_isIOS,
        isLoadingMapsConfig: false,
        clearFieldCalendar: true,
        clearFieldDesignations: true,
        isLoadingTerritories: current.canViewTerritories,
        isLoadingMapPoints: current.canViewTerritories,
        isLoadingFieldCalendar: current.canViewFieldOutings,
        isLoadingLetters: false,
        isLoadingStreetCards: false,
        clearLettersError: true,
        clearStreetCardsError: true,
        clearFieldCalendarError: true,
        clearFieldDesignationsError: true,
        clearMapsConfigError: true,
        clearMapPointsError: true,
        clearError: true,
      ),
    );

    await Future.wait([
      if (current.canViewTerritories) refreshTerritories(force: true),
      if (current.canViewTerritories) refreshMapPoints(force: true),
      if (current.canViewLetters) refreshCondominiums(force: true),
      if (current.canViewStreetCards) refreshStreetCards(force: true),
      if (current.canViewFieldOutings)
        refreshFieldCalendar(month: _monthKey(DateTime.now()), force: true),
      if (_isIOS) ensureMapsConfigured(),
    ]);
  }

  Future<void> ensureMapsConfigured() async {
    final congregationId = state.asData?.value.selectedCongregationId;
    if (congregationId != null) {
      await ensureMapsConfiguredForCongregation(congregationId);
    }
  }

  Future<void> ensureMapsConfiguredForCongregation(int congregationId) async {
    if (!_isIOS) return;

    final current = state.asData?.value;
    final token = _token;
    // Qualquer conta com a congregação selecionada recebe a chave do mapa.
    final canUseCongregation = current?.isSuperAdmin == true
        ? current!.congregations.any((item) => item.id == congregationId)
        : current?.selectedCongregationId == congregationId;
    if (current == null ||
        token == null ||
        !canUseCongregation ||
        current.isMapsConfigured ||
        _mapsConfigLoadingForCongregation == congregationId) {
      return;
    }

    final selectedCongregationAtStart = current.selectedCongregationId;
    _mapsConfigLoadingForCongregation = congregationId;
    state = AsyncData(
      current.copyWith(isLoadingMapsConfig: true, clearMapsConfigError: true),
    );

    try {
      final apiKey = await _api.mapsApiKey(
        token: token,
        congregationId: congregationId,
      );
      if (apiKey == null) {
        throw StateError('Esta congregação ainda não tem o mapa configurado.');
      }

      final configured = await _googleMapsChannel.invokeMethod<bool>(
        'configureGoogleMaps',
        apiKey,
      );
      if (configured != true) {
        throw StateError('O iPhone não aceitou a configuração do mapa.');
      }

      if (state.asData?.value.selectedCongregationId !=
          selectedCongregationAtStart) {
        return;
      }
      state = AsyncData(
        state.requireValue.copyWith(
          isMapsConfigured: true,
          isLoadingMapsConfig: false,
          clearMapsConfigError: true,
        ),
      );
    } on PlatformException {
      if (state.asData?.value.selectedCongregationId !=
          selectedCongregationAtStart) {
        return;
      }
      const message = 'Não foi possível configurar o mapa neste iPhone.';
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingMapsConfig: false,
          mapsConfigError: message,
        ),
      );
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId !=
          selectedCongregationAtStart) {
        return;
      }
      final message = error is StateError
          ? error.message.toString()
          : MobileApi.messageForError(error);
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingMapsConfig: false,
          mapsConfigError: message,
        ),
      );
    } finally {
      if (_mapsConfigLoadingForCongregation == congregationId) {
        _mapsConfigLoadingForCongregation = null;
      }
    }
  }

  Future<void> refreshFieldCalendar({
    required String month,
    bool force = false,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewFieldOutings) {
      return;
    }
    if (!force &&
        _fieldCalendarLoadedForCongregation == congregationId &&
        _fieldCalendarLoadedMonth == month) {
      return;
    }

    final requestId = ++_fieldCalendarRequestId;
    state = AsyncData(
      current.copyWith(
        isLoadingFieldCalendar: true,
        clearFieldCalendarError: true,
      ),
    );
    try {
      final calendar = await _api.fieldCalendar(
        token: token,
        congregationId: congregationId,
        month: month,
      );
      if (state.asData?.value.selectedCongregationId != congregationId ||
          requestId != _fieldCalendarRequestId) {
        return;
      }
      _fieldCalendarLoadedForCongregation = congregationId;
      _fieldCalendarLoadedMonth = month;
      state = AsyncData(
        state.requireValue.copyWith(
          fieldCalendar: calendar,
          isLoadingFieldCalendar: false,
          clearFieldCalendarError: true,
        ),
      );
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId != congregationId ||
          requestId != _fieldCalendarRequestId) {
        return;
      }
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingFieldCalendar: false,
          fieldCalendarError: MobileApi.messageForError(error),
        ),
      );
    }
  }

  Future<List<FieldScheduleExportDay>> fieldScheduleExportDays({
    required String from,
    required String through,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewFieldOutings) {
      throw StateError('Entre e selecione uma congregação para exportar.');
    }

    return _api.fieldScheduleExportDays(
      token: token,
      congregationId: congregationId,
      from: from,
      through: through,
    );
  }

  Future<Uint8List> publicationQrPdf(QrOption option) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null) {
      throw StateError('Entre e selecione uma congregação para gerar o QR.');
    }

    return _api.publicationQrPdf(
      token: token,
      congregationId: congregationId,
      body: option.toJson(),
    );
  }

  Future<Uint8List> exportFieldSchedule({
    required String from,
    required String through,
    required List<String> days,
    required String title,
    required String format,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewFieldOutings) {
      throw StateError('Entre e selecione uma congregação para exportar.');
    }

    return _api.exportFieldSchedule(
      token: token,
      congregationId: congregationId,
      from: from,
      through: through,
      days: days,
      title: title,
      format: format,
    );
  }

  Future<void> refreshFieldDesignations({
    required int serviceYear,
    bool force = false,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewFieldOutings) {
      return;
    }
    if (!force &&
        _fieldDesignationsLoadedForCongregation == congregationId &&
        _fieldDesignationsLoadedYear == serviceYear) {
      return;
    }

    state = AsyncData(
      current.copyWith(
        isLoadingFieldDesignations: true,
        clearFieldDesignationsError: true,
      ),
    );
    try {
      final designations = await _api.fieldDesignations(
        token: token,
        congregationId: congregationId,
        serviceYear: serviceYear,
      );
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      _fieldDesignationsLoadedForCongregation = congregationId;
      _fieldDesignationsLoadedYear = serviceYear;
      state = AsyncData(
        state.requireValue.copyWith(
          fieldDesignations: designations,
          isLoadingFieldDesignations: false,
          clearFieldDesignationsError: true,
        ),
      );
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingFieldDesignations: false,
          fieldDesignationsError: MobileApi.messageForError(error),
        ),
      );
    }
  }

  Future<MobileDesignationsData> loadNativeDesignations() async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canManageTerritoryDesignations) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso às designações.',
      );
    }

    return _api.designations(token: token, congregationId: congregationId);
  }

  Future<CircuitOverviewData> loadCircuitOverview() async {
    final current = state.requireValue;
    final token = _token;
    if (!current.isSuperAdmin || token == null) {
      throw StateError(
        'A visão do circuito está disponível somente para superadministradores.',
      );
    }

    final overview = await _api.circuitOverview(token: token);
    if (_isIOS &&
        !current.isMapsConfigured &&
        overview.congregations.isNotEmpty) {
      await ensureMapsConfiguredForCongregation(
        overview.congregations.first.id,
      );
    }

    return overview;
  }

  Future<List<MobilePerson>> loadNativePeople() async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewPeople) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso às pessoas.',
      );
    }

    return _api.people(token: token, congregationId: congregationId);
  }

  Future<AttendanceMonth> loadAttendance({String? month}) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewAttendance) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso à assistência.',
      );
    }

    return _api.attendance(
      token: token,
      congregationId: congregationId,
      month: month,
    );
  }

  Future<ProgramacoesMonth> loadProgramacoes({
    required String type,
    String? month,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewProgramacoes) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso às programações.',
      );
    }
    return _api.programacoes(
      token: token,
      congregationId: congregationId,
      type: type,
      month: month,
    );
  }

  Future<CartCalendar> loadCartCalendar({String? month, int? spotId}) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewCart) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso ao carrinho.',
      );
    }
    return _api.cartCalendar(
      token: token,
      congregationId: congregationId,
      month: month,
      spotId: spotId,
    );
  }

  Future<CartMySignups> loadCartMySignups() async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewCart) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso ao carrinho.',
      );
    }
    return _api.cartMySignups(token: token, congregationId: congregationId);
  }

  /// Saída em destaque e próximas, só leitura (`can_view_field_view`).
  Future<FieldPublicView> loadFieldPublicView() async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewFieldView) {
      throw StateError('Selecione uma congregação para ver o campo.');
    }
    return _api.fieldPublicView(token: token, congregationId: congregationId);
  }

  // --- Só mulheres (preferência do aparelho) --------------------------------

  /// A chave "Só mulheres" do calendário do Carrinho; começa desligada.
  Future<bool> loadCartWomenOnly() async {
    try {
      return await _storage.read(key: _cartWomenOnlyKey) == '1';
    } on Object {
      return false;
    }
  }

  Future<void> saveCartWomenOnly(bool enabled) async {
    try {
      if (enabled) {
        await _storage.write(key: _cartWomenOnlyKey, value: '1');
      } else {
        await _storage.delete(key: _cartWomenOnlyKey);
      }
    } on Object {
      // Sem armazenamento, a chave vale só nesta sessão.
    }
  }

  // --- Meu dia no carrinho -------------------------------------------------

  /// Token das chamadas de "Meu dia": o da conta, se houver; senão o `mcd_`.
  String? get _myCartToken => _token ?? _cartDayToken;

  Future<String?> _readCartDayToken() async {
    try {
      final token = await _storage.read(key: _cartDayTokenKey);
      if (token == null || !token.startsWith(myCartTokenPrefix)) return null;
      final expires = DateTime.tryParse(
        await _storage.read(key: _cartDayExpiresKey) ?? '',
      );
      if (expires != null && expires.isBefore(DateTime.now())) {
        await _dropCartDayToken(revoke: false);
        return null;
      }
      return token;
    } on Object {
      return null;
    }
  }

  Future<void> _dropCartDayToken({required bool revoke}) async {
    final token = _cartDayToken;
    _cartDayToken = null;
    if (revoke && token != null) {
      // Sem esperar a rede: o token local sai mesmo offline e o servidor o
      // vence em 90 dias.
      unawaited(
        _api.myCartLogout(token).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    try {
      await _storage.delete(key: _cartDayTokenKey);
      await _storage.delete(key: _cartDayExpiresKey);
    } on Object {
      // Nada a fazer: a próxima leitura valida o token no servidor.
    }
  }

  /// Chamada de "Meu dia" com o token certo. `token_invalid` no modo restrito
  /// apaga o `mcd_` e devolve o app à tela de entrada.
  Future<T> _myCartRequest<T>(Future<T> Function(String token) call) async {
    final token = _myCartToken;
    if (token == null) {
      throw StateError('Entre para ver seu dia no carrinho.');
    }
    try {
      return await call(token);
    } on Object catch (error) {
      if (MobileApi.myCartFailure(error) == MyCartFailureKind.tokenInvalid &&
          _token == null &&
          token == _cartDayToken) {
        await _dropCartDayToken(revoke: false);
        state = const AsyncData(
          MobileAppState(
            errorMessage: 'Seu acesso ao carrinho expirou. Confirme seu telefone de novo.',
          ),
        );
      }
      rethrow;
    }
  }

  /// Entra só com telefone e nome. Com `ok`, guarda o token `mcd_` no
  /// armazenamento seguro e abre o modo restrito; com `choose_congregation`,
  /// devolve a lista para a tela repetir a chamada com a escolhida.
  Future<MyCartAccessResult> accessMyCart({
    required String phone,
    required String name,
    int? congregationId,
  }) async {
    final result = await _api.myCartAccess(
      phone: phone,
      name: name,
      congregationId: congregationId,
    );
    if (result.isOk) {
      final token = result.token!;
      _cartDayToken = token;
      await _storage.write(key: _cartDayTokenKey, value: token);
      final expires = result.expiresAt;
      if (expires != null) {
        await _storage.write(key: _cartDayExpiresKey, value: expires);
      }
      state = const AsyncData(MobileAppState(isCartDayOnly: true));
    }
    return result;
  }

  /// Liga a conta ao telefone e nome e atualiza o bootstrap (ícone e cartão).
  Future<MyCartLinkResult> linkMyCart({
    required String phone,
    required String name,
  }) async {
    final token = _token;
    if (token == null) throw StateError('Entre na sua conta para continuar.');
    final result = await _api.myCartLink(
      token: token,
      phone: phone,
      name: name,
    );
    await refreshMyCartSummary();
    return result;
  }

  Future<void> unlinkMyCart() async {
    final token = _token;
    if (token == null) throw StateError('Entre na sua conta para continuar.');
    await _api.myCartUnlink(token);
    await refreshMyCartSummary();
  }

  /// Relê só `has_my_cart_day` e `my_cart_day` do bootstrap.
  Future<void> refreshMyCartSummary() async {
    final token = _token;
    final current = state.asData?.value;
    if (token == null || current == null || !current.isAuthenticated) return;
    try {
      final bootstrap = await _api.bootstrap(token);
      final summary = bootstrap['my_cart_day'];
      state = AsyncData(
        (state.asData?.value ?? current).copyWith(
          hasMyCartDay: bootstrap['has_my_cart_day'] == true,
          myCartDay: summary is Map
              ? MyCartDaySummary.fromJson(Map<String, dynamic>.from(summary))
              : null,
          clearMyCartDay: summary is! Map,
        ),
      );
    } on Object {
      // O cartão se atualiza na próxima abertura do app.
    }
  }

  /// Sai do modo restrito: revoga o `mcd_` e apaga o token do aparelho.
  Future<void> signOutMyCart() async {
    await _dropCartDayToken(revoke: true);
    state = const AsyncData(MobileAppState());
  }

  Future<MyCartDay> loadMyCartDay({String? date}) =>
      _myCartRequest((token) => _api.myCartDay(token: token, date: date));

  Future<MyCartPresence> setMyCartPresence(int signupId, String? answer) =>
      _myCartRequest(
        (token) => _api.myCartPresence(
          token: token,
          signupId: signupId,
          answer: answer,
        ),
      );

  /// Avisa ausência; sem `confirm`, turnos marcados no período lançam
  /// [MyCartAbsenceNeedsConfirm] e nada é gravado.
  Future<MyCartAbsenceResult> addMyCartAbsence({
    required String from,
    String? to,
    String? reason,
    bool confirm = false,
  }) => _myCartRequest(
    (token) => _api.myCartAddAbsence(
      token: token,
      from: from,
      to: to,
      reason: reason,
      confirm: confirm,
    ),
  );

  Future<void> deleteMyCartAbsence(int absenceId) => _myCartRequest(
    (token) => _api.myCartDeleteAbsence(token: token, absenceId: absenceId),
  );

  Future<MyCartPoint> loadMyCartPoint(int pointId) => _myCartRequest(
    (token) => _api.myCartPoint(token: token, pointId: pointId),
  );

  Future<MyCartDelivery> addMyCartDelivery({
    required int pointId,
    required String publication,
    required int quantity,
    String? note,
  }) => _myCartRequest(
    (token) => _api.myCartAddDelivery(
      token: token,
      pointId: pointId,
      publication: publication,
      quantity: quantity,
      note: note,
    ),
  );

  Future<MyCartDelivery> updateMyCartDelivery({
    required int deliveryId,
    required int quantity,
    String? note,
  }) => _myCartRequest(
    (token) => _api.myCartUpdateDelivery(
      token: token,
      deliveryId: deliveryId,
      quantity: quantity,
      note: note,
    ),
  );

  Future<void> deleteMyCartDelivery(int deliveryId) => _myCartRequest(
    (token) => _api.myCartDeleteDelivery(token: token, deliveryId: deliveryId),
  );

  (String, int) _cartManageSession() {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canManageCart) {
      throw StateError('Você não tem acesso para designar no carrinho.');
    }
    return (token, congregationId);
  }

  Future<List<AssignDaySummary>> loadAssignDays() async {
    final (token, congregationId) = _cartManageSession();
    return _api.cartAssignDays(token: token, congregationId: congregationId);
  }

  Future<AssignDay> loadAssignDay(String date) async {
    final (token, congregationId) = _cartManageSession();
    return _api.cartAssignDay(
      token: token,
      congregationId: congregationId,
      date: date,
    );
  }

  Future<List<AssignCandidate>> loadAssignCandidates({
    required int spotId,
    required String date,
    required String start,
    required String end,
    int? withPetitionId,
  }) async {
    final (token, congregationId) = _cartManageSession();
    return _api.cartAssignCandidates(
      token: token,
      congregationId: congregationId,
      spotId: spotId,
      date: date,
      start: start,
      end: end,
      withPetitionId: withPetitionId,
    );
  }

  /// Designa e devolve o dia atualizado. Lança [AssignNeedsConfirmation] se o
  /// servidor pedir confirmação da dupla.
  Future<AssignResult> assignCartPerson(Map<String, Object?> data) async {
    final (token, congregationId) = _cartManageSession();
    return _api.cartAssignSave(
      token: token,
      congregationId: congregationId,
      data: data,
    );
  }

  Future<AssignResult> removeCartAssignment(int signupId) async {
    final (token, congregationId) = _cartManageSession();
    return _api.cartAssignRemove(
      token: token,
      congregationId: congregationId,
      signupId: signupId,
    );
  }

  Future<FieldLocationsPage> loadFieldLocations() async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewFieldOutings) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso aos locais.',
      );
    }
    return _api.fieldLocations(token: token, congregationId: congregationId);
  }

  Future<TimersPage> loadTimers({int page = 1}) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewAttendance) {
      throw StateError(
        'Selecione uma congregação e confirme seu acesso aos cronômetros.',
      );
    }

    return _api.timers(
      token: token,
      congregationId: congregationId,
      page: page,
    );
  }

  Future<void> saveFieldOuting(
    Map<String, Object?> data, {
    int? outingId,
  }) async {
    final (token, congregationId) = _fieldSession();
    await _api.saveFieldOuting(
      token: token,
      congregationId: congregationId,
      data: data,
      outingId: outingId,
    );
    await refreshFieldCalendar(
      month: _monthKey(
        DateTime.tryParse(data['date'] as String? ?? '') ?? DateTime.now(),
      ),
      force: true,
    );
  }

  Future<FieldLocation> createFieldLocation(
    Map<String, Object?> data, {
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    final location = await _api.createFieldLocation(
      token: token,
      congregationId: congregationId,
      data: data,
    );
    await refreshFieldCalendar(month: month, force: true);
    return location;
  }

  Future<FieldLocation> updateFieldLocation(
    int locationId,
    Map<String, Object?> data, {
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    final location = await _api.updateFieldLocation(
      token: token,
      congregationId: congregationId,
      locationId: locationId,
      data: data,
    );
    await refreshFieldCalendar(month: month, force: true);
    return location;
  }

  Future<OutingWorkData> loadOutingWorkCandidates(int outingId) async {
    final (token, congregationId) = _fieldSession();
    return _api.outingWorkCandidates(
      token: token,
      congregationId: congregationId,
      outingId: outingId,
    );
  }

  /// Salva "Onde foi trabalhado?" e atualiza o calendário e a lista de cartões
  /// (a conclusão muda a situação do cartão de rua).
  Future<OutingWorkResult> saveOutingWork(
    int outingId,
    Map<String, Object?> data, {
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    final result = await _api.saveOutingWork(
      token: token,
      congregationId: congregationId,
      outingId: outingId,
      data: data,
    );
    await refreshFieldCalendar(month: month, force: true);
    return result;
  }

  Future<CoverageData> loadCoverage({int? year}) async {
    final (token, congregationId) = _fieldSession();
    return _api.coverage(
      token: token,
      congregationId: congregationId,
      year: year,
    );
  }

  Future<List<OpenCard>> loadOpenCards() async {
    final (token, congregationId) = _fieldSession();
    return _api.openCards(token: token, congregationId: congregationId);
  }

  Future<OutingWorkData> loadCardWorkCandidates(int cardId) async {
    final (token, congregationId) = _fieldSession();
    return _api.cardWorkCandidates(
      token: token,
      congregationId: congregationId,
      cardId: cardId,
    );
  }

  /// Registro rápido de trabalho no cartão; a conclusão muda a situação do
  /// cartão de rua, então a lista de cartões é recarregada.
  Future<OutingWorkResult> saveCardWork(
    int cardId,
    Map<String, Object?> data,
  ) async {
    final (token, congregationId) = _fieldSession();
    final result = await _api.saveCardWork(
      token: token,
      congregationId: congregationId,
      cardId: cardId,
      data: data,
    );
    await refreshStreetCards(force: true);
    return result;
  }

  Future<S13Sheet> loadS13({int? year}) async {
    final (token, congregationId) = _fieldSession();
    return _api.s13(token: token, congregationId: congregationId, year: year);
  }

  Future<LeadersAvailabilityData> loadLeadersAvailability() async {
    final (token, congregationId) = _fieldSession();
    return _api.leadersAvailability(
      token: token,
      congregationId: congregationId,
    );
  }

  Future<void> saveLeaderAvailability(int leaderId, List<String> slots) async {
    final (token, congregationId) = _fieldSession();
    await _api.saveLeaderAvailability(
      token: token,
      congregationId: congregationId,
      leaderId: leaderId,
      slots: slots,
    );
  }

  Future<void> deleteFieldOuting(int outingId, {required String month}) async {
    final (token, congregationId) = _fieldSession();
    await _api.deleteFieldOuting(
      token: token,
      congregationId: congregationId,
      outingId: outingId,
    );
    await refreshFieldCalendar(month: month, force: true);
  }

  Future<void> setFieldOutingSituation(
    int outingId,
    String situation, {
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    await _api.updateFieldOutingSituation(
      token: token,
      congregationId: congregationId,
      outingId: outingId,
      situation: situation,
    );
    await refreshFieldCalendar(month: month, force: true);
  }

  /// Pede ao dirigente, pelo WhatsApp, os dados da saída. Com [force], reenvia
  /// mesmo que o pedido já tenha saído. Lança `DioException` 409 se já enviado.
  Future<Map<String, dynamic>> requestFieldOutingReport(
    int outingId, {
    bool force = false,
  }) async {
    final (token, congregationId) = _fieldSession();
    return _api.requestFieldOutingReport(
      token: token,
      congregationId: congregationId,
      outingId: outingId,
      force: force,
    );
  }

  Future<Map<String, dynamic>> repeatPreviousFieldWeek(String date) async {
    final (token, congregationId) = _fieldSession();
    final result = await _api.repeatPreviousFieldWeek(
      token: token,
      congregationId: congregationId,
      date: date,
    );
    await refreshFieldCalendar(
      month: _monthKey(DateTime.parse(date)),
      force: true,
    );
    return result;
  }

  Future<void> saveFieldPattern(
    Map<String, Object?> data, {
    int? patternId,
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    await _api.saveFieldPattern(
      token: token,
      congregationId: congregationId,
      data: data,
      patternId: patternId,
    );
    await refreshFieldCalendar(month: month, force: true);
  }

  Future<void> deleteFieldPattern(
    int patternId, {
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    await _api.deleteFieldPattern(
      token: token,
      congregationId: congregationId,
      patternId: patternId,
    );
    await refreshFieldCalendar(month: month, force: true);
  }

  Future<Map<String, dynamic>> generateFieldOutings({
    required String from,
    required String through,
    required String month,
  }) async {
    final (token, congregationId) = _fieldSession();
    final result = await _api.generateFieldOutings(
      token: token,
      congregationId: congregationId,
      from: from,
      through: through,
    );
    await refreshFieldCalendar(month: month, force: true);
    return result;
  }

  (String, int) _fieldSession() {
    final token = _token;
    final congregationId = state.requireValue.selectedCongregationId;
    if (token == null || congregationId == null) {
      throw StateError('Escolha uma congregação e entre novamente.');
    }
    return (token, congregationId);
  }

  static String _monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  Future<void> refreshTerritories({bool force = false}) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewTerritories) {
      return;
    }
    if (!force && _territoriesLoadedForCongregation == congregationId) return;

    state = AsyncData(
      current.copyWith(isLoadingTerritories: true, clearError: true),
    );
    try {
      final territories = await _api.territories(
        token: token,
        congregationId: congregationId,
      );
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      _territoriesLoadedForCongregation = congregationId;
      state = AsyncData(
        state.requireValue.copyWith(
          territories: territories,
          isLoadingTerritories: false,
        ),
      );
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingTerritories: false,
          errorMessage: MobileApi.messageForError(error),
        ),
      );
    }
  }

  Future<void> refreshMapPoints({bool force = false}) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewTerritories) {
      return;
    }
    if (!force && _mapPointsLoadedForCongregation == congregationId) return;

    state = AsyncData(
      current.copyWith(isLoadingMapPoints: true, clearMapPointsError: true),
    );
    try {
      final points = await _api.mapPoints(
        token: token,
        congregationId: congregationId,
      );
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      _mapPointsLoadedForCongregation = congregationId;
      state = AsyncData(
        state.requireValue.copyWith(
          mapPoints: points.points,
          mapPointTypes: points.types,
          canManageMapPoints: points.canManage,
          isLoadingMapPoints: false,
        ),
      );
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingMapPoints: false,
          mapPointsError: MobileApi.messageForError(error),
        ),
      );
    }
  }

  /// Cria (pointId nulo) ou atualiza um ponto do mapa e recarrega a lista.
  /// Erros de validação do servidor chegam como [DioException].
  Future<void> saveMapPoint(Map<String, Object?> data, {int? pointId}) async {
    final (token, congregationId) = _fieldSession();
    await _api.saveMapPoint(
      token: token,
      congregationId: congregationId,
      pointId: pointId,
      data: data,
    );
    await refreshMapPoints(force: true);
  }

  Future<void> deleteMapPoint(int pointId) async {
    final (token, congregationId) = _fieldSession();
    await _api.deleteMapPoint(
      token: token,
      congregationId: congregationId,
      pointId: pointId,
    );
    await refreshMapPoints(force: true);
  }

  Future<void> refreshCondominiums({bool force = false}) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewLetters) {
      return;
    }
    if (!force && _lettersLoadedForCongregation == congregationId) return;
    if (current.isLoadingLetters) return;

    state = AsyncData(
      current.copyWith(isLoadingLetters: true, clearLettersError: true),
    );
    try {
      final condominiums = await _api.condominiums(
        token: token,
        congregationId: congregationId,
      );
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      _lettersLoadedForCongregation = congregationId;
      state = AsyncData(
        state.requireValue.copyWith(
          condominiums: condominiums,
          isLoadingLetters: false,
          clearLettersError: true,
        ),
      );
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingLetters: false,
          lettersError: MobileApi.messageForError(error),
        ),
      );
    }
  }

  Future<void> refreshStreetCards({
    bool force = false,
    bool includeGeometry = false,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewStreetCards) {
      return;
    }
    if (!force &&
        _streetCardsLoadedForCongregation == congregationId &&
        (!includeGeometry ||
            _streetCardsGeometryLoadedForCongregation == congregationId)) {
      return;
    }
    if (current.isLoadingStreetCards) {
      // A carga em curso pode ser sem o traçado: ele vem logo depois dela.
      _streetGeometryWanted = _streetGeometryWanted || includeGeometry;
      return;
    }
    // Quem já tinha o traçado não o perde numa atualização simples.
    final geometry =
        includeGeometry ||
        _streetGeometryWanted ||
        _streetCardsGeometryLoadedForCongregation == congregationId;
    _streetGeometryWanted = false;

    state = AsyncData(
      current.copyWith(isLoadingStreetCards: true, clearStreetCardsError: true),
    );
    try {
      final streetCards = await _api.streetCards(
        token: token,
        congregationId: congregationId,
        includeGeometry: geometry,
      );
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      _streetCardsLoadedForCongregation = congregationId;
      _streetCardsGeometryLoadedForCongregation = geometry
          ? congregationId
          : null;
      state = AsyncData(
        state.requireValue.copyWith(
          streetCards: streetCards,
          isLoadingStreetCards: false,
          clearStreetCardsError: true,
        ),
      );
      if (_streetGeometryWanted && !geometry) {
        await refreshStreetCards(includeGeometry: true);
      }
    } on Object catch (error) {
      if (state.asData?.value.selectedCongregationId != congregationId) return;
      state = AsyncData(
        state.requireValue.copyWith(
          isLoadingStreetCards: false,
          streetCardsError: MobileApi.messageForError(error),
        ),
      );
    }
  }

  Future<Map<String, dynamic>> importTerritoryMap({
    required bool simulate,
    List<int>? fileBytes,
    String? fileName,
    String? mapsUrl,
    List<String>? territoryCodes,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;

    if (!current.canManageTerritoryCards) {
      throw StateError('Sua conta não pode importar mapas de território.');
    }
    if (token == null || congregationId == null) {
      throw StateError('Selecione uma congregação antes de importar o mapa.');
    }
    if (fileBytes != null && (fileName == null || fileName.trim().isEmpty)) {
      throw StateError(
        'Não consegui identificar o nome do arquivo selecionado.',
      );
    }
    if ((fileBytes == null) == (mapsUrl?.trim().isEmpty ?? true)) {
      throw StateError(
        'Escolha um arquivo ou informe um link do Google My Maps.',
      );
    }

    return _api.importTerritoryMap(
      token: token,
      congregationId: congregationId,
      simulate: simulate,
      fileBytes: fileBytes,
      fileName: fileName,
      mapsUrl: mapsUrl,
      territoryCodes: territoryCodes,
    );
  }

  Future<CondominiumDetail> loadCondominium(
    int condominiumId, {
    int? campaignId,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewLetters) {
      throw StateError('Selecione uma congregação com acesso a Cartas.');
    }
    return _api.condominium(
      token: token,
      congregationId: congregationId,
      condominiumId: condominiumId,
      campaignId: campaignId,
    );
  }

  final Map<int, PublicationCatalog> _publicationCatalogs = {};

  /// Catálogo de publicações (v2), em cache por congregação durante a sessão.
  /// Falha, 404 (servidor antigo) ou lista vazia: usa o catálogo antigo do
  /// detalhe do condomínio, sem cachear a falha.
  Future<PublicationCatalog> loadPublicationCatalog(
    CondominiumDetail fallbackDetail,
  ) async {
    final fallback = PublicationCatalog.fromLegacy(fallbackDetail.publications);
    final token = _token;
    final congregationId = state.value?.selectedCongregationId;
    if (token == null || congregationId == null) return fallback;
    final cached = _publicationCatalogs[congregationId];
    if (cached != null) return cached;
    try {
      final catalog = await _api.publicationCatalog(
        token: token,
        congregationId: congregationId,
      );
      if (catalog.publications.isEmpty) {
        return PublicationCatalog(
          themes: catalog.themes,
          publications: fallback.publications,
        );
      }
      return _publicationCatalogs[congregationId] = catalog;
    } on Object {
      return fallback;
    }
  }

  Future<String?> updateApartmentStatus({
    required int condominiumId,
    required int campaignId,
    required ApartmentLetter apartment,
    required Map<String, Object?> payload,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null) {
      return 'Selecione uma congregação antes de salvar.';
    }
    try {
      await _api.updateApartmentStatus(
        token: token,
        congregationId: congregationId,
        condominiumId: condominiumId,
        campaignId: campaignId,
        apartmentId: apartment.id,
        apartmentNumber: apartment.apartmentNumberValue,
        payload: payload,
      );
      return null;
    } on Object catch (error) {
      return MobileApi.messageForError(error);
    }
  }

  Future<List<ApartmentDeliveryHistoryEntry>> loadApartmentHistory({
    required int condominiumId,
    required int campaignId,
    required int apartmentId,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null || !current.canViewLetters) {
      throw StateError('Selecione uma congregação com acesso a Cartas.');
    }

    return _api.apartmentHistory(
      token: token,
      congregationId: congregationId,
      condominiumId: condominiumId,
      campaignId: campaignId,
      apartmentId: apartmentId,
    );
  }

  Future<TerritoryDetails> loadTerritoryDetails(int territoryId) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null || congregationId == null) {
      throw StateError('Selecione uma congregação para abrir o cartão.');
    }
    return _api.territoryDetails(
      token: token,
      congregationId: congregationId,
      territoryId: territoryId,
    );
  }

  Future<CardSuggestions> loadOutingCardSuggestions(int outingId) async {
    final (token, congregationId) = _fieldSession();
    return _api.outingCardSuggestions(
      token: token,
      congregationId: congregationId,
      outingId: outingId,
    );
  }

  Future<CardSuggestions> loadDraftCardSuggestions({
    required String date,
    String leader = '',
    List<int> groupIds = const [],
  }) async {
    final (token, congregationId) = _fieldSession();
    return _api.draftCardSuggestions(
      token: token,
      congregationId: congregationId,
      date: date,
      leader: leader,
      groupIds: groupIds,
    );
  }

  Future<StreetCardDetail> loadStreetCard(int streetCardId) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewStreetCards) {
      throw StateError('Selecione uma congregação para abrir cartões de rua.');
    }
    return _api.streetCard(
      token: token,
      congregationId: congregationId,
      streetCardId: streetCardId,
    );
  }

  Future<List<StreetRecordedRoute>> loadStreetCardRoutes({
    required int streetCardId,
    String? routeDate,
    int? routeUserId,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    if (token == null ||
        congregationId == null ||
        !current.canViewStreetCards) {
      throw StateError('Selecione uma congregação para consultar percursos.');
    }
    return _api.streetCardRoutes(
      token: token,
      congregationId: congregationId,
      streetCardId: streetCardId,
      routeDate: routeDate,
      routeUserId: routeUserId,
    );
  }

  Future<String?> locateCurrentPosition() async =>
      (await locatePosition()).message;

  /// Como [locateCurrentPosition], mas devolve também o problema que a tela
  /// pode resolver (GPS desligado, negada, aproximada…).
  Future<LocationOutcome> locatePosition() async {
    final current = state.requireValue;
    state = AsyncData(current.copyWith(isLocating: true, clearError: true));
    try {
      final position = await _tracking.getCurrentPosition();
      state = AsyncData(
        state.requireValue.copyWith(
          isLocating: false,
          currentPosition: LatLng(position.latitude, position.longitude),
          currentAccuracy: position.accuracy,
          locationIssue: LocationIssue.none,
        ),
      );
      return const LocationOutcome();
    } on Object catch (error) {
      final issue = error is LocationFailure ? error.issue : LocationIssue.none;
      state = AsyncData(
        state.requireValue.copyWith(isLocating: false, locationIssue: issue),
      );
      return LocationOutcome(message: _errorText(error), issue: issue);
    }
  }

  /// Texto para a pessoa: erros do app trazem a própria mensagem.
  String _errorText(Object error) {
    if (error is LocationFailure) return error.message;
    if (error is StateError) return error.message.toString();
    return MobileApi.messageForError(error);
  }

  void selectTerritory(int? territoryId) {
    final current = state.requireValue;
    if (_routeStartInProgress ||
        (current.isTracking && territoryId != current.trackingTerritoryId)) {
      return;
    }
    state = AsyncData(
      current.copyWith(
        selectedTerritoryId: territoryId,
        clearSelectedTerritory: territoryId == null,
        clearError: true,
      ),
    );
  }

  Future<String?> startAutomaticRoute() async =>
      (await beginAutomaticRoute()).message;

  Future<LocationOutcome> beginAutomaticRoute() async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    final userId = current.userId;

    if (!current.canRecordRoutes) {
      return const LocationOutcome(
        message: 'Sua conta não tem permissão para registrar trajetos.',
      );
    }
    if (token == null || congregationId == null || userId == null) {
      return LocationOutcome(
        message: current.isSuperAdmin
            ? 'Selecione uma congregação antes de registrar o trajeto.'
            : 'Entre novamente antes de registrar o trajeto.',
      );
    }
    if (current.isTracking || _routeStartInProgress) {
      return const LocationOutcome(
        message: 'Já existe um trajeto em registro ou preparação.',
      );
    }

    _routeStartInProgress = true;
    state = AsyncData(
      current.copyWith(isStartingRoute: true, clearError: true),
    );

    try {
      final issue = await _tracking.ensureAccess();
      if (issue != LocationIssue.none) return _blockedBy(issue);

      final latestState = state.requireValue;
      if (!latestState.isAuthenticated ||
          latestState.userId != userId ||
          latestState.selectedCongregationId != congregationId) {
        return const LocationOutcome(
          message:
              'A congregação selecionada mudou. Confira e tente novamente.',
        );
      }

      await _tracking.start(
        token: token,
        userId: userId,
        congregationId: congregationId,
        automaticMatching: true,
      );
      state = AsyncData(
        _withRouteSnapshot(
          state.requireValue.copyWith(
            isStartingRoute: false,
            isTracking: true,
            isTestTracking: false,
            clearTrackingTerritory: true,
            clearTrackingStreetCard: true,
            trackingMessage: 'Trajeto em registro. Os cartões serão reconhecidos automaticamente.',
            locationIssue: LocationIssue.none,
            clearInterruptedRoute: true,
            clearError: true,
          ),
        ),
      );

      return const LocationOutcome();
    } on Object catch (error) {
      return LocationOutcome(message: _errorText(error));
    } finally {
      _routeStartInProgress = false;
      final latestState = state.asData?.value;
      if (latestState?.isStartingRoute == true) {
        state = AsyncData(latestState!.copyWith(isStartingRoute: false));
      }
    }
  }

  Future<String?> startStreetCardRoute(
    int streetCardId, {
    bool testMode = false,
  }) async =>
      (await beginStreetCardRoute(streetCardId, testMode: testMode)).message;

  Future<LocationOutcome> beginStreetCardRoute(
    int streetCardId, {
    bool testMode = false,
  }) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    final userId = current.userId;

    if (token == null || congregationId == null || userId == null) {
      return const LocationOutcome(
        message: 'Entre novamente e selecione uma congregação antes de registrar o percurso.',
      );
    }
    if (current.isTracking || _routeStartInProgress) {
      return const LocationOutcome(
        message: 'Já existe um percurso em registro ou preparação.',
      );
    }

    _routeStartInProgress = true;
    state = AsyncData(
      current.copyWith(isStartingRoute: true, clearError: true),
    );
    try {
      final detail = await _api.streetCard(
        token: token,
        congregationId: congregationId,
        streetCardId: streetCardId,
      );
      var latestState = state.requireValue;
      if (!latestState.isAuthenticated ||
          latestState.userId != userId ||
          latestState.selectedCongregationId != congregationId) {
        return const LocationOutcome(
          message:
              'A congregação selecionada mudou. Confira e tente novamente.',
        );
      }
      if (detail.originTerritoryId == null) {
        return LocationOutcome(
          message: detail.routeMessage.isNotEmpty
              ? detail.routeMessage
              : 'Este cartão de rua não está associado a um território válido.',
        );
      }
      if (testMode && !detail.canTestRoute) {
        return const LocationOutcome(
          message:
              'Somente administradores podem registrar percursos de teste.',
        );
      }
      if (!testMode && !detail.canRecordRoute) {
        return LocationOutcome(message: detail.routeMessage);
      }

      final issue = await _tracking.ensureAccess();
      if (issue != LocationIssue.none) return _blockedBy(issue);

      latestState = state.requireValue;
      if (!latestState.isAuthenticated ||
          latestState.userId != userId ||
          latestState.selectedCongregationId != congregationId) {
        return const LocationOutcome(
          message:
              'A congregação selecionada mudou. Confira e tente novamente.',
        );
      }

      await _tracking.start(
        token: token,
        userId: userId,
        congregationId: congregationId,
        territoryId: detail.originTerritoryId!,
        streetCardId: detail.summary.id,
        testMode: testMode,
      );
      state = AsyncData(
        _withRouteSnapshot(
          state.requireValue.copyWith(
            isStartingRoute: false,
            isTracking: true,
            isTestTracking: testMode,
            trackingTerritoryId: detail.originTerritoryId,
            trackingStreetCardId: detail.summary.id,
            trackingMessage: testMode
                ? 'Percurso de teste em registro neste cartão de rua.'
                : 'Percurso em registro neste cartão de rua.',
            locationIssue: LocationIssue.none,
            clearInterruptedRoute: true,
            clearError: true,
          ),
        ),
      );
      return const LocationOutcome();
    } on Object catch (error) {
      return LocationOutcome(message: _errorText(error));
    } finally {
      _routeStartInProgress = false;
      final latestState = state.asData?.value;
      if (latestState?.isStartingRoute == true) {
        state = AsyncData(latestState!.copyWith(isStartingRoute: false));
      }
    }
  }

  Future<void> stopRoute() async {
    await _tracking.stop();
  }

  Future<void> pauseRoute() => _tracking.pause();

  Future<void> resumeRoute() => _tracking.resume();

  /// Trilha desta sessão (para o mapa ao vivo).
  Future<List<LatLng>> routeTrack() => _tracking.track();

  /// "Continuar" do aviso de trajeto interrompido.
  Future<LocationOutcome> continueInterruptedRoute() async {
    final token = _token;
    final current = state.requireValue;
    if (token == null || current.interruptedRoute == null) {
      return const LocationOutcome(message: 'Não há trajeto para continuar.');
    }
    try {
      final issue = await _tracking.ensureAccess();
      if (issue != LocationIssue.none) return _blockedBy(issue);
      await _tracking.continueInterrupted(token: token);
      final session = _tracking.snapshot.session;
      state = AsyncData(
        _withRouteSnapshot(
          state.requireValue.copyWith(
            isTracking: true,
            isTestTracking: session?.testMode ?? false,
            trackingTerritoryId: session?.territoryId,
            clearTrackingTerritory: session?.territoryId == null,
            trackingStreetCardId: session?.streetCardId,
            clearTrackingStreetCard: session?.streetCardId == null,
            trackingMessage: 'Trajeto em registro.',
            locationIssue: LocationIssue.none,
            clearInterruptedRoute: true,
            clearError: true,
          ),
        ),
      );
      return const LocationOutcome();
    } on Object catch (error) {
      return LocationOutcome(message: _errorText(error));
    }
  }

  /// "Encerrar" do aviso: envia o que der e apaga a sessão guardada.
  Future<String?> finishInterruptedRoute() async {
    try {
      await _tracking.finishInterrupted(token: _token);
      final current = state.asData?.value;
      if (current != null) {
        state = AsyncData(
          current.copyWith(clearInterruptedRoute: true, clearRoute: true),
        );
      }
      return null;
    } on Object catch (error) {
      return _errorText(error);
    }
  }

  LocationOutcome _blockedBy(LocationIssue issue) {
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.copyWith(locationIssue: issue));
    }
    return LocationOutcome(message: issue.message, issue: issue);
  }

  MobileAppState _withRouteSnapshot(MobileAppState current) {
    final snapshot = _tracking.snapshot;
    return current.copyWith(
      isRoutePaused: snapshot.isPaused,
      routeMeters: snapshot.meters,
      routeStartedAt: snapshot.session?.startedAt,
      routeActiveSeconds: snapshot.activeSeconds,
      routeActiveSince: snapshot.activeSince,
      clearRouteActiveSince: snapshot.activeSince == null,
      routePoints: snapshot.points,
      routeWeakSignal: snapshot.weakSignal,
      routeGpsLost: snapshot.gpsLost,
      pendingRoutePoints: snapshot.pending,
    );
  }

  Future<String?> clearStreetCardTestRoutePoints(int streetCardId) async {
    final current = state.requireValue;
    final token = _token;
    final congregationId = current.selectedCongregationId;
    final userId = current.userId;

    if (token == null || congregationId == null || userId == null) {
      return 'Entre novamente para limpar os percursos de teste.';
    }
    if (current.isTracking && current.trackingStreetCardId == streetCardId) {
      return 'Encerre o percurso de teste antes de limpar os pontos.';
    }

    try {
      final deletedOnServer = await _api.clearStreetCardTestRoutePoints(
        token: token,
        congregationId: congregationId,
        streetCardId: streetCardId,
      );
      final deletedLocally = await PendingRouteStore.instance.clearTestPoints(
        userId: userId,
        congregationId: congregationId,
        territoryId: null,
        streetCardId: streetCardId,
      );

      return 'Limpos ${deletedOnServer + deletedLocally} ponto(s) de teste.';
    } on Object catch (error) {
      return MobileApi.messageForError(error);
    }
  }

  /// "Verificar novamente" da tela de espera: refaz o bootstrap com o token
  /// guardado. Se a conta ainda estiver em espera, continua na mesma tela.
  Future<void> recheckAccount() async {
    final token = _token ?? await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) {
      state = const AsyncData(MobileAppState());
      return;
    }
    _token = token;
    try {
      final loaded = await _loadBootstrap(token);
      state = AsyncData(loaded);
      _afterAuthenticated(loaded);
    } on Object catch (error) {
      if (MobileApi.isAccountPending(error)) {
        state = const AsyncData(
          MobileAppState(
            isAccountPending: true,
            errorMessage: 'Ainda aguardando liberação.',
          ),
        );
        return;
      }
      if (error is DioException && error.response?.statusCode == 401) {
        await _clearCredentials();
        state = const AsyncData(
          MobileAppState(errorMessage: sessionExpiredMessage),
        );
        return;
      }
      state = AsyncData(
        (state.asData?.value ?? const MobileAppState()).copyWith(
          errorMessage: MobileApi.messageForError(error),
        ),
      );
    }
  }

  /// Sai da conta. Antes tenta enviar os pontos que sobraram (até 10 s); se
  /// ainda restarem, devolve quantos são e NÃO sai: a tela confirma com a
  /// pessoa e chama de novo com `force: true`. Devolve 0 quando saiu.
  Future<int> signOut({bool force = false}) async {
    if (_routeStartInProgress) return 0;
    final userId = state.asData?.value.userId;
    await _tracking.stop(flushPending: !force);
    var remaining = 0;
    if (!force && userId != null) {
      try {
        await _tracking.flushPending(userId: userId, token: _token);
        remaining = await _tracking.pendingCount(userId);
      } on Object {
        remaining = await _tracking.pendingCount(userId);
      }
      if (remaining > 0) return remaining;
    }
    final token = _token;
    if (token != null) {
      try {
        await _api.revokeSession(token);
      } on Object {
        // A sessão local é removida mesmo quando a conexão estiver indisponível.
      }
    }
    _stopRetryTimer();
    _bootstrapOffline = false;
    await _store.clearAll();
    await _clearCredentials();
    state = const AsyncData(MobileAppState());
    return 0;
  }

  Future<void> _clearCredentials() async {
    _token = null;
    try {
      await _store.cacheDelete(_bootstrapCacheKey);
    } on Object {
      // Sem cache para apagar.
    }
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _expiresKey);
    await _storage.delete(key: _verifierKey);
  }

  void _applyTrackingEvent(RouteTrackingEvent event) {
    final current = state.asData?.value;
    final snapshot = event.snapshot;
    if (current == null || snapshot == null) return;

    if (event.interrupted == true) {
      state = AsyncData(
        current.copyWith(
          isTracking: false,
          interruptedRoute: snapshot,
          pendingRoutePoints: snapshot.pending,
          clearRoute: true,
        ),
      );
      return;
    }

    final running = snapshot.isRunning;
    final session = snapshot.session;
    final failedStop =
        !running &&
        snapshot.stopReason != null &&
        snapshot.stopReason != RouteStopReason.user;
    final message = snapshot.message;
    final routeOffline = running && snapshot.offline;
    state = AsyncData(
      current.copyWith(
        isTracking: running,
        isRoutePaused: snapshot.isPaused,
        isTestTracking: running ? session?.testMode ?? false : false,
        trackingTerritoryId: running ? session?.territoryId : null,
        clearTrackingTerritory: !running || session?.territoryId == null,
        trackingStreetCardId: running ? session?.streetCardId : null,
        clearTrackingStreetCard: !running || session?.streetCardId == null,
        currentPosition: snapshot.latitude != null && snapshot.longitude != null
            ? LatLng(snapshot.latitude!, snapshot.longitude!)
            : null,
        currentAccuracy: snapshot.accuracy,
        pendingRoutePoints: snapshot.pending,
        routeMeters: running ? snapshot.meters : 0,
        routeStartedAt: running ? session?.startedAt : null,
        routeActiveSeconds: running ? snapshot.activeSeconds : 0,
        routeActiveSince: snapshot.activeSince,
        clearRouteActiveSince: snapshot.activeSince == null,
        routePoints: running ? snapshot.points : 0,
        routeWeakSignal: running && snapshot.weakSignal,
        routeGpsLost: running && snapshot.gpsLost,
        clearInterruptedRoute: running || event.interrupted == false,
        isOffline: _bootstrapOffline || routeOffline,
        trackingMessage: running ? message : null,
        clearTrackingMessage: !running,
        errorMessage: failedStop ? message : null,
        clearError: !failedStop,
      ),
    );
  }

  static String _createVerifier() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  _ResumeObserver(this.onResumed);

  final void Function() onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) onResumed();
  }
}
