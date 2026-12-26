/// Dados e seleção do "Meu grupo" (contrato `GET /mobile/my-group`).
library;

import 'package:latlong2/latlong.dart';

import '../street_segment/segment_math.dart';
import '../street_work/work_models.dart';

class MyGroupOption {
  const MyGroupOption({
    required this.value,
    required this.label,
    this.detail,
    this.byOuting = false,
  });

  final String value;
  final String label;
  final String? detail;
  final bool byOuting;

  factory MyGroupOption.fromJson(Map<String, dynamic> json) => MyGroupOption(
    value: json['value'] as String? ?? '',
    label: json['label'] as String? ?? '',
    detail: json['detail'] as String?,
    byOuting: json['by_outing'] == true,
  );

  /// "Domingo, 20/12 · 09:00 · Praça".
  String get fullLabel =>
      (detail == null || detail!.isEmpty) ? label : '$label · $detail';
}

class MyGroupInfo {
  const MyGroupInfo(this.id, this.name);

  final int id;
  final String name;

  static MyGroupInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] as num?)?.toInt();
    return id == null
        ? null
        : MyGroupInfo(id, raw['name'] as String? ?? 'Grupo');
  }
}

class MyGroupSummary {
  const MyGroupSummary({
    this.streets = 0,
    this.here = 0,
    this.done = 0,
    this.cards = 0,
    this.completed = 0,
    this.percent = 0,
  });

  final int streets;
  final int here;
  final int done;
  final int cards;
  final int completed;
  final int percent;

  factory MyGroupSummary.fromJson(Object? raw) {
    final j = raw is Map ? raw : const {};
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return MyGroupSummary(
      streets: n('streets'),
      here: n('here'),
      done: n('done'),
      cards: n('cards'),
      completed: n('completed'),
      percent: n('percent'),
    );
  }
}

class MyGroupStreet {
  const MyGroupStreet({
    required this.name,
    required this.key,
    required this.lines,
    required this.visual,
    this.date,
    this.locked = false,
    this.partial = false,
    this.segments = const <WorkSegment>[],
  });

  final String name;
  final String key;
  final List<StreetLine> lines;
  final StreetVisual visual;
  final String? date;
  final bool locked;
  final bool partial;
  final List<WorkSegment> segments;

  factory MyGroupStreet.fromJson(Map<String, dynamic> json) {
    final name = json['name'] as String? ?? 'Sem nome';
    return MyGroupStreet(
      name: name,
      key: json['key'] as String? ?? name.toLowerCase(),
      lines: WorkSegment.parseLines(json['lines']),
      visual: switch (json['state']) {
        'here' => StreetVisual.here,
        'before' => StreetVisual.before,
        _ => StreetVisual.none,
      },
      date: json['date'] as String?,
      locked: json['locked'] == true,
      partial: json['partial'] == true,
      segments: (json['segments'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => WorkSegment.fromJson(Map<String, dynamic>.from(m)))
          .whereType<WorkSegment>()
          .toList(growable: false),
    );
  }
}

class MyGroupCard {
  const MyGroupCard({
    required this.id,
    required this.code,
    required this.name,
    required this.streets,
    this.completed = false,
    this.locked = false,
    this.missing = 0,
    this.note,
  });

  final int id;
  final String code;
  final String name;
  final bool completed;
  final bool locked;
  final int missing;
  final String? note;
  final List<MyGroupStreet> streets;

  factory MyGroupCard.fromJson(Map<String, dynamic> json) => MyGroupCard(
    id: (json['id'] as num).toInt(),
    code: json['code'] as String? ?? '',
    name: json['name'] as String? ?? '',
    completed: json['completed'] == true,
    locked: json['locked'] == true,
    missing: (json['missing'] as num?)?.toInt() ?? 0,
    note: json['note'] as String?,
    streets: (json['streets'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MyGroupStreet.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false),
  );
}

class MyGroupData {
  const MyGroupData({
    required this.groups,
    required this.group,
    required this.options,
    required this.selected,
    required this.summary,
    required this.cards,
  });

  final List<MyGroupInfo> groups;
  final MyGroupInfo? group;
  final List<MyGroupOption> options;
  final String selected;
  final MyGroupSummary summary;
  final List<MyGroupCard> cards;

  /// Com saída: os trechos "daqui" podem ser editados. Sem saída (só o dia),
  /// só se acrescenta.
  bool get withOuting => selected.startsWith('s:');

  MyGroupOption? get option {
    for (final o in options) {
      if (o.value == selected) return o;
    }
    return null;
  }

  factory MyGroupData.fromJson(Map<String, dynamic> json) => MyGroupData(
    groups: (json['groups'] as List? ?? const [])
        .map(MyGroupInfo.fromJson)
        .whereType<MyGroupInfo>()
        .toList(growable: false),
    group: MyGroupInfo.fromJson(json['group']),
    options: (json['options'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MyGroupOption.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false),
    selected: json['selected'] as String? ?? '',
    summary: MyGroupSummary.fromJson(json['summary']),
    cards: (json['cards'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MyGroupCard.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false),
  );
}

/// O que a pessoa marcou: ruas inteiras, trechos e observações por cartão.
class MyGroupSelection {
  MyGroupSelection(this.cards, {required bool withOuting}) {
    for (final card in cards) {
      final marked = <String, bool>{};
      final segs = <String, List<WorkSegment>>{};
      for (final s in card.streets) {
        marked[s.key] = s.visual == StreetVisual.here;
        // Com saída o conjunto enviado vira o da saída; sem saída só se acrescenta.
        segs[s.key] = withOuting
            ? s.segments.where((t) => t.here).toList()
            : <WorkSegment>[];
      }
      _marked[card.id] = marked;
      _segments[card.id] = segs;
      _initialMarked[card.id] = {...marked};
      _initialSegments[card.id] = {
        for (final e in segs.entries) e.key: _sig(e.value),
      };
      _initialNote[card.id] = (card.note ?? '').trim();
      _note[card.id] = _initialNote[card.id]!;
    }
  }

  final List<MyGroupCard> cards;
  final Map<int, Map<String, bool>> _marked = {};
  final Map<int, Map<String, List<WorkSegment>>> _segments = {};
  final Map<int, Map<String, bool>> _initialMarked = {};
  final Map<int, Map<String, String>> _initialSegments = {};
  final Map<int, String> _initialNote = {};
  final Map<int, String> _note = {};

  static String _sig(List<WorkSegment> list) =>
      list.map((s) => s.signature).join(';');

  bool isLocked(MyGroupCard card, MyGroupStreet street) =>
      card.locked || street.locked;

  bool isMarked(MyGroupCard card, MyGroupStreet street) =>
      _marked[card.id]?[street.key] ?? false;

  List<WorkSegment> segmentsOf(MyGroupCard card, MyGroupStreet street) =>
      _segments[card.id]?[street.key] ?? const <WorkSegment>[];

  String noteOf(MyGroupCard card) => _note[card.id] ?? '';

  void setNote(MyGroupCard card, String text) => _note[card.id] = text.trim();

  /// Marcar a rua inteira vence o trecho; desmarcar só desmarca.
  void toggle(MyGroupCard card, MyGroupStreet street) {
    if (isLocked(card, street)) return;
    final next = !isMarked(card, street);
    _marked[card.id]![street.key] = next;
    if (next) _segments[card.id]![street.key] = <WorkSegment>[];
  }

  bool canAddSegment(MyGroupCard card, MyGroupStreet street) =>
      !isLocked(card, street) &&
      segmentsOf(card, street).length < maxSegmentsPerStreet;

  void addSegment(MyGroupCard card, MyGroupStreet street, WorkSegment s) {
    if (!canAddSegment(card, street)) return;
    _marked[card.id]![street.key] = false;
    _segments[card.id]![street.key] = [...segmentsOf(card, street), s];
  }

  void removeSegment(MyGroupCard card, MyGroupStreet street, int index) {
    final list = [...segmentsOf(card, street)];
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    _segments[card.id]![street.key] = list;
  }

  /// Como a rua aparece agora: marcada vira "aqui"; desmarcar uma rua que era
  /// "daqui" a devolve a "não trabalhada".
  StreetVisual visualOf(MyGroupCard card, MyGroupStreet street) {
    if (isMarked(card, street)) return StreetVisual.here;
    return street.visual == StreetVisual.here
        ? StreetVisual.none
        : street.visual;
  }

  bool _streetChanged(MyGroupCard card, MyGroupStreet street) {
    if (isLocked(card, street)) return false;
    return (_marked[card.id]![street.key] ?? false) !=
            (_initialMarked[card.id]![street.key] ?? false) ||
        _sig(segmentsOf(card, street)) !=
            (_initialSegments[card.id]![street.key] ?? '');
  }

  bool cardChanged(MyGroupCard card) {
    if (card.locked) return false;
    if ((_note[card.id] ?? '') != (_initialNote[card.id] ?? '') &&
        card.streets.any(
          (s) => isMarked(card, s) || segmentsOf(card, s).isNotEmpty,
        )) {
      return true;
    }
    return card.streets.any((s) => _streetChanged(card, s));
  }

  List<MyGroupCard> get changedCards =>
      cards.where(cardChanged).toList(growable: false);

  bool get hasChanges => changedCards.isNotEmpty;

  /// Ruas "nesta saída" agora (inteiras ou só com trecho).
  int get hereCount {
    var n = 0;
    for (final card in cards) {
      for (final s in card.streets) {
        if (isMarked(card, s) || segmentsOf(card, s).isNotEmpty) n++;
      }
    }
    return n;
  }

  /// Ruas feitas (marcadas agora ou antes) e o total, como no site.
  ({int done, int total, int percent}) get progress {
    var done = 0;
    var total = 0;
    for (final card in cards) {
      for (final s in card.streets) {
        total++;
        if (isMarked(card, s) || s.visual == StreetVisual.before) done++;
      }
    }
    return (
      done: done,
      total: total,
      percent: total == 0 ? 0 : (done * 100 / total).round(),
    );
  }

  /// `items` do POST /mobile/my-group/work.
  List<Map<String, Object?>> payloadItems() {
    final items = <Map<String, Object?>>[];
    for (final card in changedCards) {
      final names = <String>[];
      final segs = <Map<String, Object?>>[];
      for (final s in card.streets) {
        if (isMarked(card, s)) names.add(s.name);
        for (final t in segmentsOf(card, s)) {
          segs.add(t.toPayload(s.name));
        }
      }
      final note = noteOf(card);
      items.add({
        'card_id': card.id,
        'streets': names,
        'segments': segs,
        if (note.isNotEmpty || note != (_initialNote[card.id] ?? ''))
          'note': note,
      });
    }
    return items;
  }
}

/// Ponto de partida do mapa.
LatLng centerOf(Iterable<MyGroupCard> cards) {
  final pts = [
    for (final c in cards)
      for (final s in c.streets)
        for (final l in s.lines) ...l,
  ];
  return pts.isEmpty ? const LatLng(-22.45, -43.1) : pts[pts.length ~/ 2];
}
