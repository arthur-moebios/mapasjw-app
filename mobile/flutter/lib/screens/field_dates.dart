/// Datas em português usadas pelas telas de saídas e de exportação da
/// programação de campo.
library;

const _monthNames = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

const _weekdayNames = [
  'domingo',
  'segunda-feira',
  'terça-feira',
  'quarta-feira',
  'quinta-feira',
  'sexta-feira',
  'sábado',
];

String _capital(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// "2026-12-26", a chave que o servidor usa para o dia.
String fieldDateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// "26 de dezembro de 2026".
String fieldLongDate(DateTime date) =>
    '${date.day} de ${_monthNames[date.month - 1]} de ${date.year}';

/// "Sábado, 26 de dezembro".
String fieldDayTitle(DateTime date) =>
    '${_capital(_weekdayNames[date.weekday % 7])}, ${date.day} de ${_monthNames[date.month - 1]}';

/// "Dezembro".
String fieldMonthName(DateTime date) => _capital(_monthNames[date.month - 1]);

/// "janeiro" (minúsculo, para frases como "Ver janeiro").
String fieldMonthNameLower(DateTime date) => _monthNames[date.month - 1];
