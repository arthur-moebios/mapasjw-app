/// Ícones do site desenhados a partir do conteúdo do SVG (viewBox 24, traço
/// com pontas redondas, sem preenchimento).
///
/// Uso: `AppIcon(AppIcons.inicio, size: 22, color: AppColors.ink)`. Também
/// aceita o texto de ícone que a API manda (`<path d="…"></path>`).
library;

import 'package:flutter/widgets.dart';

/// Desenha o conteúdo SVG [svg] (elementos path, circle, rect, line,
/// polyline, polygon, ellipse) com traço de [strokeWidth] (em unidades do
/// viewBox 24).
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.svg, {
    super.key,
    this.size = 22,
    this.color,
    this.strokeWidth = 1.8,
    this.semanticLabel,
  });

  final String svg;
  final double size;
  final Color? color;
  final double strokeWidth;

  /// Só para ícone que sozinho faz o papel de texto; senão fica mudo.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c =
        color ??
        IconTheme.of(context).color ??
        DefaultTextStyle.of(context).style.color ??
        const Color(0xFF0F1B26);
    final painter = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _IconPainter(parseSvgIcon(svg), c, strokeWidth),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: painter);
    return Semantics(label: semanticLabel, image: true, child: painter);
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.path, this.color, this.strokeWidth);

  final Path path;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.save();
    canvas.scale(k);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = strokeWidth
        ..color = color
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.path != path || old.color != color || old.strokeWidth != strokeWidth;
}

final Map<String, Path> _cache = <String, Path>{};

/// Converte o conteúdo SVG num único [Path] em coordenadas do viewBox 24.
/// Resultado em cache; não modifique o caminho devolvido.
Path parseSvgIcon(String svg) => _cache.putIfAbsent(svg, () => _buildPath(svg));

final RegExp _tag = RegExp(r'<\s*([a-zA-Z]+)([^>]*?)/?>');
final RegExp _attr = RegExp(r'([a-zA-Z][\w:-]*)\s*=\s*"([^"]*)"');

Path _buildPath(String svg) {
  final out = Path();
  for (final m in _tag.allMatches(svg)) {
    final name = m.group(1)!.toLowerCase();
    final a = <String, String>{
      for (final x in _attr.allMatches(m.group(2) ?? ''))
        x.group(1)!: x.group(2)!,
    };
    double n(String k, [double d = 0]) => double.tryParse(a[k] ?? '') ?? d;
    switch (name) {
      case 'path':
        _addPathData(out, a['d'] ?? '');
      case 'circle':
        out.addOval(
          Rect.fromCircle(center: Offset(n('cx'), n('cy')), radius: n('r')),
        );
      case 'ellipse':
        out.addOval(
          Rect.fromCenter(
            center: Offset(n('cx'), n('cy')),
            width: n('rx') * 2,
            height: n('ry') * 2,
          ),
        );
      case 'rect':
        final rx = a.containsKey('rx') ? n('rx') : n('ry');
        final ry = a.containsKey('ry') ? n('ry') : rx;
        final r = Rect.fromLTWH(n('x'), n('y'), n('width'), n('height'));
        if (rx > 0 || ry > 0) {
          out.addRRect(RRect.fromRectXY(r, rx, ry));
        } else {
          out.addRect(r);
        }
      case 'line':
        out
          ..moveTo(n('x1'), n('y1'))
          ..lineTo(n('x2'), n('y2'));
      case 'polyline' || 'polygon':
        final v = _numbers(a['points'] ?? '');
        if (v.length >= 4) {
          out.moveTo(v[0], v[1]);
          for (var i = 2; i + 1 < v.length; i += 2) {
            out.lineTo(v[i], v[i + 1]);
          }
          if (name == 'polygon') out.close();
        }
    }
  }
  return out;
}

final RegExp _num = RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?');

List<double> _numbers(String s) =>
    _num.allMatches(s).map((m) => double.parse(m.group(0)!)).toList();

/// Leitor dos dados de `d`: números e, nos arcos, as marcas 0/1 coladas.
class _Reader {
  _Reader(this.s);

  final String s;
  int i = 0;

  void _skip() {
    while (i < s.length &&
        (s[i] == ' ' ||
            s[i] == ',' ||
            s[i] == '\n' ||
            s[i] == '\t' ||
            s[i] == '\r')) {
      i++;
    }
  }

  bool get atNumber {
    _skip();
    if (i >= s.length) return false;
    final c = s[i];
    return c == '-' ||
        c == '+' ||
        c == '.' ||
        (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57);
  }

  bool get atEnd {
    _skip();
    return i >= s.length;
  }

  String? command() {
    _skip();
    if (i < s.length && RegExp('[a-zA-Z]').hasMatch(s[i])) return s[i++];
    return null;
  }

  double number() {
    _skip();
    final m = _num.matchAsPrefix(s, i);
    if (m == null) throw const FormatException('número esperado');
    i = m.end;
    return double.parse(m.group(0)!);
  }

  bool flag() {
    _skip();
    final c = s[i++];
    if (c != '0' && c != '1') throw const FormatException('marca esperada');
    return c == '1';
  }
}

void _addPathData(Path p, String d) {
  final r = _Reader(d);
  var x = 0.0, y = 0.0; // ponto atual
  var sx = 0.0, sy = 0.0; // início do subcaminho
  double? cx, cy; // último ponto de controle (S/T)
  String prev = '';
  String? cmd;
  try {
    while (!r.atEnd) {
      final c = r.command();
      if (c != null) {
        cmd = c;
        if (c == 'z' || c == 'Z') {
          p.close();
          x = sx;
          y = sy;
          prev = 'z';
          continue;
        }
      } else if (cmd == null || !r.atNumber) {
        break;
      }
      final rel = cmd.toLowerCase() == cmd;
      final up = cmd.toUpperCase();
      final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
      switch (up) {
        case 'M':
          x = ox + r.number();
          y = oy + r.number();
          p.moveTo(x, y);
          sx = x;
          sy = y;
          cmd = rel ? 'l' : 'L';
          prev = 'M';
          continue;
        case 'L':
          x = ox + r.number();
          y = oy + r.number();
          p.lineTo(x, y);
        case 'H':
          x = ox + r.number();
          p.lineTo(x, y);
        case 'V':
          y = oy + r.number();
          p.lineTo(x, y);
        case 'C':
          final x1 = ox + r.number(), y1 = oy + r.number();
          final x2 = ox + r.number(), y2 = oy + r.number();
          final ex = ox + r.number(), ey = oy + r.number();
          p.cubicTo(x1, y1, x2, y2, ex, ey);
          cx = x2;
          cy = y2;
          x = ex;
          y = ey;
        case 'S':
          final x2 = ox + r.number(), y2 = oy + r.number();
          final ex = ox + r.number(), ey = oy + r.number();
          final smooth = prev == 'C' || prev == 'S';
          final x1 = smooth ? 2 * x - cx! : x;
          final y1 = smooth ? 2 * y - cy! : y;
          p.cubicTo(x1, y1, x2, y2, ex, ey);
          cx = x2;
          cy = y2;
          x = ex;
          y = ey;
        case 'Q':
          final x1 = ox + r.number(), y1 = oy + r.number();
          final ex = ox + r.number(), ey = oy + r.number();
          p.quadraticBezierTo(x1, y1, ex, ey);
          cx = x1;
          cy = y1;
          x = ex;
          y = ey;
        case 'T':
          final ex = ox + r.number(), ey = oy + r.number();
          final smooth = prev == 'Q' || prev == 'T';
          final x1 = smooth ? 2 * x - cx! : x;
          final y1 = smooth ? 2 * y - cy! : y;
          p.quadraticBezierTo(x1, y1, ex, ey);
          cx = x1;
          cy = y1;
          x = ex;
          y = ey;
        case 'A':
          final rx = r.number().abs(), ry = r.number().abs();
          final rot = r.number();
          final large = r.flag();
          final sweep = r.flag();
          final ex = ox + r.number(), ey = oy + r.number();
          if (rx == 0 || ry == 0) {
            p.lineTo(ex, ey);
          } else {
            p.arcToPoint(
              Offset(ex, ey),
              radius: Radius.elliptical(rx, ry),
              rotation: rot,
              largeArc: large,
              clockwise: sweep,
            );
          }
          x = ex;
          y = ey;
        default:
          return;
      }
      prev = up;
    }
  } on FormatException {
    // Dado de ícone malformado: desenha o que já foi lido.
  }
}

/// Ícones do site (conteúdo SVG, viewBox 24).
class AppIcons {
  const AppIcons._();

  // Barra de baixo.
  static const inicio =
      '<path d="m3 10 9-7 9 7v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"></path><path d="M9 21v-7h6v7"></path>';
  static const modulos =
      '<rect x="3" y="3" width="7" height="7" rx="1.5"></rect><rect x="14" y="3" width="7" height="7" rx="1.5"></rect><rect x="3" y="14" width="7" height="7" rx="1.5"></rect><rect x="14" y="14" width="7" height="7" rx="1.5"></rect>';
  static const mapa =
      '<path d="m9 4-6 2v14l6-2 6 2 6-2V4l-6 2Z"></path><path d="M9 4v14"></path><path d="M15 6v14"></path>';
  static const sino =
      '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"></path><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"></path>';
  static const pessoa =
      '<circle cx="12" cy="8" r="4"></circle><path d="M4 21a8 8 0 0 1 16 0"></path>';
  static const carrinho =
      '<circle cx="9" cy="20" r="1"></circle><circle cx="18" cy="20" r="1"></circle><path d="M2 3h2l2.2 11.2a2 2 0 0 0 2 1.6h8.6a2 2 0 0 0 2-1.6L22 7H5"></path>';
  static const cartas =
      '<path d="M4 6h16v12H4z"></path><path d="m4 7 8 5 8-5"></path>';

  // Navegação e ações.
  static const busca =
      '<circle cx="11" cy="11" r="7"></circle><path d="m20 20-3.5-3.5"></path>';
  static const sair =
      '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"></path><path d="m16 17 5-5-5-5"></path><path d="M21 12H9"></path>';

  /// Seta de navegação: sempre o ícone de "Como chegar".
  static const comoChegar =
      '<polygon points="3 11 22 2 13 21 11 13 3 11"></polygon>';
  static const relogio =
      '<circle cx="12" cy="12" r="10"></circle><path d="M12 6v6l4 2"></path>';
  static const voltar = '<path d="m15 18-6-6 6-6"></path>';
  static const chevronDireita = '<path d="m9 18 6-6-6-6"></path>';
  static const chevronBaixo = '<path d="m6 9 6 6 6-6"></path>';
  static const chevronCima = '<path d="m18 15-6-6-6 6"></path>';
  static const mais = '<path d="M12 5v14M5 12h14"></path>';
  static const fechar = '<path d="M18 6 6 18M6 6l12 12"></path>';
  static const check = '<path d="M20 6 9 17l-5-5"></path>';
  static const calendario =
      '<rect x="3" y="4" width="18" height="18" rx="2"></rect><path d="M16 2v4"></path><path d="M8 2v4"></path><path d="M3 10h18"></path>';
  static const linkExterno =
      '<path d="M15 3h6v6"></path><path d="M10 14 21 3"></path><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"></path>';
  static const lixeira =
      '<path d="M3 6h18"></path><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6"></path><path d="M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"></path><path d="M10 11v6M14 11v6"></path>';
  static const lapis =
      '<path d="M17 3a2.85 2.83 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5Z"></path>';
  static const camera =
      '<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3z"></path><circle cx="12" cy="13" r="3"></circle>';

  // Localização e trajeto.
  static const localizacao =
      '<line x1="2" y1="12" x2="5" y2="12"></line><line x1="19" y1="12" x2="22" y2="12"></line><line x1="12" y1="2" x2="12" y2="5"></line><line x1="12" y1="19" x2="12" y2="22"></line><circle cx="12" cy="12" r="7"></circle><circle cx="12" cy="12" r="3"></circle>';
  static const rota =
      '<circle cx="6" cy="19" r="3"></circle><path d="M9 19h8.5a3.5 3.5 0 0 0 0-7h-11a3.5 3.5 0 0 1 0-7H15"></path><circle cx="18" cy="5" r="3"></circle>';
  static const pino =
      '<path d="M20 10c0 6-8 12-8 12S4 16 4 10a8 8 0 0 1 16 0Z"></path><circle cx="12" cy="10" r="3"></circle>';
  static const pausa =
      '<rect x="6" y="4" width="4" height="16" rx="1"></rect><rect x="14" y="4" width="4" height="16" rx="1"></rect>';
  static const play = '<polygon points="6 3 20 12 6 21 6 3"></polygon>';
  static const parar =
      '<rect x="5" y="5" width="14" height="14" rx="2"></rect>';

  // Estados e contato.
  static const alerta =
      '<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"></path><path d="M12 9v4"></path><path d="M12 17h.01"></path>';
  static const nuvemCortada =
      '<path d="m2 2 20 20"></path><path d="M5.782 5.782A7 7 0 0 0 9 19h8.5a4.5 4.5 0 0 0 1.307-.193"></path><path d="M21.532 16.5A4.5 4.5 0 0 0 17.5 10h-1.79A7.008 7.008 0 0 0 10 5.07"></path>';
  static const qr =
      '<path d="M3 7V5a2 2 0 0 1 2-2h2"></path><path d="M17 3h2a2 2 0 0 1 2 2v2"></path><path d="M21 17v2a2 2 0 0 1-2 2h-2"></path><path d="M7 21H5a2 2 0 0 1-2-2v-2"></path><rect x="7" y="7" width="4" height="4"></rect><path d="M13 7h4v4"></path><path d="M7 13v4h4"></path><path d="M14 14h3v3h-3z"></path>';
  static const telefone =
      '<path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z"></path>';
  static const whatsapp = '<path d="M7.9 20A9 9 0 1 0 4 16.1L2 22Z"></path>';
  static const pessoas =
      '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"></path><circle cx="9" cy="7" r="4"></circle><path d="M22 21v-2a4 4 0 0 0-3-3.87"></path><path d="M16 3.13a4 4 0 0 1 0 7.75"></path>';
}
