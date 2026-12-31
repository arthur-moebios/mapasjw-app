import 'package:latlong2/latlong.dart';

import '../features/street_segment/segment_math.dart';
import '../features/street_work/work_models.dart';

/// Rua de um cartão de rua, com as linhas para desenhar no mapa.
class OutingWorkStreet {
  const OutingWorkStreet({
    required this.name,
    required this.meters,
    required this.lines,
    this.worked = false,
    this.partial = false,
    this.segments = const <WorkSegment>[],
  });

  final String name;
  final int meters;
  final List<List<LatLng>> lines;

  /// Rua com trecho gravado no ciclo que ainda não a completa.
  final bool partial;

  /// Trechos já gravados no ciclo atual.
  final List<WorkSegment> segments;

  /// Rua já trabalhada neste ciclo do cartão (registro rápido de cartões em aberto).
  final bool worked;

  /// Chave de comparação: o servidor também ignora caixa e espaços repetidos.
  String get key => streetKey(name);

  factory OutingWorkStreet.fromJson(Map<String, dynamic> json) =>
      OutingWorkStreet(
        name: json['name'] as String? ?? 'Sem nome',
        meters: (json['meters'] as num?)?.toInt() ?? 0,
        worked: json['worked'] == true,
        partial: json['partial'] == true,
        segments: parseWorkSegments(json['segments']),
        lines: (json['lines'] as List? ?? const [])
            .whereType<List>()
            .map(
              (line) => line
                  .whereType<List>()
                  .where((point) => point.length >= 2)
                  .map(
                    (point) => LatLng(
                      (point[0] as num).toDouble(),
                      (point[1] as num).toDouble(),
                    ),
                  )
                  .toList(growable: false),
            )
            .where((line) => line.isNotEmpty)
            .toList(growable: false),
      );
}

List<WorkSegment> parseWorkSegments(Object? raw) => (raw as List? ?? const [])
    .whereType<Map>()
    .map((m) => WorkSegment.fromJson(Map<String, dynamic>.from(m)))
    .whereType<WorkSegment>()
    .toList(growable: false);

String streetKey(String name) {
  final collapsed = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  return (collapsed.isEmpty ? 'sem nome' : collapsed).toLowerCase();
}

/// Registro já salvo para a saída (permite editar).
class OutingWorkRecord {
  const OutingWorkRecord({
    required this.id,
    required this.date,
    required this.note,
    required this.streets,
    required this.completed,
    this.segments = const <String, List<WorkSegment>>{},
  });

  final int id;
  final String date;
  final String? note;
  final List<String> streets;

  /// Trechos deste registro, por chave da rua (`streetKey`).
  final Map<String, List<WorkSegment>> segments;

  /// A conclusão do cartão veio deste registro (desmarcar ruas reabre o cartão).
  final bool completed;

  factory OutingWorkRecord.fromJson(Map<String, dynamic> json) =>
      OutingWorkRecord(
        id: (json['id'] as num).toInt(),
        date: json['date'] as String? ?? '',
        note: json['note'] as String?,
        streets: (json['streets'] as List? ?? const [])
            .whereType<String>()
            .toList(growable: false),
        completed: json['completed'] == true,
        segments: _recordSegments(json['segments']),
      );

  static Map<String, List<WorkSegment>> _recordSegments(Object? raw) {
    final out = <String, List<WorkSegment>>{};
    for (final item in (raw as List? ?? const []).whereType<Map>()) {
      final map = Map<String, dynamic>.from(item);
      final segment = WorkSegment.fromJson(map);
      final street = map['street'] as String?;
      if (segment == null || street == null) continue;
      out.putIfAbsent(streetKey(street), () => <WorkSegment>[]).add(segment);
    }
    return out;
  }
}

class OutingWorkCandidate {
  const OutingWorkCandidate({
    required this.cardId,
    required this.code,
    required this.name,
    required this.streets,
    this.group,
    this.neighborhood,
    this.distanceKm,
    this.atCard = false,
    this.alreadyRegistered = false,
    this.entryPoint = false,
    this.likely = false,
    this.coverageState,
    this.lastWorkedAt,
    this.whereWorked,
    this.record,
  });

  final int cardId;
  final String code;
  final String name;
  final String? group;
  final String? neighborhood;
  final double? distanceKm;
  final bool atCard;
  final bool alreadyRegistered;
  final bool entryPoint;
  final bool likely;
  final String? coverageState;
  final String? lastWorkedAt;
  final String? whereWorked;
  final List<OutingWorkStreet> streets;
  final OutingWorkRecord? record;

  String get title => name.trim().isEmpty ? code : '$code · ${name.trim()}';

  /// O cartão já está concluído (por outro registro): marcar tudo não muda nada.
  bool get isCompleted => coverageState == 'concluido';

  factory OutingWorkCandidate.fromJson(Map<String, dynamic> json) {
    final record = json['record'];
    return OutingWorkCandidate(
      cardId: (json['card_id'] as num).toInt(),
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      group: json['group'] as String?,
      neighborhood: json['neighborhood'] as String?,
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      atCard: json['at_card'] == true,
      alreadyRegistered: json['already_registered'] == true,
      entryPoint: json['entry_point'] == true,
      likely: json['likely'] == true,
      coverageState: json['coverage_state'] as String?,
      lastWorkedAt: json['last_worked_at'] as String?,
      whereWorked: switch (json['where_worked']) {
        final String text => text,
        final List<dynamic> items =>
          items
              .whereType<String>()
              .where((line) => line.trim().isNotEmpty)
              .join('\n'),
        _ => null,
      },
      streets: (json['streets'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                OutingWorkStreet.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false),
      record: record is Map
          ? OutingWorkRecord.fromJson(Map<String, dynamic>.from(record))
          : null,
    );
  }
}

class OutingWorkData {
  const OutingWorkData({
    required this.outingId,
    required this.date,
    required this.candidates,
    this.locationName,
    this.locationPoint,
    this.noRecordNeeded = false,
    this.notice,
    this.awaitingMigration = false,
    this.cardStatus,
    this.completedAt,
    this.minDate,
  });

  final int outingId;
  final String date;
  final String? locationName;
  final LatLng? locationPoint;

  /// Saída online/informativa: só a situação da saída precisa ser marcada.
  final bool noRecordNeeded;
  final String? notice;
  final bool awaitingMigration;
  final List<OutingWorkCandidate> candidates;

  /// Só no registro rápido de um cartão: situação (`pendente`,
  /// `em_andamento`, `concluido`, `inatingivel`), quando concluiu e a primeira
  /// data aceita (dia seguinte ao fechamento). Nulos em servidor antigo.
  final String? cardStatus;
  final String? completedAt;
  final String? minDate;

  factory OutingWorkData.fromJson(Map<String, dynamic> json) {
    final outing = Map<String, dynamic>.from(
      json['outing'] as Map? ?? const {},
    );
    final location = outing['location'];
    LatLng? point;
    String? locationName;
    if (location is Map) {
      locationName = location['name'] as String?;
      final lat = (location['lat'] as num?)?.toDouble();
      final lng = (location['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) point = LatLng(lat, lng);
    }
    return OutingWorkData(
      outingId: (outing['id'] as num?)?.toInt() ?? 0,
      date: outing['date'] as String? ?? '',
      locationName: locationName,
      locationPoint: point,
      noRecordNeeded: json['no_record_needed'] == true,
      notice: json['notice'] as String?,
      awaitingMigration: json['awaiting_migration'] == true,
      cardStatus: json['card_status'] as String?,
      completedAt: json['completed_at'] as String?,
      minDate: json['min_date'] as String?,
      candidates: (json['candidates'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                OutingWorkCandidate.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false),
    );
  }
}

class OutingWorkResult {
  const OutingWorkResult({
    this.created = 0,
    this.updated = 0,
    this.removed = 0,
    this.completedCardIds = const [],
    this.reopenedCardIds = const [],
  });

  final int created;
  final int updated;
  final int removed;
  final List<int> completedCardIds;
  final List<int> reopenedCardIds;

  factory OutingWorkResult.fromJson(Map<String, dynamic> json) {
    List<int> ids(String key) => (json[key] as List? ?? const [])
        .whereType<num>()
        .map((id) => id.toInt())
        .toList(growable: false);
    return OutingWorkResult(
      created: (json['created'] as num?)?.toInt() ?? 0,
      updated: (json['updated'] as num?)?.toInt() ?? 0,
      removed: (json['removed'] as num?)?.toInt() ?? 0,
      completedCardIds: ids('completed_card_ids'),
      reopenedCardIds: ids('reopened_card_ids'),
    );
  }
}

/// Resultado de uma seleção sobre um cartão.
enum OutingWorkCoverage { none, partial, all }

/// Seleção de ruas por cartão (regra do web: todas as ruas conclui o cartão,
/// parcial só registra o dia; cartão sem ruas conhecidas nunca conclui).
/// Uma rua também pode ter só trechos (A → B), até [maxSegmentsPerStreet].
class OutingWorkSelection {
  OutingWorkSelection(this.candidates) {
    for (final candidate in candidates) {
      final saved = candidate.record?.streets.map(streetKey).toSet() ?? {};
      _chosen[candidate.cardId] = candidate.streets
          .map((street) => street.key)
          .where(saved.contains)
          .toSet();
      _initial[candidate.cardId] = {..._chosen[candidate.cardId]!};
      final segs = <String, List<WorkSegment>>{};
      for (final street in candidate.streets) {
        final mine = candidate.record?.segments[street.key];
        if (mine != null && mine.isNotEmpty) segs[street.key] = [...mine];
      }
      _segments[candidate.cardId] = segs;
      _initialSegments[candidate.cardId] = _signature(segs);
      _note[candidate.cardId] = (candidate.record?.note ?? '').trim();
      _initialNote[candidate.cardId] = _note[candidate.cardId]!;
    }
  }

  final List<OutingWorkCandidate> candidates;
  final Map<int, Set<String>> _chosen = {};
  final Map<int, Set<String>> _initial = {};
  final Map<int, Map<String, List<WorkSegment>>> _segments = {};
  final Map<int, String> _initialSegments = {};
  final Map<int, String> _note = {};
  final Map<int, String> _initialNote = {};

  static String _signature(Map<String, List<WorkSegment>> segs) {
    final keys = segs.keys.toList()..sort();
    return [
      for (final k in keys)
        if (segs[k]!.isNotEmpty)
          '$k=${segs[k]!.map((s) => s.signature).join(';')}',
    ].join('|');
  }

  bool isSelected(OutingWorkCandidate card, OutingWorkStreet street) =>
      _chosen[card.cardId]?.contains(street.key) ?? false;

  List<WorkSegment> segmentsOf(
    OutingWorkCandidate card,
    OutingWorkStreet street,
  ) => _segments[card.cardId]?[street.key] ?? const <WorkSegment>[];

  bool canAddSegment(OutingWorkCandidate card, OutingWorkStreet street) =>
      segmentsOf(card, street).length < maxSegmentsPerStreet;

  /// Rua marcada inteira ou com trecho: conta como "registrada agora".
  bool isWorkedNow(OutingWorkCandidate card, OutingWorkStreet street) =>
      isSelected(card, street) || segmentsOf(card, street).isNotEmpty;

  void addSegment(
    OutingWorkCandidate card,
    OutingWorkStreet street,
    WorkSegment segment,
  ) {
    if (!canAddSegment(card, street)) return;
    _chosen.putIfAbsent(card.cardId, () => <String>{}).remove(street.key);
    final segs = _segments.putIfAbsent(card.cardId, () => {});
    segs[street.key] = [...segmentsOf(card, street), segment];
  }

  void removeSegment(
    OutingWorkCandidate card,
    OutingWorkStreet street,
    int index,
  ) {
    final list = [...segmentsOf(card, street)];
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    _segments[card.cardId]![street.key] = list;
  }

  String noteOf(OutingWorkCandidate card) => _note[card.cardId] ?? '';

  void setNote(OutingWorkCandidate card, String text) =>
      _note[card.cardId] = text.trim();

  void toggleStreet(OutingWorkCandidate card, OutingWorkStreet street) {
    final set = _chosen.putIfAbsent(card.cardId, () => <String>{});
    if (!set.remove(street.key)) {
      set.add(street.key);
      // Rua inteira vence o trecho.
      _segments[card.cardId]?.remove(street.key);
    }
  }

  void setAll(OutingWorkCandidate card, bool selected) {
    final set = _chosen.putIfAbsent(card.cardId, () => <String>{});
    set.clear();
    if (selected) {
      set.addAll(card.streets.map((street) => street.key));
      _segments[card.cardId]?.clear();
    }
  }

  OutingWorkCoverage coverage(OutingWorkCandidate card) {
    final keys = card.streets.map((street) => street.key).toSet();
    final chosen = _chosen[card.cardId] ?? const <String>{};
    final marked = keys.where(chosen.contains).length;
    if (marked == 0) {
      return card.streets.any((s) => segmentsOf(card, s).isNotEmpty)
          ? OutingWorkCoverage.partial
          : OutingWorkCoverage.none;
    }
    return marked == keys.length
        ? OutingWorkCoverage.all
        : OutingWorkCoverage.partial;
  }

  /// Este salvamento concluirá o cartão (todas as ruas, e ainda não estava
  /// concluído por este mesmo registro nem por outro).
  bool willComplete(OutingWorkCandidate card) =>
      coverage(card) == OutingWorkCoverage.all &&
      !card.isCompleted &&
      !(card.record?.completed ?? false);

  /// Desmarcar ruas de um registro que concluiu o cartão o reabre.
  bool willReopen(OutingWorkCandidate card) =>
      (card.record?.completed ?? false) &&
      coverage(card) != OutingWorkCoverage.all;

  bool _hasAnything(OutingWorkCandidate card) =>
      (_chosen[card.cardId] ?? const <String>{}).isNotEmpty ||
      (_segments[card.cardId]?.values.any((l) => l.isNotEmpty) ?? false);

  bool _changed(OutingWorkCandidate card) {
    final now = _chosen[card.cardId] ?? const <String>{};
    final before = _initial[card.cardId] ?? const <String>{};
    if (now.length != before.length || !now.containsAll(before)) return true;
    if (_signature(_segments[card.cardId] ?? const {}) !=
        (_initialSegments[card.cardId] ?? '')) {
      return true;
    }
    return noteOf(card) != (_initialNote[card.cardId] ?? '') &&
        _hasAnything(card);
  }

  /// Há diferença em relação ao que já estava salvo na abertura da tela.
  bool get hasChanges => candidates.any(_changed);

  /// Ruas marcadas inteiras ou com trecho.
  int get selectedStreetCount {
    var total = 0;
    for (final card in candidates) {
      for (final street in card.streets) {
        if (isWorkedNow(card, street)) total++;
      }
    }
    return total;
  }

  /// Corpo de POST /mobile/field-outings/{id}/work-streets.
  /// Vazio quando não há nada a enviar.
  Map<String, Object?> payload({required String defaultDate}) {
    final items = <Map<String, Object?>>[];
    final remove = <int>[];
    for (final card in candidates) {
      // Só o que mudou: registros já salvos e intactos não são reenviados.
      if (!_changed(card)) continue;
      final chosen = _chosen[card.cardId] ?? const <String>{};
      final names = card.streets
          .where((street) => chosen.contains(street.key))
          .map((street) => street.name)
          .toList(growable: false);
      final segments = <Map<String, Object?>>[
        for (final street in card.streets)
          for (final s in segmentsOf(card, street)) s.toPayload(street.name),
      ];
      if (names.isNotEmpty || segments.isNotEmpty) {
        final recordDate = card.record?.date ?? '';
        final date = recordDate.isNotEmpty ? recordDate : defaultDate;
        final note = noteOf(card);
        items.add({
          'card_id': card.cardId,
          if (date.isNotEmpty) 'date': date,
          if (note.isNotEmpty) 'note': note,
          'streets': names,
          if (segments.isNotEmpty ||
              (_initialSegments[card.cardId] ?? '').isNotEmpty)
            'segments': segments,
        });
      } else if (card.record != null) {
        remove.add(card.cardId);
      }
    }
    if (items.isEmpty && remove.isEmpty) return const {};
    return {'items': items, if (remove.isNotEmpty) 'remove': remove};
  }
}
