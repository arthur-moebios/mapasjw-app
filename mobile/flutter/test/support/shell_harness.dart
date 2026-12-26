/// Casca do app para os testes de outras telas: um servidor antigo (sem
/// /shell, /home, /pending), então a casca sai das permissões do login.
library;

import 'package:cartas/shell/app_shell.dart';
import 'package:cartas/shell/shell_data.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:cartas/ui/ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NotFoundShellRepository implements ShellRepository {
  const NotFoundShellRepository();

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, Object?>? query,
  }) async => throw DioException(
    requestOptions: RequestOptions(path: path),
    response: Response<Object>(
      requestOptions: RequestOptions(path: path),
      statusCode: 404,
    ),
  );
}

class MemoryShellCache implements ShellCache {
  final data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

/// `ProviderScope` + `MaterialApp(home: AppShell)` com o controlador falso.
Widget shellHarness(
  MobileAppController fake, {
  Key? key,
  TargetPlatform? platform,
}) => ProviderScope(
  key: key ?? UniqueKey(),
  overrides: [
    mobileAppControllerProvider.overrideWith(() => fake),
    shellRepositoryProvider.overrideWithValue(const NotFoundShellRepository()),
    shellCacheProvider.overrideWithValue(MemoryShellCache()),
  ],
  child: MaterialApp(
    theme: buildAppTheme().copyWith(platform: platform),
    home: const AppShell(),
  ),
);
