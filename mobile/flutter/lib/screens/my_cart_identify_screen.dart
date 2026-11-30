import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../models/my_cart_day.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';

/// Para que serve a identificação por telefone.
enum MyCartIdentifyMode {
  /// Sem conta: `POST /access` e modo restrito com o token `mcd_`.
  access,

  /// Conta logada: `POST /link` liga a conta à pessoa da escala.
  link,
}

/// Abre a identificação. Devolve `true` quando a pessoa foi identificada.
Future<bool?> openMyCartIdentify(
  BuildContext context,
  MyCartIdentifyMode mode,
) => Navigator.of(context).push<bool>(
  MaterialPageRoute<bool>(builder: (_) => MyCartIdentifyScreen(mode: mode)),
);

/// Telefone, nome e, se o telefone existir em mais de uma congregação, a
/// escolha da congregação.
class MyCartIdentifyScreen extends ConsumerStatefulWidget {
  const MyCartIdentifyScreen({super.key, required this.mode});

  final MyCartIdentifyMode mode;

  @override
  ConsumerState<MyCartIdentifyScreen> createState() =>
      _MyCartIdentifyScreenState();
}

class _MyCartIdentifyScreenState extends ConsumerState<MyCartIdentifyScreen> {
  final _phone = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};
  List<MyCartCongregation>? _choices;

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _isAccess => widget.mode == MyCartIdentifyMode.access;

  Future<void> _submit({int? congregationId}) async {
    final phone = _phone.text.trim();
    final name = _name.text.trim();
    final local = <String, String>{
      if (phoneDigits(phone).length < 8) 'phone': 'Informe o telefone com DDD.',
      if (name.isEmpty) 'name': 'Informe seu nome.',
    };
    if (local.isNotEmpty) {
      setState(() {
        _fieldErrors = local;
        _error = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    final controller = ref.read(mobileAppControllerProvider.notifier);
    try {
      if (_isAccess) {
        final result = await controller.accessMyCart(
          phone: phone,
          name: name,
          congregationId: congregationId,
        );
        if (!mounted) return;
        if (result.needsCongregation) {
          setState(() {
            _choices = result.congregations;
            _busy = false;
          });
          return;
        }
        if (!result.isOk) {
          setState(() {
            _busy = false;
            _error = 'Não foi possível entrar agora. Tente novamente.';
          });
          return;
        }
        // O app já trocou de tela por trás desta; fecha a de identificação.
        Navigator.of(context).pop(true);
      } else {
        await controller.linkMyCart(phone: phone, name: name);
        if (!mounted) return;
        Navigator.of(context).pop(true);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fieldErrors = MobileApi.fieldErrors(error);
        _error = _fieldErrors.isEmpty ? myCartErrorText(error) : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices = _choices;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isAccess ? 'Sou do carrinho' : 'Participo do carrinho'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: choices == null ? _form(context) : _choose(context, choices),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              Icons.shopping_cart_outlined,
              size: 28,
              color: colors.primary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _isAccess
              ? 'Veja seu turno e registre entregas.'
              : 'Ligue sua conta à escala do carrinho.',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Use o telefone e o nome que estão na escala.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 22),
        TextField(
          key: const ValueKey('my-cart-phone'),
          controller: _phone,
          enabled: !_busy,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumber],
          decoration: InputDecoration(
            labelText: 'Telefone',
            hintText: '(21) 90000-0000',
            prefixIcon: const Icon(Icons.phone_outlined),
            errorText: _fieldErrors['phone'],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('my-cart-name'),
          controller: _name,
          enabled: !_busy,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.name],
          onSubmitted: (_) => _busy ? null : _submit(),
          decoration: InputDecoration(
            labelText: 'Nome',
            prefixIcon: const Icon(Icons.person_outline),
            errorText: _fieldErrors['name'],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          _ErrorCard(message: _error!),
        ],
        const SizedBox(height: 22),
        FilledButton(
          onPressed: _busy ? null : () => _submit(),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          child: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Continuar'),
        ),
      ],
    );
  }

  Widget _choose(BuildContext context, List<MyCartCongregation> choices) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Escolha a congregação',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Este telefone está em mais de uma escala.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        if (_error != null) ...[
          _ErrorCard(message: _error!),
          const SizedBox(height: 12),
        ],
        for (final congregation in choices)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AppColors.border),
              ),
              child: ListTile(
                minVerticalPadding: 14,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                leading: const Icon(Icons.apartment_outlined),
                title: Text(
                  congregation.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right_rounded),
                onTap: _busy
                    ? null
                    : () => _submit(congregationId: congregation.id),
              ),
            ),
          ),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _choices = null),
          child: const Text('Voltar'),
        ),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.error.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: colors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

/// Só os dígitos do telefone digitado.
String phoneDigits(String value) => value.replaceAll(RegExp(r'\D'), '');

/// Texto do erro de "Meu dia": mensagem do servidor (pt-BR) ou do app.
String myCartErrorText(Object? error) {
  if (error is StateError) return error.message.toString();
  if (error == null) return 'Não foi possível concluir agora. Tente novamente.';
  return MobileApi.messageForError(error);
}
