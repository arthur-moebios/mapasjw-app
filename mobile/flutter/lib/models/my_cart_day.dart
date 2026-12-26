/// Modelos de "Meu dia no carrinho": turnos da pessoa, entregas de publicações
/// e acesso por telefone. O servidor (Laravel) é a fonte dos dados.
library;

import 'attendance.dart' show parseIsoDate, longDateLabel, shortDateLabel;

int _int(Object? value) => value is num ? value.toInt() : 0;

int? _intOrNull(Object? value) => value is num ? value.toInt() : null;

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

List<Map<String, dynamic>> _maps(Object? value) => (value as List? ?? const [])
    .whereType<Map>()
    .map(Map<String, dynamic>.from)
    .toList(growable: false);

/// Prefixo dos tokens próprios de quem entra só com o telefone.
const String myCartTokenPrefix = 'mcd_';

/// Por que uma chamada de "Meu dia" falhou, segundo status HTTP e `code`.
enum MyCartFailureKind {
  /// 401 `unauthenticated`: sem credencial.
  unauthenticated,

  /// 401 `token_invalid`: o token `mcd_` venceu ou foi revogado.
  tokenInvalid,

  /// 403 `not_linked`: a conta ainda não foi ligada a um telefone.
  notLinked,

  /// 403 `access_lost`: conta ligada, mas a pessoa saiu da escala.
  accessLost,

  /// 403 `account_pending`: conta sem congregação.
  accountPending,

  /// 429 `too_many_attempts`.
  tooManyAttempts,

  /// 422 `not_found`: telefone/nome sem correspondência.
  notFound,

  /// 403 `not_scheduled` / 422 `not_today`: fora do turno.
  outOfShift,

  /// Qualquer outro erro.
  other,
}

/// Classifica o erro pela combinação de status e `code` do contrato.
MyCartFailureKind classifyMyCartFailure(int? status, String? code) {
  switch (code) {
    case 'token_invalid':
      return MyCartFailureKind.tokenInvalid;
    case 'unauthenticated':
      return MyCartFailureKind.unauthenticated;
    case 'not_linked':
      return MyCartFailureKind.notLinked;
    case 'access_lost':
      return MyCartFailureKind.accessLost;
    case 'account_pending':
      return MyCartFailureKind.accountPending;
    case 'too_many_attempts':
      return MyCartFailureKind.tooManyAttempts;
    case 'not_scheduled':
    case 'not_today':
      return MyCartFailureKind.outOfShift;
    case 'not_found':
      return status == 404
          ? MyCartFailureKind.other
          : MyCartFailureKind.notFound;
  }
  if (status == 401) return MyCartFailureKind.unauthenticated;
  if (status == 429) return MyCartFailureKind.tooManyAttempts;
  return MyCartFailureKind.other;
}

class MyCartCongregation {
  const MyCartCongregation({required this.id, this.name = '', this.slug});

  factory MyCartCongregation.fromJson(Map<String, dynamic> json) =>
      MyCartCongregation(
        id: _int(json['id']),
        name: _text(json['name']) ?? 'Congregação',
        slug: _text(json['slug']),
      );

  final int id;
  final String name;
  final String? slug;
}

/// Resposta de `POST /access`: ou um token, ou a lista para escolher.
class MyCartAccessResult {
  const MyCartAccessResult({
    required this.status,
    this.token,
    this.expiresAt,
    this.firstName,
    this.congregation,
    this.congregations = const [],
  });

  factory MyCartAccessResult.fromJson(Map<String, dynamic> json) {
    final congregation = json['congregation'];
    return MyCartAccessResult(
      status: _text(json['status']) ?? '',
      token: _text(json['token']),
      expiresAt: _text(json['expires_at']),
      firstName: _text(_map(json['person'])['first_name']),
      congregation: congregation is Map
          ? MyCartCongregation.fromJson(Map<String, dynamic>.from(congregation))
          : null,
      congregations: _maps(json['congregations'])
          .map(MyCartCongregation.fromJson)
          .toList(growable: false),
    );
  }

  final String status;
  final String? token;
  final String? expiresAt;
  final String? firstName;
  final MyCartCongregation? congregation;
  final List<MyCartCongregation> congregations;

  /// Token `mcd_` válido recebido.
  bool get isOk =>
      status == 'ok' && token != null && token!.startsWith(myCartTokenPrefix);

  /// O telefone existe em mais de uma congregação: repetir com a escolhida.
  bool get needsCongregation =>
      status == 'choose_congregation' && congregations.isNotEmpty;
}

/// Resposta de `POST /link` e `DELETE /link`.
class MyCartLinkResult {
  const MyCartLinkResult({
    required this.linked,
    this.firstName,
    this.congregation,
  });

  factory MyCartLinkResult.fromJson(Map<String, dynamic> json) {
    final congregation = json['congregation'];
    return MyCartLinkResult(
      linked: json['linked'] == true,
      firstName: _text(_map(json['person'])['first_name']),
      congregation: congregation is Map
          ? MyCartCongregation.fromJson(Map<String, dynamic>.from(congregation))
          : null,
    );
  }

  final bool linked;
  final String? firstName;
  final MyCartCongregation? congregation;
}

class MyCartSpot {
  const MyCartSpot({
    required this.id,
    this.name = '',
    this.address,
    this.lat,
    this.lng,
  });

  factory MyCartSpot.fromJson(Map<String, dynamic> json) => MyCartSpot(
    id: _int(json['id']),
    name: _text(json['name']) ?? 'Ponto do carrinho',
    address: _text(json['address']),
    lat: json['lat'] is num ? (json['lat'] as num).toDouble() : null,
    lng: json['lng'] is num ? (json['lng'] as num).toDouble() : null,
  );

  final int id;
  final String name;
  final String? address;

  /// Posição do ponto, quando o servidor a envia.
  final double? lat;
  final double? lng;

  bool get hasPosition => lat != null && lng != null;
}

/// Resposta de presença do próprio turno: `answer` é `presente`, `falta`,
/// `sem_trabalho` ou nulo (ainda sem resposta).
class MyCartPresence {
  const MyCartPresence({this.canAnswer = false, this.answer, this.label = ''});

  factory MyCartPresence.fromJson(Map<String, dynamic> json) => MyCartPresence(
    canAnswer: json['can_answer'] == true,
    answer: _text(json['answer']),
    label: _text(json['label']) ?? '',
  );

  final bool canAnswer;
  final String? answer;
  final String label;
}

/// Turno já iniciado, sem resposta de presença (`to_confirm`).
class MyCartToConfirm {
  const MyCartToConfirm({
    required this.shiftId,
    this.date = '',
    this.start,
    this.end,
    this.spot,
    this.presence = const MyCartPresence(),
  });

  factory MyCartToConfirm.fromJson(Map<String, dynamic> json) =>
      MyCartToConfirm(
        shiftId: _int(json['shift_id']),
        date: _text(json['date']) ?? '',
        start: _text(json['start']),
        end: _text(json['end']),
        spot: json['spot'] is Map
            ? MyCartSpot.fromJson(_map(json['spot']))
            : null,
        presence: MyCartPresence.fromJson(_map(json['presence'])),
      );

  final int shiftId;
  final String date;
  final String? start;
  final String? end;
  final MyCartSpot? spot;
  final MyCartPresence presence;

  /// "sex, 25 dez · 08:30–10:30".
  String get whenLabel {
    final parsed = parseIsoDate(date);
    final range = [?start, ?end].join('–');
    return [
      if (parsed != null) shortDateLabel(parsed) else date,
      if (range.isNotEmpty) range,
    ].join(' · ');
  }
}

/// Ausência avisada pela pessoa ("Vou estar ausente").
class MyCartAbsence {
  const MyCartAbsence({
    required this.id,
    this.from = '',
    this.to = '',
    this.label = '',
    this.reason,
  });

  factory MyCartAbsence.fromJson(Map<String, dynamic> json) => MyCartAbsence(
    id: _int(json['id']),
    from: _text(json['from']) ?? '',
    to: _text(json['to']) ?? '',
    label: _text(json['label']) ?? '',
    reason: _text(json['reason']),
  );

  final int id;
  final String from;
  final String to;
  final String label;
  final String? reason;

  /// "25/12" ou "25/12 a 28/12".
  String get periodLabel {
    if (label.isNotEmpty) return label;
    String br(String iso) {
      final d = parseIsoDate(iso);
      return d == null
          ? iso
          : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    }

    return from == to || to.isEmpty ? br(from) : '${br(from)} a ${br(to)}';
  }
}

/// Resposta de `POST /my-cart/absences` (201).
class MyCartAbsenceResult {
  const MyCartAbsenceResult({
    this.message,
    this.released = 0,
    this.absences = const [],
  });

  factory MyCartAbsenceResult.fromJson(Map<String, dynamic> json) =>
      MyCartAbsenceResult(
        message: _text(json['message']),
        released: _int(json['released']),
        absences: _maps(json['absences'])
            .map(MyCartAbsence.fromJson)
            .toList(growable: false),
      );

  final String? message;
  final int released;
  final List<MyCartAbsence> absences;
}

/// 409 `needs_confirm`: há turnos marcados no período; nada foi gravado.
class MyCartAbsenceNeedsConfirm implements Exception {
  const MyCartAbsenceNeedsConfirm(this.shifts, [this.message]);

  factory MyCartAbsenceNeedsConfirm.fromJson(Map<String, dynamic> json) =>
      MyCartAbsenceNeedsConfirm(
        (json['shifts'] as List? ?? const []).whereType<String>().toList(
          growable: false,
        ),
        _text(json['message']),
      );

  final List<String> shifts;
  final String? message;
}

class MyCartUpcoming {
  const MyCartUpcoming({required this.date, this.start, this.end, this.spot});

  factory MyCartUpcoming.fromJson(Map<String, dynamic> json) => MyCartUpcoming(
    date: _text(json['date']) ?? '',
    start: _text(json['start']),
    end: _text(json['end']),
    spot: json['spot'] is Map ? MyCartSpot.fromJson(_map(json['spot'])) : null,
  );

  final String date;
  final String? start;
  final String? end;
  final MyCartSpot? spot;
}

class MyCartShiftPerson {
  const MyCartShiftPerson({this.firstName, this.me = false});

  factory MyCartShiftPerson.fromJson(Map<String, dynamic> json) =>
      MyCartShiftPerson(
        firstName: _text(json['first_name']),
        me: json['me'] == true,
      );

  final String? firstName;
  final bool me;
}

class MyCartShift {
  const MyCartShift({
    this.spot,
    this.start,
    this.end,
    this.finished = false,
    this.mine = false,
    this.canRegister = false,
    this.deliveriesCount = 0,
    this.shiftId,
    this.presence,
    this.people = const [],
  });

  factory MyCartShift.fromJson(Map<String, dynamic> json) => MyCartShift(
    spot: json['spot'] is Map ? MyCartSpot.fromJson(_map(json['spot'])) : null,
    start: _text(json['start']),
    end: _text(json['end']),
    finished: json['finished'] == true,
    mine: json['mine'] == true,
    canRegister: json['can_register'] == true,
    deliveriesCount: _int(json['deliveries_count']),
    shiftId: _intOrNull(json['shift_id']),
    presence: json['presence'] is Map
        ? MyCartPresence.fromJson(_map(json['presence']))
        : null,
    people: _maps(json['people'])
        .map(MyCartShiftPerson.fromJson)
        .toList(growable: false),
  );

  final MyCartSpot? spot;
  final String? start;
  final String? end;
  final bool finished;
  final bool mine;
  final bool canRegister;
  final int deliveriesCount;

  /// Id do turno da própria pessoa (para a presença); nulo nos de outros.
  final int? shiftId;

  /// Presença do próprio turno; nula nos turnos de outras pessoas.
  final MyCartPresence? presence;
  final List<MyCartShiftPerson> people;

  /// Companhia: todos os primeiros nomes, menos o da própria pessoa.
  List<String> get companions => people
      .where((person) => !person.me)
      .map((person) => person.firstName ?? 'Sem nome')
      .toList(growable: false);

  bool get includesMe => people.any((person) => person.me);
}

/// `GET /my-cart`: o dia (hoje ou o pedido) da pessoa.
class MyCartDay {
  const MyCartDay({
    this.via = 'token',
    this.firstName,
    this.congregation,
    this.today = '',
    this.date = '',
    this.isToday = false,
    this.previousDate,
    this.nextDate,
    this.holiday,
    this.upcoming = const [],
    this.shifts = const [],
    this.toConfirm = const [],
    this.absences = const [],
    this.canReportAbsence = false,
  });

  factory MyCartDay.fromJson(Map<String, dynamic> json) => MyCartDay(
    via: _text(json['via']) ?? 'token',
    firstName: _text(_map(json['person'])['first_name']),
    congregation: json['congregation'] is Map
        ? MyCartCongregation.fromJson(_map(json['congregation']))
        : null,
    today: _text(json['today']) ?? '',
    date: _text(json['date']) ?? '',
    isToday: json['is_today'] == true,
    previousDate: _text(json['previous_date']),
    nextDate: _text(json['next_date']),
    holiday: _text(json['holiday']),
    upcoming: _maps(json['upcoming'])
        .map(MyCartUpcoming.fromJson)
        .toList(growable: false),
    shifts: _maps(json['shifts'])
        .map(MyCartShift.fromJson)
        .toList(growable: false),
    toConfirm: _maps(json['to_confirm'])
        .map(MyCartToConfirm.fromJson)
        .toList(growable: false),
    absences: _maps(json['absences'])
        .map(MyCartAbsence.fromJson)
        .toList(growable: false),
    canReportAbsence: json['can_report_absence'] == true,
  );

  /// `token` (acesso só por telefone) ou `account` (conta ligada).
  final String via;
  final String? firstName;
  final MyCartCongregation? congregation;
  final String today;
  final String date;
  final bool isToday;
  final String? previousDate;
  final String? nextDate;
  final String? holiday;
  final List<MyCartUpcoming> upcoming;
  final List<MyCartShift> shifts;

  /// Turnos passados sem resposta de presença.
  final List<MyCartToConfirm> toConfirm;
  final List<MyCartAbsence> absences;

  /// Só quem tem petição aprovada pode avisar ausência.
  final bool canReportAbsence;

  bool get viaAccount => via == 'account';

  /// "quarta-feira, 11 de novembro de 2026" (ou a data crua se inválida).
  String get dateLabel {
    final parsed = parseIsoDate(date);
    return parsed == null ? date : longDateLabel(parsed);
  }
}

class MyCartCatalogItem {
  const MyCartCatalogItem({
    required this.key,
    this.title = '',
    this.code,
    this.type,
    this.cover,
  });

  factory MyCartCatalogItem.fromJson(Map<String, dynamic> json) =>
      MyCartCatalogItem(
        key: _text(json['key']) ?? '',
        title: _text(json['title']) ?? 'Publicação',
        code: _text(json['code']),
        type: _text(json['type']),
        cover: _text(json['cover']),
      );

  final String key;
  final String title;
  final String? code;
  final String? type;
  final String? cover;
}

class MyCartPointShift {
  const MyCartPointShift({this.start, this.end, this.inProgress = false});

  factory MyCartPointShift.fromJson(Map<String, dynamic> json) =>
      MyCartPointShift(
        start: _text(json['start']),
        end: _text(json['end']),
        inProgress: json['in_progress'] == true,
      );

  final String? start;
  final String? end;
  final bool inProgress;
}

class MyCartDelivery {
  const MyCartDelivery({
    required this.id,
    this.spotId,
    this.date,
    this.publication = '',
    this.title = '',
    this.quantity = 0,
    this.note,
    this.registeredBy,
    this.canEdit = false,
    this.createdAt,
  });

  factory MyCartDelivery.fromJson(Map<String, dynamic> json) => MyCartDelivery(
    id: _int(json['id']),
    spotId: _intOrNull(json['spot_id']),
    date: _text(json['date']),
    publication: _text(json['publication']) ?? '',
    title: _text(json['title']) ?? 'Publicação',
    quantity: _int(json['quantity']),
    note: _text(json['note']),
    registeredBy: _text(json['registered_by']),
    canEdit: json['can_edit'] == true,
    createdAt: _text(json['created_at']),
  );

  final int id;
  final int? spotId;
  final String? date;
  final String publication;
  final String title;
  final int quantity;
  final String? note;
  final String? registeredBy;
  final bool canEdit;
  final String? createdAt;
}

/// `GET /my-cart/points/{point}`: catálogo e entregas do ponto no dia.
class MyCartPoint {
  const MyCartPoint({
    this.date = '',
    this.spot,
    this.shifts = const [],
    this.catalog = const [],
    this.deliveries = const [],
  });

  factory MyCartPoint.fromJson(Map<String, dynamic> json) => MyCartPoint(
    date: _text(json['date']) ?? '',
    spot: json['spot'] is Map ? MyCartSpot.fromJson(_map(json['spot'])) : null,
    shifts: _maps(json['shifts'])
        .map(MyCartPointShift.fromJson)
        .toList(growable: false),
    catalog: _maps(json['catalog'])
        .map(MyCartCatalogItem.fromJson)
        .toList(growable: false),
    deliveries: _maps(json['deliveries'])
        .map(MyCartDelivery.fromJson)
        .toList(growable: false),
  );

  final String date;
  final MyCartSpot? spot;
  final List<MyCartPointShift> shifts;
  final List<MyCartCatalogItem> catalog;
  final List<MyCartDelivery> deliveries;

  /// Total de itens entregues no dia.
  int get totalQuantity =>
      deliveries.fold(0, (sum, delivery) => sum + delivery.quantity);
}

/// Resumo do `bootstrap` (`my_cart_day`) para o cartão do Início.
class MyCartDaySummary {
  const MyCartDaySummary({
    this.firstName,
    this.hasShiftToday = false,
    this.nextShift,
  });

  factory MyCartDaySummary.fromJson(Map<String, dynamic> json) {
    final next = json['next_shift'];
    return MyCartDaySummary(
      firstName: _text(json['first_name']),
      hasShiftToday: json['has_shift_today'] == true,
      nextShift: next is Map
          ? MyCartNextShift.fromJson(Map<String, dynamic>.from(next))
          : null,
    );
  }

  final String? firstName;
  final bool hasShiftToday;
  final MyCartNextShift? nextShift;

  /// Linha do cartão: o que a pessoa mais precisa saber agora.
  String get subtitle {
    if (hasShiftToday) return 'Você tem turno hoje';
    final next = nextShift;
    if (next != null) return 'Próximo turno: ${next.label}';
    return 'Sem turnos marcados';
  }
}

class MyCartNextShift {
  const MyCartNextShift({this.date, this.start, this.end, this.spot});

  factory MyCartNextShift.fromJson(Map<String, dynamic> json) {
    final spot = json['spot'];
    return MyCartNextShift(
      date: _text(json['date']),
      start: _text(json['start']),
      end: _text(json['end']),
      // O ponto pode vir como texto ou como {id, name}.
      spot: spot is Map ? _text(spot['name']) : _text(spot),
    );
  }

  final String? date;
  final String? start;
  final String? end;
  final String? spot;

  /// "qui, 12 nov · 09:00 · Praça Central".
  String get label {
    final parsed = parseIsoDate(date);
    final parts = <String>[
      if (parsed != null) shortDateLabel(parsed) else ?date,
      ?start,
      ?spot,
    ];
    return parts.join(' · ');
  }
}

/// Decisão do ícone "Meu dia no carrinho": só quando o servidor diz que a
/// pessoa participa (conta ligada ou escalada) em `has_my_cart_day`.
bool showMyCartDayEntry({required bool hasMyCartDay}) => hasMyCartDay;

/// Texto de "N entregas" no turno.
String deliveriesLabel(int count) => switch (count) {
  0 => 'Sem entregas',
  1 => '1 entrega',
  _ => '$count entregas',
};

/// URL absoluta da capa; aceita caminho relativo ao servidor.
String? resolveCoverUrl(String? cover, String apiBaseUrl) {
  if (cover == null || cover.isEmpty) return null;
  if (cover.startsWith('http://') || cover.startsWith('https://')) return cover;
  if (cover.startsWith('/')) {
    final base = Uri.tryParse(apiBaseUrl);
    if (base == null || !base.hasAuthority) return null;
    return '${base.scheme}://${base.authority}$cover';
  }
  return null;
}
