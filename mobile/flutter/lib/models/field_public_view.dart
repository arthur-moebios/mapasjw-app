/// Modelos da tela "Campo" somente leitura (publicadores com perfil limitado):
/// a saída em destaque e as próximas. O servidor (Laravel) é a fonte.
library;

import 'attendance.dart' show parseIsoDate, longDateLabel;

int? _intOrNull(Object? value) => value is num ? value.toInt() : null;

double? _doubleOrNull(Object? value) => value is num ? value.toDouble() : null;

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

class FieldPublicOuting {
  const FieldPublicOuting({
    required this.id,
    this.date = '',
    this.time,
    this.cancelled = false,
    this.address,
    this.reference,
    this.latitude,
    this.longitude,
    this.mapsLink,
    this.leader,
    this.groups = const [],
    this.note,
  });

  factory FieldPublicOuting.fromJson(Map<String, dynamic> json) =>
      FieldPublicOuting(
        id: _intOrNull(json['id']) ?? 0,
        date: _text(json['date']) ?? '',
        time: _text(json['time']),
        cancelled: json['cancelled'] == true,
        address: _text(json['address']),
        reference: _text(json['reference']),
        latitude: _doubleOrNull(json['latitude']),
        longitude: _doubleOrNull(json['longitude']),
        mapsLink: _text(json['maps_link']),
        leader: _text(json['leader']),
        groups: (json['groups'] as List? ?? const [])
            .map(_text)
            .whereType<String>()
            .toList(growable: false),
        note: _text(json['note']),
      );

  final int id;
  final String date;
  final String? time;
  final bool cancelled;
  final String? address;
  final String? reference;
  final double? latitude;
  final double? longitude;
  final String? mapsLink;
  final String? leader;
  final List<String> groups;
  final String? note;

  /// "quarta-feira, 2 de dezembro de 2026" (ou a data crua se inválida).
  String get dateLabel {
    final parsed = parseIsoDate(date);
    return parsed == null ? date : longDateLabel(parsed);
  }

  bool get hasCoordinates => latitude != null && longitude != null;

  /// Endereço para o botão "Abrir no mapa": o link do servidor ou, sem ele,
  /// as coordenadas. `null` quando não há como abrir o mapa.
  Uri? get mapUri {
    final link = mapsLink;
    if (link != null) {
      final uri = Uri.tryParse(link);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
        return uri;
      }
    }
    if (hasCoordinates) {
      return Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': '$latitude,$longitude',
      });
    }
    return null;
  }
}

class FieldPublicView {
  const FieldPublicView({
    this.congregationId,
    this.today = '',
    this.upcomingNotice = false,
    this.featured,
    this.upcoming = const [],
  });

  factory FieldPublicView.fromJson(Map<String, dynamic> json) {
    final featured = json['featured'];
    return FieldPublicView(
      congregationId: _intOrNull(json['congregation_id']),
      today: _text(json['today']) ?? '',
      upcomingNotice: json['upcoming_notice'] == true,
      featured: featured is Map
          ? FieldPublicOuting.fromJson(Map<String, dynamic>.from(featured))
          : null,
      upcoming: (json['upcoming'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                FieldPublicOuting.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false),
    );
  }

  final int? congregationId;
  final String today;

  /// A semana está vazia e `featured` é a próxima saída futura.
  final bool upcomingNotice;
  final FieldPublicOuting? featured;
  final List<FieldPublicOuting> upcoming;

  bool get isEmpty => featured == null;

  /// Próximas saídas sem repetir a que já está em destaque.
  List<FieldPublicOuting> get others =>
      upcoming.where((item) => item.id != featured?.id).toList(growable: false);
}

/// Quem vê a tela somente leitura: tem `can_view_field_view` e não tem a
/// tela completa de saídas (quem tem as duas mantém a tela atual).
bool usesFieldPublicView({
  required bool canViewFieldView,
  required bool canViewFieldOutings,
}) => canViewFieldView && !canViewFieldOutings;
