/// Dados do Meu perfil (`GET /mobile/profile`) e utilitários de formulário.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProfileData {
  const ProfileData({
    required this.name,
    required this.email,
    this.phone = '',
    this.photoUrl,
    this.hasPassword = false,
    this.googleLinked = false,
    this.profile = '',
    this.congregation = '',
  });

  final String name;
  final String email;
  final String phone;
  final String? photoUrl;
  final bool hasPassword;
  final bool googleLinked;
  final String profile;
  final String congregation;

  factory ProfileData.fromJson(Map<String, dynamic> json) => ProfileData(
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    photoUrl: (json['photo_url'] as String?)?.isEmpty ?? true
        ? null
        : json['photo_url'] as String?,
    hasPassword: json['has_password'] == true,
    googleLinked: json['google_linked'] == true,
    profile: json['profile'] as String? ?? '',
    congregation: json['congregation'] as String? ?? '',
  );
}

/// Foto da conta, para a Conta e o Meu perfil mostrarem a mesma imagem sem
/// recarregar o bootstrap. `known == false`: ninguém mexeu, vale a do bootstrap.
class ProfilePhotoState {
  const ProfilePhotoState({this.known = false, this.url});

  final bool known;
  final String? url;

  /// Foto a mostrar: a daqui, se alguém atualizou; senão [fallback].
  String? resolve(String? fallback) => known ? url : fallback;
}

class ProfilePhotoNotifier extends Notifier<ProfilePhotoState> {
  @override
  ProfilePhotoState build() => const ProfilePhotoState();

  void set(String? url) => state = ProfilePhotoState(known: true, url: url);
}

/// `ref.watch(profilePhotoProvider).resolve(user.photoUrl)`.
final profilePhotoProvider =
    NotifierProvider<ProfilePhotoNotifier, ProfilePhotoState>(
      ProfilePhotoNotifier.new,
    );

/// Máscara de celular brasileiro: (21) 99999-9999 ou (21) 9999-9999.
class BrPhoneFormatter extends TextInputFormatter {
  const BrPhoneFormatter();

  static String format(String input) {
    var digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('55') && digits.length > 11) {
      digits = digits.substring(2);
    }
    if (digits.length > 11) digits = digits.substring(0, 11);
    if (digits.isEmpty) return '';
    final b = StringBuffer('(');
    b.write(digits.substring(0, digits.length < 2 ? digits.length : 2));
    if (digits.length < 3) return b.toString();
    b.write(') ');
    final rest = digits.substring(2);
    if (digits.length <= 10) {
      // Fixo: 4 + 4.
      if (rest.length <= 4) {
        b.write(rest);
      } else {
        b.write('${rest.substring(0, 4)}-${rest.substring(4)}');
      }
    } else {
      b.write('${rest.substring(0, 5)}-${rest.substring(5)}');
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = format(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
