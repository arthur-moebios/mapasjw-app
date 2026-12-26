/// Modelos de consulta do carrinho (calendário de turnos e minhas inscrições).
/// Somente leitura: o servidor (Laravel) é a fonte dos dados.
library;

int? _intOrNull(Object? value) => value is num ? value.toInt() : null;

int _int(Object? value) => value is num ? value.toInt() : 0;

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

List<Map<String, dynamic>> _maps(Object? value) => (value as List? ?? const [])
    .whereType<Map>()
    .map(Map<String, dynamic>.from)
    .toList(growable: false);

class CartSpot {
  const CartSpot({required this.id, this.name = '', this.type});

  factory CartSpot.fromJson(Map<String, dynamic> json) => CartSpot(
    id: _int(json['id']),
    name: _text(json['name']) ?? 'Ponto',
    type: _text(json['type']),
  );

  final int id;
  final String name;
  final String? type;
}

class CartPerson {
  const CartPerson({
    this.firstName,
    this.role,
    this.freeTime = false,
    this.start,
    this.end,
    this.partner,
  });

  factory CartPerson.fromJson(Map<String, dynamic> json) => CartPerson(
    firstName: _text(json['first_name']),
    role: _text(json['role']),
    freeTime: json['free_time'] == true,
    start: _text(json['start']),
    end: _text(json['end']),
    partner: _text(json['partner']),
  );

  final String? firstName;
  final String? role;
  final bool freeTime;
  final String? start;
  final String? end;

  /// Quem trabalha em dupla com esta pessoa (ausente em servidor antigo).
  final String? partner;
}

class CartShift {
  const CartShift({
    required this.key,
    this.spotId,
    this.spot = '',
    this.type,
    this.weekday,
    this.date,
    this.start,
    this.end,
    this.capacity = 0,
    this.occupied = 0,
    this.openSlots = 0,
    this.state = 'livre',
    this.pending = 0,
    this.holiday,
    this.womenOnly = 0,
    this.people = const [],
  });

  factory CartShift.fromJson(Map<String, dynamic> json) => CartShift(
    key: _text(json['key']) ?? '',
    spotId: _intOrNull(json['spot_id']),
    spot: _text(json['spot']) ?? '',
    type: _text(json['type']),
    weekday:
        _text(json['weekday']) ??
        (json['weekday'] is num ? '${json['weekday']}' : null),
    date: _text(json['date']),
    start: _text(json['start']),
    end: _text(json['end']),
    capacity: _int(json['capacity']),
    occupied: _int(json['occupied']),
    openSlots: _int(json['open_slots']),
    state: _text(json['state']) ?? 'livre',
    pending: _int(json['pending']),
    holiday: _text(json['holiday']),
    womenOnly: _int(json['women_only']),
    people: _maps(json['people'])
        .map(CartPerson.fromJson)
        .toList(growable: false),
  );

  final String key;
  final int? spotId;
  final String spot;

  /// `tpl` ou `tpe`.
  final String? type;
  final String? weekday;
  final String? date;
  final String? start;
  final String? end;
  final int capacity;
  final int occupied;
  final int openSlots;

  /// `livre`, `parcial`, `cheio` ou `buraco`.
  final String state;
  final int pending;

  /// Nome do feriado (ausente em servidor antigo).
  final String? holiday;

  /// Nº de pessoas quando todas são mulheres de sexo conhecido; 0 no resto e
  /// quando o servidor é antigo e não envia o campo.
  final int womenOnly;
  final List<CartPerson> people;
}

/// Selo do turno só com mulheres: "2 mulheres" ou "sozinha".
String womenOnlyLabel(int count) => count <= 1 ? 'sozinha' : '$count mulheres';

/// Turnos só com mulheres nos dias do período (só dias do mês exibido).
int countWomenOnlyShifts(Iterable<CartDay> days) => days
    .where((day) => day.inMonth)
    .fold(
      0,
      (sum, day) => sum + day.shifts.where((s) => s.womenOnly > 0).length,
    );

/// A chave "Só mulheres" (liga/desliga) e o recorte "Mostrar só esses".
///
/// Desligada, nada muda na tela: nem destaque, nem contagem, nem recorte.
class WomenOnlyView {
  const WomenOnlyView({this.enabled = false, this.onlyThose = false});

  final bool enabled;
  final bool onlyThose;

  /// Desligar a chave também desfaz o recorte.
  WomenOnlyView withEnabled(bool value) =>
      WomenOnlyView(enabled: value, onlyThose: value && onlyThose);

  WomenOnlyView withOnlyThose(bool value) =>
      WomenOnlyView(enabled: enabled, onlyThose: enabled && value);

  /// O turno ganha destaque roxo e selo.
  bool highlights(CartShift shift) => enabled && shift.womenOnly > 0;

  /// O turno aparece na lista (com o recorte, só os destacados).
  bool shows(CartShift shift) => !(enabled && onlyThose) || shift.womenOnly > 0;
}

class CartDay {
  const CartDay({
    required this.date,
    this.inMonth = true,
    this.today = false,
    this.past = false,
    this.openSlots = 0,
    this.holiday,
    this.opensAt,
    this.shifts = const [],
    int? filledOverride,
    int? totalOverride,
  }) : _filled = filledOverride,
       _total = totalOverride;

  factory CartDay.fromJson(Map<String, dynamic> json) => CartDay(
    date: _text(json['date']) ?? '',
    inMonth: json['in_month'] != false,
    today: json['today'] == true,
    past: json['past'] == true,
    openSlots: _int(json['open_slots']),
    holiday: _text(json['holiday']),
    opensAt: _text(json['opens_at']),
    shifts: _maps(json['shifts'])
        .map(CartShift.fromJson)
        .toList(growable: false),
  );

  final String date;
  final bool inMonth;
  final bool today;
  final bool past;
  final int openSlots;
  final String? holiday;

  /// Data (YYYY-MM-DD) em que o dia passa a aceitar marcações, quando ainda
  /// está além da janela.
  final String? opensAt;
  final List<CartShift> shifts;

  /// Vagas preenchidas e total do dia, somados dos turnos.
  int get filled => _filled ?? shifts.fold(0, (sum, s) => sum + s.occupied);
  int get total => _total ?? shifts.fold(0, (sum, s) => sum + s.capacity);
  final int? _filled;
  final int? _total;

  /// Mesmo dia com outra lista de turnos (usado pela busca).
  CartDay withShifts(List<CartShift> list) => CartDay(
    date: date,
    inMonth: inMonth,
    today: today,
    past: past,
    openSlots: openSlots,
    holiday: holiday,
    opensAt: opensAt,
    shifts: list,
    filledOverride: filled,
    totalOverride: total,
  );
}

class CartCalendar {
  const CartCalendar({
    required this.month,
    this.previousMonth,
    this.nextMonth,
    this.isCurrentMonth = false,
    this.filteredSpotId,
    this.hasShifts = false,
    this.spots = const [],
    this.days = const [],
  });

  factory CartCalendar.fromJson(Map<String, dynamic> json) => CartCalendar(
    month: _text(json['month']) ?? '',
    previousMonth: _text(json['previous_month']),
    nextMonth: _text(json['next_month']),
    isCurrentMonth: json['is_current_month'] == true,
    filteredSpotId: _intOrNull(json['filtered_spot_id']),
    hasShifts: json['has_shifts'] == true,
    spots: _maps(json['spots']).map(CartSpot.fromJson).toList(growable: false),
    days: _maps(json['days']).map(CartDay.fromJson).toList(growable: false),
  );

  final String month;
  final String? previousMonth;
  final String? nextMonth;
  final bool isCurrentMonth;
  final int? filteredSpotId;
  final bool hasShifts;
  final List<CartSpot> spots;
  final List<CartDay> days;
}

class CartSignup {
  const CartSignup({
    required this.id,
    this.status = 'pendente',
    this.role,
    this.weekly = false,
    this.date,
    this.weekday,
    this.start,
    this.end,
    this.spot,
    this.partner,
    this.holiday,
  });

  factory CartSignup.fromJson(Map<String, dynamic> json) {
    final spot = json['spot'];
    return CartSignup(
      id: _int(json['id']),
      status: _text(json['status']) ?? 'pendente',
      role: _text(json['role']),
      weekly: json['weekly'] == true,
      date: _text(json['date']),
      weekday:
          _text(json['weekday']) ??
          (json['weekday'] is num ? '${json['weekday']}' : null),
      start: _text(json['start']),
      end: _text(json['end']),
      spot: spot is Map
          ? CartSignupSpot.fromJson(Map<String, dynamic>.from(spot))
          : null,
      partner: _text(json['partner']),
      holiday: _text(json['holiday']),
    );
  }

  final int id;

  /// `pendente`, `aprovada` ou `recusada`.
  final String status;
  final String? role;
  final bool weekly;
  final String? date;
  final String? weekday;
  final String? start;
  final String? end;
  final CartSignupSpot? spot;
  final String? partner;
  final String? holiday;

  /// "Toda segunda", "Toda semana" ou a data, no texto da lista.
  String get whenLabel {
    if (!weekly) return '';
    final name = weekdayName(weekday);
    return name == null ? 'Toda semana' : 'Toda $name';
  }
}

const _weekdayNames = [
  'domingo',
  'segunda',
  'terça',
  'quarta',
  'quinta',
  'sexta',
  'sábado',
];

/// Dia da semana por extenso curto: 0 (domingo) a 6, ou o texto do servidor
/// ("segunda-feira" vira "segunda").
String? weekdayName(String? raw) {
  if (raw == null) return null;
  final index = int.tryParse(raw);
  if (index != null) {
    return index >= 0 && index < 7 ? _weekdayNames[index] : null;
  }
  return raw.toLowerCase().replaceAll('-feira', '').trim();
}

class CartSignupSpot {
  const CartSignupSpot({
    required this.id,
    this.name = '',
    this.address,
    this.type,
  });

  factory CartSignupSpot.fromJson(Map<String, dynamic> json) => CartSignupSpot(
    id: _int(json['id']),
    name: _text(json['name']) ?? 'Ponto',
    address: _text(json['address']),
    type: _text(json['type']),
  );

  final int id;
  final String name;
  final String? address;
  final String? type;
}

class CartMySignups {
  const CartMySignups({this.linked = false, this.signups = const []});

  factory CartMySignups.fromJson(Map<String, dynamic> json) => CartMySignups(
    linked: json['linked'] == true,
    signups: _maps(json['signups'])
        .map(CartSignup.fromJson)
        .toList(growable: false),
  );

  final bool linked;
  final List<CartSignup> signups;
}

// ---------------------------------------------------------------------------
// Designar por dia (somente quem pode gerir o carrinho).
// ---------------------------------------------------------------------------

class AssignDaySummary {
  const AssignDaySummary({
    required this.date,
    this.filled = 0,
    this.total = 0,
    this.holiday,
  });

  factory AssignDaySummary.fromJson(Map<String, dynamic> json) =>
      AssignDaySummary(
        date: _text(json['date']) ?? '',
        filled: _int(json['filled']),
        total: _int(json['total']),
        holiday: _text(json['holiday']),
      );

  final String date;
  final int filled;
  final int total;
  final String? holiday;
}

class AssignSeat {
  const AssignSeat({
    required this.signupId,
    this.petitionId,
    this.name = '',
    this.initials = '',
    this.partner,
    this.reminder,
  });

  factory AssignSeat.fromJson(Map<String, dynamic> json) => AssignSeat(
    signupId: _int(json['signup_id']),
    petitionId: _intOrNull(json['petition_id']),
    name: _text(json['name']) ?? '',
    initials: _text(json['initials']) ?? '',
    partner: _text(json['partner']),
    reminder: json['reminder'] is Map
        ? AssignReminder.fromJson(
            Map<String, dynamic>.from(json['reminder'] as Map),
          )
        : null,
  );

  /// Lembrete por WhatsApp; nulo se o servidor não mandou (turno passado, sem
  /// petição ou servidor antigo).
  final AssignReminder? reminder;
  final int signupId;
  final int? petitionId;
  final String name;
  final String initials;
  final String? partner;
}

class AssignReminder {
  const AssignReminder({this.url, this.text = '', this.reason});

  factory AssignReminder.fromJson(Map<String, dynamic> json) => AssignReminder(
    url: _text(json['url']),
    text: _text(json['text']) ?? '',
    reason: _text(json['reason']),
  );

  /// `https://wa.me/...` pronto; nulo quando não há número.
  final String? url;
  final String text;
  final String? reason;

  bool get canSend => url != null;
}

class AssignShift {
  const AssignShift({
    required this.spotId,
    this.spot = '',
    this.start = '',
    this.end = '',
    this.capacity = 0,
    this.occupied = 0,
    this.openSlots = 0,
    this.past = false,
    this.seats = const [],
  });

  factory AssignShift.fromJson(Map<String, dynamic> json) => AssignShift(
    spotId: _int(json['spot_id']),
    spot: _text(json['spot']) ?? '',
    start: _text(json['start']) ?? '',
    end: _text(json['end']) ?? '',
    capacity: _int(json['capacity']),
    occupied: _int(json['occupied']),
    openSlots: _int(json['open_slots']),
    past: json['past'] == true,
    seats: _maps(json['seats'])
        .map(AssignSeat.fromJson)
        .toList(growable: false),
  );

  final int spotId;
  final String spot;
  final String start;
  final String end;
  final int capacity;
  final int occupied;
  final int openSlots;
  final bool past;
  final List<AssignSeat> seats;
}

class AssignGroup {
  const AssignGroup({this.start = '', this.end = '', this.shifts = const []});

  factory AssignGroup.fromJson(Map<String, dynamic> json) => AssignGroup(
    start: _text(json['start']) ?? '',
    end: _text(json['end']) ?? '',
    shifts: _maps(json['shifts'])
        .map(AssignShift.fromJson)
        .toList(growable: false),
  );

  final String start;
  final String end;
  final List<AssignShift> shifts;
}

class AssignDay {
  const AssignDay({
    required this.date,
    this.holiday,
    this.filled = 0,
    this.total = 0,
    this.groups = const [],
  });

  factory AssignDay.fromJson(Map<String, dynamic> json) => AssignDay(
    date: _text(json['date']) ?? '',
    holiday: _text(json['holiday']),
    filled: _int(json['filled']),
    total: _int(json['total']),
    groups: _maps(json['groups'])
        .map(AssignGroup.fromJson)
        .toList(growable: false),
  );

  final String date;
  final String? holiday;
  final int filled;
  final int total;
  final List<AssignGroup> groups;
}

class AssignCandidate {
  const AssignCandidate({
    required this.id,
    this.name = '',
    this.initials = '',
    this.status = 'ok',
    this.reason,
    this.monthCount = 0,
    this.relation,
    this.suggested = false,
    this.confirm,
  });

  factory AssignCandidate.fromJson(Map<String, dynamic> json) =>
      AssignCandidate(
        id: _int(json['id']),
        name: _text(json['name']) ?? '',
        initials: _text(json['initials']) ?? '',
        status: _text(json['status']) ?? 'ok',
        reason: _text(json['reason']),
        monthCount: _int(json['month_count']),
        relation: _text(json['relation']),
        suggested: json['suggested'] == true,
        confirm: _text(json['confirm']),
      );

  final int id;
  final String name;
  final String initials;

  /// `ok`, `outside` (fora da disponibilidade) ou `blocked`.
  final String status;
  final String? reason;
  final int monthCount;

  /// `spouse`, `authorized`, `previous` ou nulo.
  final String? relation;
  final bool suggested;
  final String? confirm;

  bool get blocked => status == 'blocked';
}

/// Resposta de salvar/remover: o dia já atualizado.
class AssignResult {
  const AssignResult({this.message, this.warning, this.day});

  factory AssignResult.fromJson(Map<String, dynamic> json) => AssignResult(
    message: _text(json['message']),
    warning: _text(json['warning']),
    day: json['day'] is Map
        ? AssignDay.fromJson(Map<String, dynamic>.from(json['day'] as Map))
        : null,
  );

  final String? message;
  final String? warning;
  final AssignDay? day;
}

/// 409 `confirm_pair`: a dupla precisa de confirmação explícita.
class AssignNeedsConfirmation implements Exception {
  const AssignNeedsConfirmation(this.confirm);

  final String confirm;
}

/// 422 e outros erros com texto do servidor.
class AssignRejected implements Exception {
  const AssignRejected(this.message);

  final String message;

  @override
  String toString() => message;
}

const _weekdayAbbr = ['SEG', 'TER', 'QUA', 'QUI', 'SEX', 'SÁB', 'DOM'];

/// "SÁB" para o cabeçalho do dia.
String weekdayAbbr(DateTime date) => _weekdayAbbr[date.weekday - 1];

/// Minúsculas, sem acento: base da busca por nome.
String foldText(String value) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final out = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    final i = from.indexOf(char);
    out.write(i >= 0 ? to[i] : char);
  }
  return out.toString();
}

/// Todas as palavras da busca precisam aparecer no texto (sem acento).
bool matchesQuery(String query, String text) {
  final words = foldText(query)
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  final haystack = foldText(text);
  return words.every(haystack.contains);
}

/// Primeira letra de cada palavra em maiúscula; "da/de/do/das/dos/e" ficam
/// em minúscula. Nome todo em maiúsculas é rebaixado antes; o resto de um nome
/// misto não é mexido ("Joana teste" vira "Joana Teste").
String titleCaseName(String value) {
  const small = {'de', 'da', 'do', 'das', 'dos', 'e'};
  final letters = value.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
  if (letters.isEmpty) return value;
  final text = letters == letters.toUpperCase() ? value.toLowerCase() : value;
  final words = text.split(' ');
  return [
    for (var i = 0; i < words.length; i++)
      if (words[i].isEmpty)
        ''
      else if (i > 0 && small.contains(words[i].toLowerCase()))
        words[i].toLowerCase()
      else
        words[i][0].toUpperCase() + words[i].substring(1),
  ].join(' ');
}
