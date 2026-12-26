/// Foto e QR pelo canal nativo `br.com.mapasjw.cartas/photo_qr`.
///
/// iOS: PHPicker, câmera do sistema e leitor próprio (AVFoundation). Android:
/// seletor de fotos, câmera do sistema e leitor do Google Play Services; se ele
/// não estiver disponível, a câmera do aparelho lê o QR.
/// As fotos voltam em JPEG com até 1600 px.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Foto já reduzida.
class PickedPhoto {
  const PickedPhoto(this.bytes, {this.fileName = 'foto.jpg'});

  final Uint8List bytes;
  final String fileName;
}

/// Falha do canal com texto pronto para a pessoa.
class PhotoQrException implements Exception {
  const PhotoQrException(this.code, this.message);

  final String code;
  final String message;

  /// Câmera negada: oferecer "Abrir ajustes".
  bool get cameraDenied => code == 'camera_denied';

  /// O leitor não abre neste aparelho: usar [PhotoQr.openCamera].
  bool get scannerUnavailable => code == 'scanner_unavailable';

  @override
  String toString() => message;
}

abstract class PhotoQr {
  /// null quando a pessoa cancela.
  Future<PickedPhoto?> pickPhoto();
  Future<PickedPhoto?> takePhoto();

  /// Deixa o leitor pronto (no Android ele é baixado na primeira vez). false:
  /// não dá para ler dentro do app agora, e [openCamera] abre a do aparelho.
  Future<bool> prepareScanner();

  /// Texto lido do QR, ou null quando a pessoa fecha o leitor.
  Future<String?> scanQr();
  Future<void> openCamera();
  Future<void> openSettings();
}

class MethodChannelPhotoQr implements PhotoQr {
  MethodChannelPhotoQr([MethodChannel? channel])
    : _channel =
          channel ?? const MethodChannel('br.com.mapasjw.cartas/photo_qr');

  final MethodChannel _channel;

  Future<T?> _call<T>(String method) async {
    try {
      return await _channel.invokeMethod<T>(method);
    } on PlatformException catch (e) {
      throw PhotoQrException(
        e.code,
        e.message ?? 'Não foi possível concluir agora. Tente de novo.',
      );
    } on MissingPluginException {
      throw const PhotoQrException(
        'unavailable',
        'Este recurso não está disponível neste aparelho.',
      );
    }
  }

  PickedPhoto? _photo(Object? raw) {
    if (raw is! Map) return null;
    final bytes = raw['bytes'];
    if (bytes is! Uint8List || bytes.isEmpty) return null;
    return PickedPhoto(
      bytes,
      fileName: raw['fileName'] as String? ?? 'foto.jpg',
    );
  }

  @override
  Future<PickedPhoto?> pickPhoto() async =>
      _photo(await _call<Object>('pickPhoto'));

  @override
  Future<PickedPhoto?> takePhoto() async =>
      _photo(await _call<Object>('takePhoto'));

  @override
  Future<bool> prepareScanner() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await _call<bool>('prepareScanner') ?? false;
    } on PhotoQrException {
      return false;
    }
  }

  @override
  Future<void> openCamera() => _call<bool>('openCamera');

  @override
  Future<String?> scanQr() async {
    final text = await _call<String>('scanQr');
    return (text == null || text.trim().isEmpty) ? null : text.trim();
  }

  @override
  Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<bool>('openSettings');
    } on PlatformException {
      // Sem ajustes para abrir: a mensagem já explicou o caminho.
    } on MissingPluginException {
      // Idem.
    }
  }
}

final photoQrProvider = Provider<PhotoQr>((ref) => MethodChannelPhotoQr());
