import 'dart:async';

import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'support/fake_geolocator.dart';

LocationAccess _access(
  FakeGeolocator fake, {
  bool ios = false,
  bool android = false,
  Future<void> Function()? notification,
}) => LocationAccess(
  geolocator: fake,
  isIOS: ios,
  isAndroid: android,
  requestNotification: notification ?? () async {},
  checkTimeout: const Duration(milliseconds: 80),
  requestTimeout: const Duration(milliseconds: 150),
);

void main() {
  group('LocationAccess.check', () {
    test('service off', () async {
      final fake = FakeGeolocator()..serviceEnabled = false;
      expect(await _access(fake).check(), LocationIssue.serviceOff);
    });

    test('denied, denied forever, granted', () async {
      final fake = FakeGeolocator()..permission = LocationPermission.denied;
      final access = _access(fake);
      expect(await access.check(), LocationIssue.denied);
      fake.permission = LocationPermission.deniedForever;
      expect(await access.check(), LocationIssue.deniedForever);
      fake.permission = LocationPermission.whileInUse;
      expect(await access.check(), LocationIssue.none);
    });

    test('approximate location', () async {
      final fake = FakeGeolocator()..accuracy = LocationAccuracyStatus.reduced;
      expect(await _access(fake).check(), LocationIssue.approximate);
    });

    test('a check that never answers does not hang', () async {
      final fake = FakeGeolocator()
        ..hangCheck = Completer<LocationPermission>();
      expect(await _access(fake).check(), LocationIssue.denied);
    });
  });

  group('LocationAccess.ensure', () {
    test('asks once when undecided and accepts "while in use"', () async {
      final fake = FakeGeolocator()
        ..permission = LocationPermission.denied
        ..permissionAfterRequest = LocationPermission.whileInUse;
      expect(await _access(fake).ensure(), LocationIssue.none);
      expect(fake.requests, 1);
    });

    test('does not ask again when denied forever', () async {
      final fake = FakeGeolocator()
        ..permission = LocationPermission.deniedForever;
      expect(await _access(fake).ensure(), LocationIssue.deniedForever);
      expect(fake.requests, 0);
    });

    test('does not ask while the service is off', () async {
      final fake = FakeGeolocator()
        ..serviceEnabled = false
        ..permission = LocationPermission.denied;
      expect(await _access(fake).ensure(), LocationIssue.serviceOff);
      expect(fake.requests, 0);
    });

    test(
      'a request the system never answers (iOS "allow once") finishes',
      () async {
        final fake = FakeGeolocator()
          ..permission = LocationPermission.denied
          ..hangRequest = Completer<LocationPermission>();
        final stopwatch = Stopwatch()..start();
        expect(await _access(fake).ensure(), LocationIssue.denied);
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      },
    );

    test('"while in use" is enough: never demands "always"', () async {
      final fake = FakeGeolocator()..permission = LocationPermission.whileInUse;
      expect(await _access(fake).ensure(precise: true), LocationIssue.none);
      expect(fake.requests, 0);
    });

    test('precise request on iOS uses TrajetoPreciso', () async {
      final fake = FakeGeolocator()
        ..accuracy = LocationAccuracyStatus.reduced
        ..accuracyAfterTemporary = LocationAccuracyStatus.precise;
      expect(
        await _access(fake, ios: true).ensure(precise: true),
        LocationIssue.none,
      );
      expect(fake.temporaryRequests, 1);
      expect(fake.temporaryKey, 'TrajetoPreciso');
    });

    test('still approximate after asking is reported', () async {
      final fake = FakeGeolocator()..accuracy = LocationAccuracyStatus.reduced;
      expect(
        await _access(fake, ios: true).ensure(precise: true),
        LocationIssue.approximate,
      );
    });

    test('approximate is fine when precision is not required', () async {
      final fake = FakeGeolocator()..accuracy = LocationAccuracyStatus.reduced;
      expect(await _access(fake).ensure(), LocationIssue.none);
    });

    test('notification is asked once on Android and never blocks', () async {
      final fake = FakeGeolocator();
      var asked = 0;
      final neverEnds = Completer<void>();
      final access = _access(
        fake,
        android: true,
        notification: () {
          asked++;
          return neverEnds.future;
        },
      );
      expect(await access.ensure(), LocationIssue.none);
      expect(await access.ensure(), LocationIssue.none);
      expect(asked, 1);
    });
  });

  test('openSettings picks the right screen', () async {
    final fake = FakeGeolocator();
    final access = _access(fake);
    await access.openSettings(LocationIssue.serviceOff);
    await access.openSettings(LocationIssue.deniedForever);
    expect(fake.opened, ['location', 'app']);
  });

  group('CurrentPosition', () {
    CurrentPosition build(FakeGeolocator fake, {DateTime? now}) =>
        CurrentPosition(
          access: _access(fake),
          geolocator: fake,
          now: () => now ?? DateTime.now(),
          maxWait: const Duration(milliseconds: 200),
        );

    test('uses a recent, precise last known position', () async {
      final fake = FakeGeolocator()
        ..lastKnown = fakePosition(
          accuracy: 30,
          at: DateTime.now().subtract(const Duration(seconds: 6)),
        );
      expect((await build(fake).get()).accuracy, 30);
      expect(fake.positions, isNull);
    });

    test('a 40 s old position only serves if the GPS gives nothing', () async {
      final fake = FakeGeolocator()
        ..lastKnown = fakePosition(
          accuracy: 10,
          at: DateTime.now().subtract(const Duration(seconds: 40)),
        );
      // Quem andou 40 s está longe dela: vale a leitura nova.
      final moving = build(fake).get();
      await pumpEventQueue();
      fake.positions!.add(fakePosition(accuracy: 18));
      expect((await moving).accuracy, 18);
      // Sem leitura nova no prazo, ela ainda é melhor que nada.
      expect((await build(fake).get()).accuracy, 10);
    });

    test('ignores an old or imprecise last known position', () async {
      final fake = FakeGeolocator()
        ..lastKnown = fakePosition(
          accuracy: 10,
          at: DateTime.now().subtract(const Duration(minutes: 5)),
        );
      final future = build(fake).get();
      await pumpEventQueue();
      fake.positions!.add(fakePosition(accuracy: 20));
      expect((await future).accuracy, 20);
    });

    test(
      'stops early at 25 m, otherwise returns the best after the wait',
      () async {
        final fake = FakeGeolocator();
        var future = build(fake).get();
        await pumpEventQueue();
        fake.positions!
          ..add(fakePosition(accuracy: 60))
          ..add(fakePosition(accuracy: 40));
        expect((await future).accuracy, 40);

        future = build(fake).get();
        await pumpEventQueue();
        fake.positions!
          ..add(fakePosition(accuracy: 60))
          ..add(fakePosition(accuracy: 24));
        expect((await future).accuracy, 24);
      },
    );

    test('weak signal and typed issues', () async {
      final fake = FakeGeolocator();
      await expectLater(
        build(fake).get(),
        throwsA(
          isA<LocationFailure>().having((e) => e.weakSignal, 'weak', true),
        ),
      );

      fake.permission = LocationPermission.deniedForever;
      await expectLater(
        build(fake).get(),
        throwsA(
          isA<LocationFailure>().having(
            (e) => e.issue,
            'issue',
            LocationIssue.deniedForever,
          ),
        ),
      );
    });
  });
}
