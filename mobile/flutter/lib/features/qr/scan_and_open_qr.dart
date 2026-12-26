/// Ler o QR do cartão e abrir o cartão de rua (ou a página do site).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/mobile_api.dart';
import '../../screens/by_id_screens.dart';
import '../../state/mobile_app_controller.dart';
import '../../ui/ui.dart';
import '../photo_qr/photo_qr_channel.dart';

/// Resposta do `POST /mobile/qr`.
sealed class QrTarget {
  const QrTarget();

  static QrTarget? fromJson(Map<String, dynamic> json) {
    switch (json['type']) {
      case 'street_card':
        final id = (json['id'] as num?)?.toInt();
        return id == null ? null : QrStreetCard(id);
      case 'url':
        final url = Uri.tryParse(json['url'] as String? ?? '');
        return url == null ? null : QrUrl(url);
    }
    return null;
  }
}

class QrStreetCard extends QrTarget {
  const QrStreetCard(this.id);
  final int id;
}

class QrUrl extends QrTarget {
  const QrUrl(this.url);
  final Uri url;
}

/// Android sem o leitor do Google: a câmera do aparelho lê o QR e mostra o link.
Future<void> _readWithPhoneCamera(BuildContext context, PhotoQr photoQr) async {
  final go = await AppDialog.confirm(
    context,
    title: 'Ler QR do cartão',
    message: 'A câmera do celular vai abrir. Aponte para o QR do cartão e toque no link que aparecer.',
    confirmLabel: 'Abrir câmera',
    cancelLabel: 'Agora não',
  );
  if (!go) return;
  try {
    await photoQr.openCamera();
  } on PhotoQrException catch (e) {
    if (context.mounted) {
      showAppToast(context, e.message, tone: AppStatusTone.red);
    }
  }
}

/// Abre o leitor, consulta o servidor e abre o que o QR aponta. Erros viram
/// aviso; câmera negada oferece abrir os ajustes.
Future<void> scanAndOpenQr(BuildContext context, WidgetRef ref) async {
  final photoQr = ref.read(photoQrProvider);
  final ready = await AppDialog.waitFor(
    context,
    photoQr.prepareScanner(),
    title: 'Preparando o leitor',
    message: 'Na primeira vez ele precisa ser baixado. Se a internet estiver fraca, use a câmera do celular.',
    insteadLabel: 'Usar a câmera',
    instead: false,
  );
  if (ready == null || !context.mounted) return;
  if (!ready) return _readWithPhoneCamera(context, photoQr);
  final String? text;
  try {
    text = await photoQr.scanQr();
  } on PhotoQrException catch (e) {
    if (!context.mounted) return;
    if (e.scannerUnavailable) return _readWithPhoneCamera(context, photoQr);
    if (e.cameraDenied) {
      final open = await AppDialog.confirm(
        context,
        title: 'Câmera desligada',
        message: e.message,
        confirmLabel: 'Abrir ajustes',
        cancelLabel: 'Agora não',
      );
      if (open) await photoQr.openSettings();
    } else {
      showAppToast(context, e.message, tone: AppStatusTone.red);
    }
    return;
  }
  if (text == null || !context.mounted) return;

  final navigator = Navigator.of(context);
  final QrTarget? target;
  try {
    final json = await ref
        .read(mobileAppControllerProvider.notifier)
        .withAccount(
          (api, token, cong) => api.sendJson(
            'POST',
            '/mobile/qr',
            token: token,
            congregationId: cong,
            body: {'text': text},
          ),
        );
    target = QrTarget.fromJson(json);
  } on Object catch (error) {
    if (!context.mounted) return;
    showAppToast(
      context,
      MobileApi.messageForError(error),
      tone: AppStatusTone.red,
    );
    return;
  }
  if (target == null) {
    if (context.mounted) {
      showAppToast(
        context,
        'Esse QR não é do Mapas JW.',
        tone: AppStatusTone.red,
      );
    }
    return;
  }
  switch (target) {
    case QrStreetCard(:final id):
      await navigator.push<void>(
        MaterialPageRoute(builder: (_) => StreetCardByIdScreen(id: id)),
      );
    case QrUrl(:final url):
      final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        showAppToast(
          context,
          'Não foi possível abrir o link.',
          tone: AppStatusTone.red,
        );
      }
  }
}
