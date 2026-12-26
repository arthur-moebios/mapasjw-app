/// Recorte quadrado da foto de perfil: arrastar e pinça sobre a foto.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../ui/ui.dart';

/// Retângulo da imagem (em pixels) que aparece no visor quadrado, dado o
/// estado do zoom. [base] é a escala "cobrir" (visor / lado menor).
Rect cropRectFor({
  required Matrix4 transform,
  required double viewport,
  required double base,
  required double imageWidth,
  required double imageHeight,
}) {
  final inv = Matrix4.copy(transform)..invert();
  final p0 = MatrixUtils.transformPoint(inv, Offset.zero);
  final p1 = MatrixUtils.transformPoint(inv, Offset(viewport, viewport));
  var left = p0.dx / base;
  var top = p0.dy / base;
  var right = p1.dx / base;
  var bottom = p1.dy / base;
  left = left.clamp(0, imageWidth);
  right = right.clamp(0, imageWidth);
  top = top.clamp(0, imageHeight);
  bottom = bottom.clamp(0, imageHeight);
  return Rect.fromLTRB(left, top, right, bottom);
}

/// Abre o recorte e devolve a foto quadrada em PNG (até 800 px), ou null.
Future<Uint8List?> showPhotoCropScreen(BuildContext context, Uint8List bytes) =>
    Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoCropScreen(bytes: bytes),
      ),
    );

class PhotoCropScreen extends StatefulWidget {
  const PhotoCropScreen({required this.bytes, super.key});

  final Uint8List bytes;

  @override
  State<PhotoCropScreen> createState() => _PhotoCropScreenState();
}

class _PhotoCropScreenState extends State<PhotoCropScreen> {
  final _tc = TransformationController();
  ui.Image? _image;
  bool _failed = false;
  bool _working = false;
  double _viewport = 0;
  double _base = 1;
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  @override
  void dispose() {
    _tc.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _place(double viewport) {
    final img = _image!;
    _viewport = viewport;
    _base = viewport / (img.width < img.height ? img.width : img.height);
    final w = img.width * _base;
    final h = img.height * _base;
    _tc.value = Matrix4.translationValues(
      -(w - viewport) / 2,
      -(h - viewport) / 2,
      0,
    );
    _placed = true;
  }

  Future<void> _use() async {
    final img = _image;
    if (img == null || _working) return;
    setState(() => _working = true);
    try {
      final src = cropRectFor(
        transform: _tc.value,
        viewport: _viewport,
        base: _base,
        imageWidth: img.width.toDouble(),
        imageHeight: img.height.toDouble(),
      );
      final side = src.shortestSide.clamp(1, 800).round();
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        img,
        src,
        Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final out = await recorder.endRecording().toImage(side, side);
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      out.dispose();
      if (!mounted) return;
      Navigator.of(context).pop(Uint8List.view(data!.buffer));
    } on Object {
      if (!mounted) return;
      setState(() => _working = false);
      showAppToast(
        context,
        'Não foi possível recortar a foto. Tente outra.',
        tone: AppStatusTone.red,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    return AppPage(
      title: 'Ajustar a foto',
      footer: Row(
        children: [
          Expanded(
            child: AppButton.secondary(
              label: 'Cancelar',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton.primary(
              key: const ValueKey('foto-usar'),
              label: 'Usar esta foto',
              loading: _working,
              onPressed: img == null ? null : _use,
            ),
          ),
        ],
      ),
      body: _failed
          ? const AppErrorState(
              message: 'Não foi possível abrir essa foto. Escolha outra.',
            )
          : img == null
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: AppSkeleton.cards(count: 1),
            )
          : LayoutBuilder(
              builder: (context, box) {
                final viewport = (box.maxWidth - 32).clamp(200.0, 420.0);
                if (!_placed || (_viewport - viewport).abs() > .5) {
                  _place(viewport);
                }
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: viewport,
                      height: viewport,
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: InteractiveViewer(
                              transformationController: _tc,
                              constrained: false,
                              boundaryMargin: EdgeInsets.zero,
                              minScale: 1,
                              maxScale: 6,
                              child: SizedBox(
                                width: img.width * _base,
                                height: img.height * _base,
                                child: RawImage(image: img, fit: BoxFit.fill),
                              ),
                            ),
                          ),
                          IgnorePointer(
                            child: CustomPaint(
                              size: Size.square(viewport),
                              painter: _CirclePainter(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        'Arraste a foto e use dois dedos para aproximar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: AppColors.inkMid),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// Escurece fora do círculo (a foto de perfil aparece redonda).
class _CirclePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(RRect.fromRectXY(Offset.zero & size, 16, 16))
      ..addOval(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: size.width / 2 - 4,
        ),
      );
    canvas.drawPath(
      path,
      Paint()..color = AppColors.ink.withValues(alpha: .54),
    );
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width / 2 - 4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_CirclePainter oldDelegate) => false;
}
