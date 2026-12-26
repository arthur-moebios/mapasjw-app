/// Meu perfil: foto, nome, celular, e-mail (só leitura), senha.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/mobile_api.dart';
import '../../state/mobile_app_controller.dart';
import '../../ui/ui.dart';
import '../photo_qr/photo_qr_channel.dart';
import 'photo_crop.dart';
import 'profile_models.dart';

/// Página do Meu perfil no site (onde se cria a primeira senha).
Uri siteProfileUri() {
  final api = Uri.parse(MobileApi.baseUrl);
  return Uri.https(api.host, '/cartas/meu-perfil');
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  ProfileData? _profile;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  bool _photoBusy = false;
  Map<String, String> _fieldErrors = const {};
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.addListener(_touched);
    _phone.addListener(_touched);
    unawaited(_load());
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _touched() {
    if (mounted && _profile != null) setState(() {});
  }

  bool get _dirty {
    final p = _profile;
    if (p == null) return false;
    return _name.text.trim() != p.name ||
        BrPhoneFormatter.format(_phone.text) !=
            BrPhoneFormatter.format(p.phone);
  }

  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    Object? body,
  }) => ref
      .read(mobileAppControllerProvider.notifier)
      .withAccount(
        (api, token, cong) => api.sendJson(
          method,
          path,
          token: token,
          congregationId: cong,
          body: body,
        ),
      );

  void _adopt(ProfileData data, {bool keepFields = false}) {
    _profile = data;
    if (!keepFields) {
      _name.text = data.name;
      _phone.text = BrPhoneFormatter.format(data.phone);
    }
    ref.read(profilePhotoProvider.notifier).set(data.photoUrl);
  }

  Future<void> _load() async {
    setState(() {
      _loading = _profile == null;
      _error = null;
    });
    try {
      final json = await ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.getJson(
              '/mobile/profile',
              token: token,
              congregationId: cong,
            ),
          );
      if (!mounted) return;
      setState(() {
        _adopt(ProfileData.fromJson(json), keepFields: _dirty);
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = MobileApi.messageForError(error);
      });
    }
  }

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    setState(() {
      _saving = true;
      _fieldErrors = const {};
    });
    try {
      final json = await _call(
        'POST',
        '/mobile/profile',
        body: {'name': _name.text.trim(), 'phone': _phone.text.trim()},
      );
      if (!mounted) return;
      setState(() {
        _adopt(ProfileData.fromJson(json));
        _saving = false;
      });
      showAppToast(context, 'Dados salvos.', tone: AppStatusTone.green);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _fieldErrors = MobileApi.fieldErrors(error);
      });
      if (_fieldErrors.isEmpty) {
        showAppToast(
          context,
          MobileApi.messageForError(error),
          tone: AppStatusTone.red,
        );
      }
    }
  }

  // ---- foto -------------------------------------------------------------

  Future<void> _photoMenu() async {
    final hasPhoto = _profile?.photoUrl != null;
    final choice = await showAppSheet<String>(
      context,
      title: 'Foto do perfil',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            key: const ValueKey('foto-tirar'),
            label: 'Tirar uma foto',
            icon: AppIcons.camera,
            onTap: () => Navigator.of(ctx).pop('take'),
          ),
          AppSheetItem(
            key: const ValueKey('foto-escolher'),
            label: 'Escolher da galeria',
            icon: AppIcons.pessoa,
            onTap: () => Navigator.of(ctx).pop('pick'),
          ),
          if (hasPhoto)
            AppSheetItem(
              key: const ValueKey('foto-remover'),
              label: 'Remover foto',
              icon: AppIcons.lixeira,
              destructive: true,
              onTap: () => Navigator.of(ctx).pop('remove'),
            ),
        ],
      ),
    );
    switch (choice) {
      case 'take':
        await _newPhoto(camera: true);
      case 'pick':
        await _newPhoto(camera: false);
      case 'remove':
        await _removePhoto();
    }
  }

  Future<void> _newPhoto({required bool camera}) async {
    final channel = ref.read(photoQrProvider);
    final PickedPhoto? photo;
    try {
      photo = camera ? await channel.takePhoto() : await channel.pickPhoto();
    } on PhotoQrException catch (e) {
      if (!mounted) return;
      if (e.cameraDenied) {
        final open = await AppDialog.confirm(
          context,
          title: 'Câmera desligada',
          message: e.message,
          confirmLabel: 'Abrir ajustes',
          cancelLabel: 'Agora não',
        );
        if (open) await channel.openSettings();
      } else {
        showAppToast(context, e.message, tone: AppStatusTone.red);
      }
      return;
    }
    if (photo == null || !mounted) return;
    final Uint8List? cropped = await showPhotoCropScreen(context, photo.bytes);
    if (cropped == null || !mounted) return;
    setState(() => _photoBusy = true);
    try {
      final json = await ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.uploadFile(
              '/mobile/profile/photo',
              token: token,
              congregationId: cong,
              field: 'photo',
              bytes: cropped,
              fileName: 'perfil.png',
            ),
          );
      if (!mounted) return;
      setState(() {
        _adopt(ProfileData.fromJson(json), keepFields: true);
        _photoBusy = false;
      });
      showAppToast(context, 'Foto atualizada.', tone: AppStatusTone.green);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _photoBusy = false);
      showAppToast(
        context,
        MobileApi.messageForError(error),
        tone: AppStatusTone.red,
      );
    }
  }

  Future<void> _removePhoto() async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Remover a foto?',
      message: 'Seu perfil volta a mostrar as iniciais do seu nome.',
      confirmLabel: 'Remover',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _photoBusy = true);
    try {
      final json = await _call('DELETE', '/mobile/profile/photo');
      if (!mounted) return;
      setState(() {
        _adopt(ProfileData.fromJson(json), keepFields: true);
        _photoBusy = false;
      });
      showAppToast(context, 'Foto removida.', tone: AppStatusTone.green);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _photoBusy = false);
      showAppToast(
        context,
        MobileApi.messageForError(error),
        tone: AppStatusTone.red,
      );
    }
  }

  // ---- senha ------------------------------------------------------------

  Future<void> _openSiteForPassword() async {
    final ok = await launchUrl(
      siteProfileUri(),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      showAppToast(
        context,
        'Não foi possível abrir o site.',
        tone: AppStatusTone.red,
      );
    }
  }

  Future<void> _changePassword() async {
    final done = await showAppSheet<bool>(
      context,
      title: 'Trocar senha',
      builder: (ctx) => _PasswordSheet(
        call: (body) => _call('POST', '/mobile/profile/password', body: body),
        onSetOnSite: _openSiteForPassword,
      ),
    );
    if (done == true && mounted) {
      showAppToast(context, 'Senha alterada.', tone: AppStatusTone.green);
    }
  }

  // ---- visual -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(),
      );
    } else if (p == null) {
      body = AppErrorState(
        message: _error ?? 'Não foi possível abrir o perfil.',
        onRetry: _load,
      );
    } else {
      body = _content(p);
    }
    return AppPage(
      title: 'Meu perfil',
      footer: p == null
          ? null
          : AppButton.primary(
              key: const ValueKey('perfil-salvar'),
              label: 'Salvar dados',
              expand: true,
              loading: _saving,
              onPressed: _dirty ? _save : null,
            ),
      body: body,
    );
  }

  Widget _content(ProfileData p) {
    final photo = ref.watch(profilePhotoProvider).resolve(p.photoUrl);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Column(
              children: [
                GestureDetector(
                  key: const ValueKey('perfil-foto'),
                  onTap: _photoBusy ? null : _photoMenu,
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.border, width: 2),
                        ),
                        child: AppAvatar(name: p.name, url: photo, size: 96),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          alignment: Alignment.center,
                          child: _photoBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const AppIcon(
                                  AppIcons.camera,
                                  size: 17,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  p.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.email,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: AppColors.inkMid),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (p.congregation.isNotEmpty)
                      AppStatusChip(p.congregation, AppStatusTone.gray),
                    if (p.profile.isNotEmpty)
                      AppStatusChip(p.profile, AppStatusTone.green),
                  ],
                ),
                const SizedBox(height: 12),
                AppButton.secondary(
                  label: 'Trocar foto',
                  icon: AppIcons.camera,
                  onPressed: _photoBusy ? null : _photoMenu,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Meus dados',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('perfil-nome'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Nome',
                    errorText: _fieldErrors['name'],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('perfil-celular'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: const [BrPhoneFormatter()],
                  decoration: InputDecoration(
                    labelText: 'Celular (WhatsApp)',
                    hintText: '(21) 99999-9999',
                    errorText: _fieldErrors['phone'],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'E-mail (é o seu login)',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.inkWeak,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.email,
                        style: const TextStyle(
                          fontSize: 15.5,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppListCard(
            children: [
              if (p.googleLinked)
                const AppListRow(
                  title: 'Google conectado',
                  subtitle: 'Você pode entrar com a sua conta Google.',
                  icon: AppIcons.check,
                  iconTone: AppStatusTone.green,
                ),
              if (p.hasPassword)
                AppListRow(
                  key: const ValueKey('perfil-senha'),
                  title: 'Trocar senha',
                  icon: AppIcons.lapis,
                  showArrow: true,
                  onTap: _changePassword,
                )
              else
                AppListRow(
                  key: const ValueKey('perfil-criar-senha'),
                  title: 'Criar senha',
                  subtitle: 'Abre o Meu perfil no site',
                  icon: AppIcons.lapis,
                  trailing: const AppIcon(
                    AppIcons.linkExterno,
                    size: 18,
                    color: AppColors.arrow,
                    strokeWidth: 2,
                  ),
                  onTap: _openSiteForPassword,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Folha de troca de senha, com erro em cada campo.
class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({required this.call, required this.onSetOnSite});

  final Future<Map<String, dynamic>> Function(Map<String, Object?> body) call;
  final Future<void> Function() onSetOnSite;

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  Map<String, String> _errors = const {};
  String? _general;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errors = const {};
      _general = null;
    });
    try {
      await widget.call({
        'current_password': _current.text,
        'password': _next.text,
        'password_confirmation': _confirm.text,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      if (error is DioException && error.response?.statusCode == 409) {
        Navigator.of(context).pop(false);
        unawaited(widget.onSetOnSite());
        return;
      }
      final fields = MobileApi.fieldErrors(error);
      setState(() {
        _busy = false;
        _errors = fields;
        _general = fields.isEmpty ? MobileApi.messageForError(error) : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('senha-atual'),
          controller: _current,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(
            labelText: 'Senha atual',
            errorText: _errors['current_password'],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('senha-nova'),
          controller: _next,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'Nova senha',
            errorText: _errors['password'],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('senha-confirmar'),
          controller: _confirm,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'Repita a nova senha',
            errorText: _errors['password_confirmation'],
          ),
        ),
        if (_general != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _general!,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 16),
        AppButton.primary(
          key: const ValueKey('senha-salvar'),
          label: 'Salvar nova senha',
          expand: true,
          loading: _busy,
          onPressed: _submit,
        ),
      ],
    ),
  );
}
