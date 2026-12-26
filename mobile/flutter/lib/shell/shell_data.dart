/// Dados da casca: /shell, /home, /pending e /search, com cache no aparelho.
///
/// Abre na hora com o último conteúdo salvo e atualiza por trás. Servidor sem
/// /shell (404): a casca mínima sai das permissões do bootstrap.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../state/mobile_app_controller.dart';
import '../ui/app_icon.dart';
import 'shell_models.dart';

/// Busca JSON do servidor (substituível nos testes).
abstract class ShellRepository {
  Future<Map<String, dynamic>> get(String path, {Map<String, Object?>? query});
}

class _ControllerShellRepository implements ShellRepository {
  _ControllerShellRepository(this._ref);

  final Ref _ref;

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, Object?>? query,
  }) => _ref
      .read(mobileAppControllerProvider.notifier)
      .withAccount(
        (api, token, cong) =>
            api.getJson(path, token: token, congregationId: cong, query: query),
      );
}

final shellRepositoryProvider = Provider<ShellRepository>(
  _ControllerShellRepository.new,
);

/// Cache chave/valor (substituível nos testes).
abstract class ShellCache {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class _StoreShellCache implements ShellCache {
  _StoreShellCache(this._ref);

  final Ref _ref;

  @override
  Future<String?> read(String key) async {
    try {
      return await _ref.read(routeStoreProvider).cacheGet(key);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _ref.read(routeStoreProvider).cachePut(key, value);
    } on Object {
      // Cache é só conforto.
    }
  }
}

final shellCacheProvider = Provider<ShellCache>(_StoreShellCache.new);

bool _isNotFound(Object error) =>
    error is DioException && error.response?.statusCode == 404;

/// Base dos três carregadores: cache primeiro, rede depois, sem piscar.
abstract class _CachedNotifier<T> extends AsyncNotifier<T> {
  String get name;
  String get path;
  T parse(Map<String, dynamic> json);

  /// Valor quando o servidor ainda não tem a rota (404).
  T? whenMissing() => null;

  String _key = '';

  @override
  Future<T> build() async {
    final scope = ref.watch(
      mobileAppControllerProvider.select(
        (a) => '${a.value?.userId}:${a.value?.selectedCongregationId}',
      ),
    );
    _key = 'casca:$name:$scope';
    final raw = await ref.read(shellCacheProvider).read(_key);
    if (raw != null) {
      try {
        final cached = parse(Map<String, dynamic>.from(jsonDecode(raw) as Map));
        Future<void>(() async {
          try {
            await refresh();
          } on Object {
            // Mantém o que está na tela.
          }
        });
        return cached;
      } on Object {
        // Cache ilegível: busca de novo.
      }
    }
    return _fetch();
  }

  Future<T> _fetch() async {
    final key = _key;
    try {
      final json = await ref.read(shellRepositoryProvider).get(path);
      final value = parse(json);
      unawaited(ref.read(shellCacheProvider).write(key, jsonEncode(json)));
      return value;
    } on Object catch (error) {
      if (_isNotFound(error)) {
        final fallback = whenMissing();
        if (fallback != null) return fallback;
      }
      rethrow;
    }
  }

  /// Atualiza por trás: se falhar e já houver conteúdo, ele fica.
  Future<void> refresh() async {
    final before = state.value;
    try {
      state = AsyncData(await _fetch());
    } on Object catch (error, stack) {
      if (before == null) state = AsyncError(error, stack);
      rethrow;
    }
  }
}

class ShellNotifier extends _CachedNotifier<ShellData> {
  @override
  String get name => 'shell';
  @override
  String get path => '/mobile/shell';
  @override
  ShellData parse(Map<String, dynamic> json) => ShellData.fromJson(json);
  @override
  ShellData? whenMissing() {
    final app = ref.read(mobileAppControllerProvider).value;
    return app == null ? null : minimalShell(app);
  }
}

class HomeNotifier extends _CachedNotifier<HomeData> {
  @override
  String get name => 'home';
  @override
  String get path => '/mobile/home';
  @override
  HomeData parse(Map<String, dynamic> json) => HomeData.fromJson(json);
  @override
  HomeData? whenMissing() {
    final app = ref.read(mobileAppControllerProvider).value;
    final first = (app?.userName ?? '').trim().split(RegExp(r'\s+')).first;
    final hour = DateTime.now().hour;
    return HomeData(
      greeting: hour < 12
          ? 'Bom dia'
          : hour < 18
          ? 'Boa tarde'
          : 'Boa noite',
      firstName: first,
    );
  }
}

class PendingNotifier extends _CachedNotifier<PendingData> {
  @override
  String get name => 'pending';
  @override
  String get path => '/mobile/pending';
  @override
  PendingData parse(Map<String, dynamic> json) => PendingData.fromJson(json);
  @override
  PendingData? whenMissing() => const PendingData();
}

class ProfileNotifier extends _CachedNotifier<ProfileInfo> {
  @override
  String get name => 'profile';
  @override
  String get path => '/mobile/profile';
  @override
  ProfileInfo parse(Map<String, dynamic> json) => ProfileInfo.fromJson(json);
  @override
  ProfileInfo? whenMissing() {
    final app = ref.read(mobileAppControllerProvider).value;
    return ProfileInfo(
      name: app?.userName ?? '',
      email: app?.userEmail ?? '',
      congregation: app?.selectedCongregation?.name ?? '',
    );
  }
}

final profileInfoProvider = AsyncNotifierProvider<ProfileNotifier, ProfileInfo>(
  ProfileNotifier.new,
  retry: (_, _) => null,
);

final shellProvider = AsyncNotifierProvider<ShellNotifier, ShellData>(
  ShellNotifier.new,
  retry: (_, _) => null,
);
final homeProvider = AsyncNotifierProvider<HomeNotifier, HomeData>(
  HomeNotifier.new,
  retry: (_, _) => null,
);
final pendingProvider = AsyncNotifierProvider<PendingNotifier, PendingData>(
  PendingNotifier.new,
  retry: (_, _) => null,
);

/// Busca na casca (sem cache).
Future<List<SearchResult>> searchShell(WidgetRef ref, String query) async {
  final json = await ref
      .read(shellRepositoryProvider)
      .get('/mobile/search', query: {'q': query});
  final list = json['results'];
  if (list is! List) return const [];
  return [
    for (final e in list)
      if (e is Map) SearchResult.fromJson(Map<String, dynamic>.from(e)),
  ];
}

/// Atualiza casca, início e pendências (puxar, trocar de congregação, voltar
/// para o app).
Future<void> refreshShellData(WidgetRef ref) async {
  await Future.wait([
    for (final f in <Future<void> Function()>[
      ref.read(shellProvider.notifier).refresh,
      ref.read(homeProvider.notifier).refresh,
      ref.read(pendingProvider.notifier).refresh,
    ])
      f().catchError((Object _) {}),
  ]);
}

ShellLink _l(String label, String route, [Map<String, String> p = const {}]) =>
    ShellLink(label: label, route: route, params: p);

/// Casca mínima pelas permissões do bootstrap (servidor sem /shell).
ShellData minimalShell(MobileAppState a) {
  ShellModule mod(
    String key,
    String label,
    String desc,
    String icon,
    List<ShellLink> sections,
  ) => ShellModule(
    key: key,
    label: label,
    description: desc,
    icon: icon,
    route: sections.first.route,
    params: sections.first.params,
    groups: [ShellGroup(sections: sections)],
  );

  final modules = <ShellModule>[
    if (a.canViewLetters || a.canViewTerritories)
      mod(
        'territorios',
        'Cartas',
        'Territórios, mapa e designações',
        AppIcons.cartas,
        [
          if (a.canViewLetters) _l('Condomínios', 'cartas.index'),
          _l('Mapa', 'cartas.map'),
          if (a.canManageTerritoryDesignations)
            _l('Designados', 'cartas.designacoes.designados'),
        ],
      ),
    if (a.canViewStreetCards || a.canViewFieldOutings)
      mod('casa', 'Casa em casa', 'Cartões de rua e saídas', AppIcons.inicio, [
        if (a.canViewStreetCards) _l('Cartões', 'cartas.cec.ruas.index'),
        if (a.canViewStreetCards) _l('Mapa', 'cartas.cec.mapa'),
        if (a.canViewStreetCards) _l('Em aberto', 'cartas.cec.aberto'),
        if (a.canViewFieldOutings) _l('Saídas', 'cartas.cec.saidas.index'),
        if (a.canManageFieldLocations) _l('Locais', 'cartas.cec.locais.index'),
      ]),
    if (a.canViewCart)
      mod('carrinho', 'Carrinho', 'Turnos e pontos', AppIcons.carrinho, [
        _l('Carrinho', 'cartas.tpl.index'),
        if (a.canManageCart) _l('Designar por dia', 'cartas.tpl.designar.dia'),
      ]),
    if (a.canViewProgramacoes || a.canViewAttendance)
      mod(
        'reunioes',
        'Reuniões',
        'Programação e assistência',
        AppIcons.calendario,
        [
          if (a.canViewProgramacoes) _l('Programações', 'cartas.prog.index'),
          if (a.canViewProgramacoes)
            _l('Cronômetro', 'cartas.prog.index', {'tipo': 'cronometro'}),
          if (a.canViewAttendance)
            _l('Assistência', 'cartas.assistencia.index'),
        ],
      ),
    if (a.canViewFieldView && !a.canViewFieldOutings)
      mod('campo', 'Campo', 'Saídas de hoje', AppIcons.pino, [
        _l('Campo', 'cartas.campo'),
      ]),
    if (a.canViewPeople)
      mod('pessoas', 'Pessoas', 'Cadastros e dirigentes', AppIcons.pessoas, [
        _l('Pessoas', 'cartas.pessoas.index'),
        _l('Dirigentes', 'cartas.pessoas.dirigentes'),
      ]),
  ];
  final hasMap = a.canViewTerritories || a.canViewStreetCards;
  return ShellData(
    profile: a.isSuperAdmin ? 'Superadministrador' : '',
    blocks: [ShellBlock(key: 'modulos', label: 'Módulos', modules: modules)],
    center: a.canRecordRoutes ? 'novo' : (hasMap ? 'mapa' : 'vazio'),
    slot: a.hasMyCartDay
        ? 'meu_dia'
        : (hasMap && a.canRecordRoutes ? 'mapa' : null),
    minimal: true,
  );
}

/// Mensagem curta para erro de rede nas telas da casca.
String shellErrorMessage(Object error) => MobileApi.messageForError(error);
