import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'host.dart';

/// Só deixa a conta fictícia conectada no aparelho.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('entrar', (tester) async {
    await const FlutterSecureStorage().write(
      key: 'mapasjw_access_token',
      value: 'token-ficticio',
    );
    await Host.conferir('conta conectada', true);
    await Host.terminar();
  });
}
