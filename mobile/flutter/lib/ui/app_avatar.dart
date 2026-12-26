/// Foto por URL com iniciais de reserva (sem foto, carregando ou com erro).
///
/// Uso: `AppAvatar(name: 'Ana Lima', url: perfil.photoUrl, size: 56)`.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, required this.name, this.url, this.size = 40});

  final String name;
  final String? url;
  final double size;

  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = String.fromCharCode(parts.first.runes.first).toUpperCase();
    if (parts.length == 1) return first;
    final last = String.fromCharCode(parts.last.runes.first).toUpperCase();
    return '$first$last';
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: AppColors.primarySoft,
      child: Text(
        initialsOf(name),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w800,
          fontSize: size * .36,
        ),
      ),
    );
    final u = url;
    return Semantics(
      label: name,
      image: true,
      child: ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: (u == null || u.isEmpty)
              ? fallback
              : Image.network(
                  u,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  loadingBuilder: (c, child, p) => p == null ? child : fallback,
                  errorBuilder: (c, e, s) => fallback,
                ),
        ),
      ),
    );
  }
}
