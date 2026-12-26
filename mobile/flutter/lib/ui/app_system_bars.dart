import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Faixas do sistema na cor do app: relógio sobre a própria tela e área dos
/// gestos branca, contínua com a barra de baixo. Sem isto, o Android 14 e os
/// anteriores pintam a de cima de cinza e a de baixo de preto.
const SystemUiOverlayStyle appSystemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);

/// Vale para o app inteiro (fica no `builder` do `MaterialApp`).
class AppSystemBars extends StatelessWidget {
  const AppSystemBars({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      AnnotatedRegion<SystemUiOverlayStyle>(value: appSystemBars, child: child);
}
