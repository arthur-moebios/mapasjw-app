/// Modelos de /shell, /home, /pending e /search. Leitura tolerante: campo
/// ausente ou de tipo estranho nunca derruba a tela.
library;

String _s(Object? v) => v == null ? '' : '$v';

String? _sn(Object? v) {
  final t = _s(v).trim();
  return t.isEmpty ? null : t;
}

int _i(Object? v) => v is num ? v.toInt() : int.tryParse(_s(v)) ?? 0;

bool _b(Object? v) => v == true || v == 1 || v == '1' || v == 'true';

Map<String, String> _params(Object? v) {
  if (v is! Map) return const {};
  return {for (final e in v.entries) '${e.key}': _s(e.value)};
}

List<Map<String, dynamic>> _maps(Object? v) => v is List
    ? [
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e),
      ]
    : const [];

/// Destino do site: nome da rota, parâmetros e endereço absoluto.
class ShellLink {
  const ShellLink({
    required this.label,
    required this.route,
    this.params = const {},
    this.url = '',
  });

  factory ShellLink.fromJson(Map<String, dynamic> j) => ShellLink(
    label: _s(j['label']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
  );

  final String label;
  final String route;
  final Map<String, String> params;
  final String url;
}

class ShellGroup {
  const ShellGroup({this.title, this.sections = const []});

  factory ShellGroup.fromJson(Map<String, dynamic> j) => ShellGroup(
    title: _sn(j['title']),
    sections: [for (final s in _maps(j['sections'])) ShellLink.fromJson(s)],
  );

  final String? title;
  final List<ShellLink> sections;
}

class ShellModule {
  const ShellModule({
    required this.key,
    required this.label,
    required this.route,
    this.description = '',
    this.icon = '',
    this.params = const {},
    this.url = '',
    this.groups = const [],
  });

  factory ShellModule.fromJson(Map<String, dynamic> j) => ShellModule(
    key: _s(j['key']),
    label: _s(j['label']),
    description: _s(j['description']),
    icon: _s(j['icon']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
    groups: [for (final g in _maps(j['groups'])) ShellGroup.fromJson(g)],
  );

  final String key;
  final String label;
  final String description;
  final String icon;
  final String route;
  final Map<String, String> params;
  final String url;
  final List<ShellGroup> groups;

  List<ShellLink> get sections => [for (final g in groups) ...g.sections];
}

class ShellBlock {
  const ShellBlock({
    required this.key,
    required this.label,
    this.modules = const [],
  });

  factory ShellBlock.fromJson(Map<String, dynamic> j) => ShellBlock(
    key: _s(j['key']),
    label: _s(j['label']),
    modules: [for (final m in _maps(j['modules'])) ShellModule.fromJson(m)],
  );

  final String key;
  final String label;
  final List<ShellModule> modules;
}

class ShellActionGroup {
  const ShellActionGroup({
    required this.module,
    required this.label,
    this.items = const [],
  });

  factory ShellActionGroup.fromJson(Map<String, dynamic> j) => ShellActionGroup(
    module: _s(j['module']),
    label: _s(j['label']),
    items: [for (final i in _maps(j['items'])) ShellLink.fromJson(i)],
  );

  final String module;
  final String label;
  final List<ShellLink> items;
}

class ShellData {
  const ShellData({
    this.profile = '',
    this.blocks = const [],
    this.actions = const [],
    this.center = 'vazio',
    this.slot,
    this.hasPending = false,
    this.panelUrl,
    this.whatsappUrl,
    this.minimal = false,
  });

  factory ShellData.fromJson(Map<String, dynamic> j) {
    final bar = j['bar'] is Map
        ? Map<String, dynamic>.from(j['bar'] as Map)
        : {};
    final links = j['links'] is Map
        ? Map<String, dynamic>.from(j['links'] as Map)
        : {};
    return ShellData(
      profile: _s(j['profile']),
      blocks: [for (final b in _maps(j['blocks'])) ShellBlock.fromJson(b)],
      actions: [
        for (final a in _maps(j['actions'])) ShellActionGroup.fromJson(a),
      ],
      center: _sn(bar['center']) ?? 'vazio',
      slot: _sn(bar['slot']),
      hasPending: _b(j['has_pending']),
      panelUrl: _sn(links['panel']),
      whatsappUrl: _sn(links['whatsapp']),
    );
  }

  final String profile;
  final List<ShellBlock> blocks;
  final List<ShellActionGroup> actions;

  /// `novo` | `mapa` | `vazio`.
  final String center;

  /// `pendencias` | `mapa` | `meu_dia` | `cartas` | null.
  final String? slot;
  final bool hasPending;
  final String? panelUrl;
  final String? whatsappUrl;

  /// Montada pelas permissões do bootstrap (servidor sem /shell).
  final bool minimal;

  List<ShellModule> get modules => [for (final b in blocks) ...b.modules];

  ShellModule? module(String key) {
    for (final m in modules) {
      if (m.key == key) return m;
    }
    return null;
  }
}

class PendingItem {
  const PendingItem({
    required this.source,
    required this.module,
    required this.moduleKey,
    required this.tone,
    required this.title,
    required this.detail,
    required this.route,
    this.date,
    this.params = const {},
    this.url = '',
    this.icon = '',
  });

  factory PendingItem.fromJson(Map<String, dynamic> j) => PendingItem(
    source: _s(j['source']),
    module: _s(j['module']),
    moduleKey: _s(j['module_key']),
    tone: _s(j['tone']),
    title: _s(j['title']),
    detail: _s(j['detail']),
    date: _sn(j['date']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
    icon: _s(j['icon']),
  );

  final String source;
  final String module;
  final String moduleKey;

  /// `amber` | `red` | `blue`.
  final String tone;
  final String title;
  final String detail;
  final String? date;
  final String route;
  final Map<String, String> params;
  final String url;
  final String icon;
}

class PendingModuleCount {
  const PendingModuleCount(this.key, this.label, this.count);

  final String key;
  final String label;
  final int count;
}

class PendingData {
  const PendingData({
    this.total = 0,
    this.modules = const [],
    this.items = const [],
  });

  factory PendingData.fromJson(Map<String, dynamic> j) => PendingData(
    total: _i(j['total']),
    modules: [
      for (final m in _maps(j['modules']))
        PendingModuleCount(_s(m['key']), _s(m['label']), _i(m['count'])),
    ],
    items: [for (final i in _maps(j['items'])) PendingItem.fromJson(i)],
  );

  final int total;
  final List<PendingModuleCount> modules;
  final List<PendingItem> items;
}

class TodayItem {
  const TodayItem({
    required this.time,
    required this.title,
    required this.detail,
    required this.type,
    required this.route,
    this.past = false,
    this.empty = false,
    this.mine = false,
    this.params = const {},
    this.url = '',
  });

  factory TodayItem.fromJson(Map<String, dynamic> j) => TodayItem(
    time: _s(j['time']),
    title: _s(j['title']),
    detail: _s(j['detail']),
    type: _s(j['type']),
    past: _b(j['past']),
    empty: _b(j['empty']),
    mine: _b(j['mine']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
  );

  final String time;
  final String title;
  final String detail;

  /// `Carrinho` | `Campo` | `Reuniões`.
  final String type;
  final bool past;
  final bool empty;

  /// A pessoa é a dirigente desta saída (servidor antigo não manda: false).
  final bool mine;
  final String route;
  final Map<String, String> params;
  final String url;
}

/// A próxima saída de hoje em que a pessoa dirige (`my_outing` do início).
class MyOuting {
  const MyOuting({
    required this.time,
    required this.place,
    this.id = 0,
    this.route = '',
    this.params = const {},
    this.url = '',
  });

  factory MyOuting.fromJson(Map<String, dynamic> j) => MyOuting(
    id: _i(j['id']),
    time: _s(j['time']),
    place: _s(j['place']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
  );

  final int id;
  final String time;
  final String place;
  final String route;
  final Map<String, String> params;
  final String url;

  /// "Sua saída das 09:00 · Av Exemplo, 100".
  String get subtitle =>
      'Sua saída${time.isEmpty ? '' : ' das $time'}'
      '${place.isEmpty ? '' : ' · $place'}';
}

class HomeCard {
  const HomeCard({
    required this.key,
    required this.module,
    required this.number,
    required this.caption,
    required this.route,
    this.params = const {},
    this.url = '',
  });

  factory HomeCard.fromJson(Map<String, dynamic> j) => HomeCard(
    key: _s(j['key']),
    module: _s(j['module']),
    number: _s(j['number']),
    caption: _s(j['caption']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
  );

  final String key;
  final String module;
  final String number;
  final String caption;
  final String route;
  final Map<String, String> params;
  final String url;
}

class HomeGroup {
  const HomeGroup(this.id, this.name);

  final int id;
  final String name;
}

class HomeMyDay {
  const HomeMyDay({
    this.linked = false,
    this.hasShiftToday = false,
    this.nextShift,
  });

  factory HomeMyDay.fromJson(Map<String, dynamic> j) => HomeMyDay(
    linked: _b(j['linked']),
    hasShiftToday: _b(j['has_shift_today']),
    nextShift: j['next_shift'] is Map
        ? Map<String, dynamic>.from(j['next_shift'] as Map)
        : null,
  );

  final bool linked;
  final bool hasShiftToday;
  final Map<String, dynamic>? nextShift;
}

class HomeData {
  const HomeData({
    this.greeting = '',
    this.firstName = '',
    this.dateLabel = '',
    this.manager = false,
    this.pendingTotal = 0,
    this.pending = const [],
    this.today = const [],
    this.cards = const [],
    this.myGroups = const [],
    this.myDay,
    this.myOuting,
  });

  factory HomeData.fromJson(Map<String, dynamic> j) {
    final pending = j['pending'] is Map
        ? Map<String, dynamic>.from(j['pending'] as Map)
        : <String, dynamic>{};
    return HomeData(
      greeting: _s(j['greeting']),
      firstName: _s(j['first_name']),
      dateLabel: _s(j['date_label']),
      manager: _b(j['manager']),
      pendingTotal: _i(pending['total']),
      pending: [
        for (final i in _maps(pending['items'])) PendingItem.fromJson(i),
      ],
      today: [for (final i in _maps(j['today'])) TodayItem.fromJson(i)],
      cards: [for (final i in _maps(j['cards'])) HomeCard.fromJson(i)],
      myGroups: [
        for (final g in _maps(j['my_groups']))
          HomeGroup(_i(g['id']), _s(g['name'])),
      ],
      myDay: j['my_day'] is Map
          ? HomeMyDay.fromJson(Map<String, dynamic>.from(j['my_day'] as Map))
          : null,
      myOuting: j['my_outing'] is Map
          ? MyOuting.fromJson(Map<String, dynamic>.from(j['my_outing'] as Map))
          : null,
    );
  }

  final String greeting;
  final String firstName;
  final String dateLabel;
  final bool manager;
  final int pendingTotal;
  final List<PendingItem> pending;
  final List<TodayItem> today;
  final List<HomeCard> cards;
  final List<HomeGroup> myGroups;
  final HomeMyDay? myDay;
  final MyOuting? myOuting;
}

class SearchResult {
  const SearchResult({
    required this.type,
    required this.title,
    required this.detail,
    required this.route,
    this.id,
    this.params = const {},
    this.url = '',
  });

  factory SearchResult.fromJson(Map<String, dynamic> j) => SearchResult(
    type: _s(j['type']),
    id: j['id'] == null ? null : _i(j['id']),
    title: _s(j['title']),
    detail: _s(j['detail']),
    route: _s(j['route']),
    params: _params(j['params']),
    url: _s(j['url']),
  );

  /// `screen` | `person` | `territory` | `street_card` | `spot`.
  final String type;
  final int? id;
  final String title;
  final String detail;
  final String route;
  final Map<String, String> params;
  final String url;
}

/// Dados do cartão da Conta (/profile).
class ProfileInfo {
  const ProfileInfo({
    this.name = '',
    this.email = '',
    this.photoUrl,
    this.profile = '',
    this.congregation = '',
  });

  factory ProfileInfo.fromJson(Map<String, dynamic> j) => ProfileInfo(
    name: _s(j['name']),
    email: _s(j['email']),
    photoUrl: _sn(j['photo_url']),
    profile: _s(j['profile']),
    congregation: _s(j['congregation']),
  );

  final String name;
  final String email;
  final String? photoUrl;
  final String profile;
  final String congregation;
}
