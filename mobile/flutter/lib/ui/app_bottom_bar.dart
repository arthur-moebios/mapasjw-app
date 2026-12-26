/// Barra de baixo (só visual): 62 + área segura, fio em cima. Selecionado =
/// pílula #10514F com ícone e texto brancos. O botão central (Novo/Mapa) fica
/// 10 acima da barra; essa faixa é transparente e faz parte da altura.
///
/// Uso: `AppBottomBar(items: [...4 itens...], selected: 'inicio', center: AppBarCenter.novo, onSelect: ..., onCenter: ...)`.
/// Os itens vêm em ordem; o centro entra entre o 2º e o 3º.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_chip.dart';
import 'app_icon.dart';

enum AppBarCenter { novo, mapa, vazio }

class AppBottomBarItem {
  const AppBottomBarItem({
    required this.keyName,
    required this.label,
    required this.icon,
    this.badge,
  });

  /// Identificador devolvido em `onSelect` e comparado com `selected`.
  final String keyName;
  final String label;
  final String icon;

  /// Contador (null ou 0 = sem contador).
  final int? badge;
}

class AppBottomBar extends StatelessWidget {
  const AppBottomBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    this.center = AppBarCenter.vazio,
    this.onCenter,
    this.centerSelected = false,
    this.centerLabel,
  });

  /// Em geral 4: Início, Módulos, vaga, Conta. Falta de vaga = deixe de fora.
  final List<AppBottomBarItem> items;
  final String? selected;
  final ValueChanged<String> onSelect;
  final AppBarCenter center;
  final VoidCallback? onCenter;

  /// Marca o centro (ex.: Mapa aberto).
  final bool centerSelected;
  final String? centerLabel;

  static const double barHeight = 62;
  static const double overhang = 10;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final scaler = mq.textScaler.clamp(maxScaleFactor: 1.15);
    final safe = mq.viewPadding.bottom;
    final split = items.length >= 2 ? 2 : items.length;
    final slots = <Widget>[
      for (final it in items.take(split)) _slot(it),
      if (center != AppBarCenter.vazio || items.length > split) _centerSlot(),
      for (final it in items.skip(split)) _slot(it),
    ];
    return MediaQuery(
      data: mq.copyWith(textScaler: scaler),
      child: SizedBox(
        height: barHeight + overhang + safe,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: barHeight + safe,
              child: Container(
                padding: EdgeInsets.only(bottom: safe),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
              ),
            ),
            Positioned(
              left: 5,
              right: 5,
              bottom: safe,
              height: barHeight + overhang,
              child: Row(children: slots),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slot(AppBottomBarItem it) {
    final on = it.keyName == selected;
    final fg = on ? Colors.white : AppColors.inkMid;
    return Expanded(
      key: ValueKey('aba-${it.keyName}'),
      child: Semantics(
        button: true,
        selected: on,
        label: (it.badge ?? 0) > 0 ? '${it.label}, ${it.badge}' : it.label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelect(it.keyName),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, overhang + 6, 3, 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: on ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AppIcon(it.icon, size: 22, color: fg),
                      if ((it.badge ?? 0) > 0)
                        Positioned(
                          left: 12,
                          top: -8,
                          child: AppCountBadge(it.badge!),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        it.label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.15,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _centerSlot() {
    if (center == AppBarCenter.vazio) return const Expanded(child: SizedBox());
    final isNovo = center == AppBarCenter.novo;
    final label = centerLabel ?? (isNovo ? 'Novo' : 'Mapa');
    return Expanded(
      key: const ValueKey('aba-centro'),
      child: Semantics(
        button: true,
        selected: centerSelected,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onCenter,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: 0,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: centerSelected
                        ? AppColors.primaryPressed
                        : AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 4),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x330F1B26),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: AppIcon(
                    isNovo ? AppIcons.mais : AppIcons.mapa,
                    size: 24,
                    color: Colors.white,
                    strokeWidth: isNovo ? 2.4 : 2,
                  ),
                ),
              ),
              Positioned(
                bottom: 6,
                left: 4,
                right: 4,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.15,
                      fontWeight: centerSelected
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: centerSelected
                          ? AppColors.primary
                          : AppColors.inkMid,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
