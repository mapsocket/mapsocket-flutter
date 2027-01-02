import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapsocket_flutter/mapsocket_flutter.dart';

import 'fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  late Map<String, Object? Function(MethodCall)> responses;

  setUp(() {
    calls = [];
    responses = {};
    messenger.setMockMethodCallHandler(MapSocket.channel, (call) async {
      calls.add(call);
      final respond = responses[call.method];
      return respond == null ? null : respond(call);
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(MapSocket.channel, null);
    messenger.setMockStreamHandler(MapSocket.eventChannel, null);
    MapSocket.resetForTesting();
  });

  Map<Object?, Object?> argsOf(String method) => calls.singleWhere((c) => c.method == method).arguments as Map;

  group('initialize', () {
    test('sends the key, options and the plugin User-Agent', () async {
      await MapSocket.initialize(
        ' pk_live_example ',
        options: const MapSocketOptions(
          baseUrl: 'https://staging.example.com',
          logLevel: LogLevel.debug,
          timeout: Duration(seconds: 5),
        ),
      );
      expect(argsOf('initialize'), {
        'publishableKey': 'pk_live_example',
        'baseUrl': 'https://staging.example.com',
        'logLevel': 'debug',
        'timeoutMillis': 5000,
        'attestation': false,
        'userAgent': 'mapsocket-flutter/0.2.0',
      });
    });

    test('passes attestation and cloudProjectNumber through, off by default', () async {
      await MapSocket.initialize('pk_live_example');
      expect(argsOf('initialize'), containsPair('attestation', false));
      expect(argsOf('initialize').containsKey('cloudProjectNumber'), isFalse);

      calls.clear();
      await MapSocket.initialize(
        'pk_live_example',
        options: const MapSocketOptions(attestation: true, cloudProjectNumber: 123456789012),
      );
      expect(argsOf('initialize'), containsPair('attestation', true));
      expect(argsOf('initialize'), containsPair('cloudProjectNumber', 123456789012));
    });

    test('refuses a cloudProjectNumber that is not positive', () async {
      for (final n in [0, -5]) {
        await expectLater(
          MapSocket.initialize('pk_live_example', options: MapSocketOptions(cloudProjectNumber: n)),
          throwsA(isA<MapSocketException>().having((e) => e.code, 'code', 'invalid_request')),
        );
      }
      expect(calls, isEmpty);
    });

    test('uses defaults', () async {
      await MapSocket.initialize('pk_live_example');
      expect(argsOf('initialize'), containsPair('baseUrl', 'https://api.mapsocket.com'));
      expect(argsOf('initialize'), containsPair('logLevel', 'warning'));
      expect(argsOf('initialize'), containsPair('timeoutMillis', 10000));
    });

    test('refuses secret keys in Dart, before calling native', () async {
      for (final key in ['sk_live_example', '  sk_test_example']) {
        await expectLater(
          MapSocket.initialize(key),
          throwsA(isA<MapSocketException>()
              .having((e) => e.code, 'code', 'secret_key_not_allowed')
              .having((e) => e.status, 'status', 0)
              .having((e) => e.message, 'message', contains('Secret keys must never ship in apps'))),
        );
      }
      expect(calls, isEmpty);
    });

    test('refuses an empty key', () async {
      await expectLater(
        MapSocket.initialize('   '),
        throwsA(isA<MapSocketException>().having((e) => e.code, 'code', 'invalid_key')),
      );
      expect(calls, isEmpty);
    });

    test('maps a native rejection', () async {
      responses['initialize'] = (_) => throw PlatformException(
            code: 'invalid_key',
            message: 'Not a MapSocket key.',
            details: {'status': 0, 'code': 'invalid_key', 'message': 'Not a MapSocket key.'},
          );
      await expectLater(
        MapSocket.initialize('nope'),
        throwsA(const MapSocketException(status: 0, code: 'invalid_key', message: 'Not a MapSocket key.')),
      );
    });
  });

  group('user', () {
    test('setUserId / getUserId', () async {
      responses['getUserId'] = (_) => 'courier-118';
      await MapSocket.setUserId('courier-118');
      expect(argsOf('setUserId'), {'userId': 'courier-118'});
      expect(await MapSocket.getUserId(), 'courier-118');
    });

    test('null clears', () async {
      await MapSocket.setUserId(null);
      await MapSocket.setDescription(null);
      await MapSocket.setMetadata(null);
      expect(argsOf('setUserId'), {'userId': null});
      expect(argsOf('setDescription'), {'description': null});
      expect(argsOf('setMetadata'), {'metadata': null});
    });

    test('setDescription and setMetadata pass values through', () async {
      await MapSocket.setDescription('Van 3');
      await MapSocket.setMetadata({
        'shift': 2,
        'tags': ['a', 'b'],
        'nested': {'ok': true},
      });
      expect(argsOf('setDescription'), {'description': 'Van 3'});
      expect(argsOf('setMetadata'), {
        'metadata': {
          'shift': 2,
          'tags': ['a', 'b'],
          'nested': {'ok': true},
        },
      });
    });
  });

  group('permissions', () {
    test('requestPermissions sends background and parses the status', () async {
      responses['requestPermissions'] = (_) => 'background';
      final status = await MapSocket.requestPermissions(background: true);
      expect(argsOf('requestPermissions'), {'background': true});
      expect(status, PermissionStatus.background);
      expect(status.isGranted, isTrue);
    });

    test('getPermissionStatus', () async {
      responses['getPermissionStatus'] = (_) => 'denied';
      final status = await MapSocket.getPermissionStatus();
      expect(status, PermissionStatus.denied);
      expect(status.isGranted, isFalse);
    });

    test('unknown status falls back to notDetermined', () {
      expect(PermissionStatus.fromName('weird'), PermissionStatus.notDetermined);
    });
  });

  group('tracking', () {
    test('trackOnce parses the full result', () async {
      responses['trackOnce'] = (_) => trackResultJson;
      final result = await MapSocket.trackOnce();

      final user = result.user!;
      expect(user.userId, 'courier-118');
      expect(user.location, const Coordinate(37.7749, -122.4194));
      expect(user.accuracy, 12.5);
      expect(user.geofenceIds, ['gf_1']);
      expect(user.geofences.single.externalId, 'sf-01');
      expect(user.geofences.single.metadata, {'zone': 'north'});
      expect(user.place!.chain!.slug, 'blue-bottle');
      expect(user.place!.categories, ['coffee-shop']);
      expect(user.country!.code, 'US');
      expect(user.country!.allowed, isTrue);
      expect(user.state!.name, 'California');
      expect(user.metadata, {'shift': 2});
      expect(user.recordedAt, '2026-12-11T09:59:58.000Z');
      expect(user.lastSeenAt, '2026-12-11T10:00:00.000Z');
      expect(user.fraud!.passed, isTrue);
      final device = user.fraud!.device!;
      expect(device.platform, 'ios');
      expect(device.verdict, AttestationVerdict.passed);
      expect(device.rawVerdict, 'passed');
      expect(device.attestedAt, '2026-12-11T09:00:00.000Z');
      expect(device.expiresAt, '2026-12-12T09:00:00.000Z');

      expect(result.events, hasLength(2));
      final entered = result.events.first;
      expect(entered.type, GeoEventType.enteredGeofence);
      expect(entered.rawType, 'user.entered_geofence');
      expect(entered.geofence!.tag, 'store');
      expect(entered.confidence, 3);
      expect(entered.location!.latitude, 37.7749);
      expect(result.events.last.type, GeoEventType.unknown);
      expect(result.events.last.rawType, 'user.teleported');

      final geofence = result.geofences.single;
      expect(geofence.type, 'circle');
      expect(geofence.radius, 100.0);
      expect(geofence.center, const Coordinate(37.7749, -122.4194));
      expect(geofence.dwellThresholdMinutes, 5);
      expect(geofence.raw['futureField'], 'kept in raw');

      expect(result.place!.name, 'Blue Bottle');
      expect(result.country!.name, 'United States');
      expect(result.state, isNull);
    });

    test('trackOnce reads a user without fraud, or fraud without a device', () async {
      responses['trackOnce'] = (_) => <String, Object?>{
            'user': {'userId': 'a'},
          };
      expect((await MapSocket.trackOnce()).user!.fraud, isNull);
      expect((await MapSocket.trackOnce()).user!.recordedAt, isNull);

      responses['trackOnce'] = (_) => <String, Object?>{
            'user': {
              'userId': 'a',
              'fraud': {'passed': false, 'device': null},
            },
          };
      final fraud = (await MapSocket.trackOnce()).user!.fraud!;
      expect(fraud.passed, isFalse);
      expect(fraud.device, isNull);
    });

    test('trackOnce tolerates a sparse result', () async {
      responses['trackOnce'] = (_) => <String, Object?>{};
      final result = await MapSocket.trackOnce();
      expect(result.user, isNull);
      expect(result.events, isEmpty);
      expect(result.geofences, isEmpty);
    });

    test('trackOnce maps errors with retryAfter', () async {
      responses['trackOnce'] = (_) => throw PlatformException(
            code: 'rate_limited',
            message: 'Slow down.',
            details: {'status': 429, 'code': 'rate_limited', 'message': 'Slow down.', 'retryAfter': 30},
          );
      await expectLater(
        MapSocket.trackOnce(),
        throwsA(isA<MapSocketException>()
            .having((e) => e.status, 'status', 429)
            .having((e) => e.code, 'code', 'rate_limited')
            .having((e) => e.retryAfter, 'retryAfter', 30.0)
            .having((e) => e.isRetryable, 'isRetryable', isTrue)),
      );
    });

    test('startTracking sends only the preset name for presets', () async {
      await MapSocket.startTracking();
      await MapSocket.startTracking(TrackingOptions.efficient);
      await MapSocket.startTracking(TrackingOptions.continuous);
      expect(calls.map((c) => c.arguments), [
        {'preset': 'responsive'},
        {'preset': 'efficient'},
        {'preset': 'continuous'},
      ]);
    });

    test('startTracking with a preset plus overrides', () async {
      await MapSocket.startTracking(
        TrackingOptions.continuous.copyWith(notificationTitle: 'On a delivery', desiredIntervalSeconds: 20),
      );
      expect(argsOf('startTracking'), {
        'preset': 'continuous',
        'desiredIntervalSeconds': 20,
        'notificationTitle': 'On a delivery',
      });
    });

    test('startTracking with custom options', () async {
      await MapSocket.startTracking(const TrackingOptions.custom(
        desiredIntervalSeconds: 60,
        distanceFilterMeters: 25,
        desiredAccuracy: DesiredAccuracy.high,
        stopWhenStationary: true,
        foregroundService: true,
      ));
      expect(argsOf('startTracking'), {
        'preset': 'custom',
        'desiredIntervalSeconds': 60,
        'distanceFilterMeters': 25.0,
        'desiredAccuracy': 'high',
        'stopWhenStationary': true,
        'foregroundService': true,
      });
    });

    test('startTracking surfaces missing_user_id', () async {
      responses['startTracking'] = (_) => throw PlatformException(
            code: 'missing_user_id',
            message: 'Call MapSocket.setUserId() before tracking.',
            details: {'status': 0, 'code': 'missing_user_id', 'message': 'Call MapSocket.setUserId() before tracking.'},
          );
      await expectLater(
        MapSocket.startTracking(),
        throwsA(isA<MapSocketException>().having((e) => e.code, 'code', MapSocketErrorCode.missingUserId)),
      );
    });

    test('stopTracking and isTracking', () async {
      responses['isTracking'] = (_) => true;
      await MapSocket.stopTracking();
      expect(await MapSocket.isTracking(), isTrue);
      responses['isTracking'] = (_) => null;
      expect(await MapSocket.isTracking(), isFalse);
      expect(calls.map((c) => c.method), ['stopTracking', 'isTracking', 'isTracking']);
    });
  });

  group('context, places, elevation', () {
    test('getContext', () async {
      responses['getContext'] = (_) => {
            'geofences': trackResultJson['geofences'],
            'place': {'id': 'pl_1', 'name': 'Blue Bottle'},
            'country': {'code': 'US', 'name': 'United States'},
          };
      final context = await MapSocket.getContext(37.7749, -122.4194);
      expect(argsOf('getContext'), {'latitude': 37.7749, 'longitude': -122.4194});
      expect(context.geofences.single.id, 'gf_1');
      expect(context.place!.id, 'pl_1');
      expect(context.country!.code, 'US');
      expect(context.state, isNull);
    });

    test('searchPlaces sends only set filters and parses places', () async {
      responses['searchPlaces'] = (_) => [
            {
              'id': 'pl_1',
              'name': 'Blue Bottle',
              'chain': {'slug': 'blue-bottle', 'name': 'Blue Bottle Coffee'},
              'categories': ['coffee-shop'],
              'source': 'osm',
              'distance': 42.5,
              'geometry': {
                'type': 'Point',
                'coordinates': [-122.4, 37.7],
              },
            },
          ];
      final places = await MapSocket.searchPlaces(37.7, -122.4, radius: 500, chains: ['blue-bottle']);
      expect(argsOf('searchPlaces'), {
        'latitude': 37.7,
        'longitude': -122.4,
        'radius': 500.0,
        'chains': ['blue-bottle'],
      });
      expect(places.single.name, 'Blue Bottle');
      expect(places.single.chain!.name, 'Blue Bottle Coffee');
      expect(places.single.distance, 42.5);
      expect(places.single.geometry!['type'], 'Point');
    });

    test('searchPlaces with no results', () async {
      responses['searchPlaces'] = (_) => <Object?>[];
      expect(await MapSocket.searchPlaces(1, 2, limit: 5, categories: ['cafe']), isEmpty);
      expect(argsOf('searchPlaces'), {
        'latitude': 1.0,
        'longitude': 2.0,
        'limit': 5,
        'categories': ['cafe'],
      });
    });

    test('getElevation maps points and units', () async {
      responses['getElevation'] = (_) => {
            'units': 'ft',
            'elevations': [
              {'latitude': 36.57, 'longitude': -118.29, 'elevation': 14505},
              {'latitude': 0, 'longitude': 0, 'elevation': null},
            ],
          };
      final result = await MapSocket.getElevation(
        const [Coordinate(36.57, -118.29), Coordinate(0, 0)],
        units: ElevationUnits.feet,
      );
      expect(argsOf('getElevation'), {
        'points': [
          {'latitude': 36.57, 'longitude': -118.29},
          {'latitude': 0.0, 'longitude': 0.0},
        ],
        'units': 'ft',
      });
      expect(result.units, ElevationUnits.feet);
      expect(result.elevations.first.elevation, 14505.0);
      expect(result.elevations.last.elevation, isNull);
    });

    test('getElevation rejects 0 or more than 100 points without calling native', () async {
      await expectLater(MapSocket.getElevation(const []), throwsA(isA<MapSocketException>()));
      await expectLater(
        MapSocket.getElevation(List.filled(101, const Coordinate(0, 0))),
        throwsA(isA<MapSocketException>().having((e) => e.code, 'code', 'invalid_request')),
      );
      expect(calls, isEmpty);
    });
  });

  group('elevation profile', () {
    const profileJson = <String, Object?>{
      'units': 'ft',
      'length': 4821.7,
      'minElevation': 8350,
      'maxElevation': 14505,
      'ascent': 6100.5,
      'descent': 12,
      'elevations': [
        {'latitude': 36.5785, 'longitude': -118.2923, 'distance': 0, 'elevation': 8350},
        {'latitude': 36.5868, 'longitude': -118.24, 'distance': 4821.7, 'elevation': null},
      ],
    };

    test('a line: sends the points, samples and units and parses the profile', () async {
      responses['getElevationProfile'] = (_) => profileJson;
      final profile = await MapSocket.getElevationProfile(
        line: const [Coordinate(36.5785, -118.2923), Coordinate(36.5868, -118.24)],
        samples: 2,
        units: ElevationUnits.feet,
      );
      expect(argsOf('getElevationProfile'), {
        'line': [
          {'latitude': 36.5785, 'longitude': -118.2923},
          {'latitude': 36.5868, 'longitude': -118.24},
        ],
        'samples': 2,
        'units': 'ft',
      });
      expect(profile.units, ElevationUnits.feet);
      expect(profile.length, 4821.7);
      expect(profile.minElevation, 8350.0);
      expect(profile.maxElevation, 14505.0);
      expect(profile.ascent, 6100.5);
      expect(profile.descent, 12.0);
      expect(profile.elevations, hasLength(2));
      expect(profile.elevations.first.distance, 0.0);
      expect(profile.elevations.first.elevation, 8350.0);
      expect(profile.elevations.last.latitude, 36.5868);
      expect(profile.elevations.last.elevation, isNull);
      expect(profile.raw['length'], 4821.7);
    });

    test('a polyline: sends polyline, precision and spacing', () async {
      responses['getElevationProfile'] = (_) => profileJson;
      await MapSocket.getElevationProfile(polyline: '_p~iF~ps|U_ulLnnqC', precision: 6, spacing: 25);
      expect(argsOf('getElevationProfile'), {
        'polyline': '_p~iF~ps|U_ulLnnqC',
        'precision': 6,
        'spacing': 25.0,
        'units': 'm',
      });
    });

    test('tolerates a sparse profile', () async {
      responses['getElevationProfile'] = (_) => <String, Object?>{'elevations': 'nope'};
      final profile = await MapSocket.getElevationProfile(polyline: 'abc');
      expect(profile.units, ElevationUnits.meters);
      expect(profile.length, isNull);
      expect(profile.ascent, isNull);
      expect(profile.elevations, isEmpty);
    });

    test('rejects bad arguments without calling native', () async {
      final bad = <Future<ElevationProfile> Function()>[
        () => MapSocket.getElevationProfile(),
        () => MapSocket.getElevationProfile(line: const [Coordinate(0, 0)], polyline: 'abc'),
        () => MapSocket.getElevationProfile(line: const [Coordinate(0, 0)]),
        () => MapSocket.getElevationProfile(line: List.filled(1001, const Coordinate(0, 0))),
        () => MapSocket.getElevationProfile(polyline: ''),
        () => MapSocket.getElevationProfile(polyline: 'abc', precision: 7),
        () => MapSocket.getElevationProfile(line: const [Coordinate(0, 0), Coordinate(1, 1)], precision: 5),
        () => MapSocket.getElevationProfile(polyline: 'abc', samples: 10, spacing: 5),
        () => MapSocket.getElevationProfile(polyline: 'abc', samples: 1),
        () => MapSocket.getElevationProfile(polyline: 'abc', samples: 101),
        () => MapSocket.getElevationProfile(polyline: 'abc', spacing: 0.5),
        () => MapSocket.getElevationProfile(polyline: 'abc', spacing: double.nan),
      ];
      for (final call in bad) {
        await expectLater(
          call(),
          throwsA(isA<MapSocketException>()
              .having((e) => e.code, 'code', 'invalid_request')
              .having((e) => e.status, 'status', 0)),
        );
      }
      expect(calls, isEmpty);
    });
  });

  group('geofence search and checks', () {
    test('searchGeofences sends only set filters and parses distance and task ids', () async {
      responses['searchGeofences'] = (_) => geofenceSearchJson;
      final geofences = await MapSocket.searchGeofences(37.8, -122.27, radius: 2000, tags: ['store'], limit: 5);
      expect(argsOf('searchGeofences'), {
        'latitude': 37.8,
        'longitude': -122.27,
        'radius': 2000.0,
        'tags': ['store'],
        'limit': 5,
      });
      expect(geofences, hasLength(2));
      expect(geofences.first.externalId, 'oak-01');
      expect(geofences.first.distance, 0.0);
      expect(geofences.first.externalProjectId, 'proj-1');
      expect(geofences.first.externalTaskId, 'task-2');
      expect(geofences.last.distance, 812.4);
      expect(geofences.last.externalProjectId, isNull);
    });

    test('searchGeofences with defaults and no results', () async {
      responses['searchGeofences'] = (_) => null;
      expect(await MapSocket.searchGeofences(1, 2), isEmpty);
      expect(argsOf('searchGeofences'), {'latitude': 1.0, 'longitude': 2.0});
    });

    test('a non-list result is an invalid_response', () async {
      responses['searchGeofences'] = (_) => {'geofences': []};
      await expectLater(
        MapSocket.searchGeofences(1, 2),
        throwsA(isA<MapSocketException>().having((e) => e.code, 'code', 'invalid_response')),
      );
    });

    test('checkPoints sends points with ids and the tag, and parses results in order', () async {
      responses['checkPoints'] = (_) => [
            {
              'id': 'stop-1',
              'latitude': 37.7749,
              'longitude': -122.4194,
              'inside': true,
              'geofences': [
                {
                  'id': 'gf_1',
                  'tag': 'store',
                  'externalId': 'sf-01',
                  'description': 'SF store',
                  'externalProjectId': 'proj-1',
                  'externalTaskId': 'task-1',
                },
              ],
            },
            {'latitude': 0, 'longitude': 0, 'inside': false, 'geofences': []},
            {
              'id': 'legacy',
              'latitude': 1,
              'longitude': 1,
              'geofences': [
                {'id': 'gf_9'},
              ]
            },
          ];
      final results = await MapSocket.checkPoints(
        const [CheckPoint(37.7749, -122.4194, id: 'stop-1'), CheckPoint(0, 0), CheckPoint(1, 1, id: 'legacy')],
        tag: 'store',
      );
      expect(argsOf('checkPoints'), {
        'points': [
          {'id': 'stop-1', 'latitude': 37.7749, 'longitude': -122.4194},
          {'latitude': 0.0, 'longitude': 0.0},
          {'id': 'legacy', 'latitude': 1.0, 'longitude': 1.0},
        ],
        'tag': 'store',
      });
      expect(results, hasLength(3));
      final first = results.first;
      expect(first.id, 'stop-1');
      expect(first.inside, isTrue);
      expect(first.latitude, 37.7749);
      expect(first.geofences.single.externalId, 'sf-01');
      expect(first.geofences.single.externalProjectId, 'proj-1');
      expect(first.geofences.single.externalTaskId, 'task-1');
      expect(first.geofences.single.metadata, isNull);
      expect(results[1].id, isNull);
      expect(results[1].inside, isFalse);
      expect(results[1].geofences, isEmpty);
      // No `inside` from the server: inferred from the geofences.
      expect(results[2].inside, isTrue);
    });

    test('checkPoints without a tag sends none', () async {
      responses['checkPoints'] = (_) => <Object?>[];
      await MapSocket.checkPoints(const [CheckPoint(1, 2)]);
      expect(argsOf('checkPoints'), {
        'points': [
          {'latitude': 1.0, 'longitude': 2.0},
        ],
      });
    });

    test('checkPoints rejects 0 or more than 1,000 points without calling native', () async {
      await expectLater(MapSocket.checkPoints(const []), throwsA(isA<MapSocketException>()));
      await expectLater(
        MapSocket.checkPoints(List.filled(1001, const CheckPoint(0, 0))),
        throwsA(isA<MapSocketException>().having((e) => e.code, 'code', 'invalid_request')),
      );
      expect(calls, isEmpty);
    });

    test('checkGeofence sends the geofence and point and parses the result', () async {
      responses['checkGeofence'] = (_) => {
            'inside': false,
            'distance': 42.5,
            'geofence': {
              'id': 'gf_1',
              'tag': 'store',
              'externalId': 'sf-01',
              'description': 'SF store',
              'externalProjectId': 'proj-1',
              'externalTaskId': 'task-1',
            },
          };
      final result = await MapSocket.checkGeofence('store', 'sf-01', 37.7749, -122.4194);
      expect(argsOf('checkGeofence'), {
        'tag': 'store',
        'externalId': 'sf-01',
        'latitude': 37.7749,
        'longitude': -122.4194,
      });
      expect(result.inside, isFalse);
      expect(result.distance, 42.5);
      expect(result.geofence!.externalId, 'sf-01');
      expect(result.geofence!.externalTaskId, 'task-1');
    });

    test('checkGeofence tolerates a sparse result and maps not_found', () async {
      responses['checkGeofence'] = (_) => <String, Object?>{};
      final sparse = await MapSocket.checkGeofence('store', 'sf-01', 0, 0);
      expect(sparse.inside, isFalse);
      expect(sparse.distance, isNull);
      expect(sparse.geofence, isNull);

      responses['checkGeofence'] = (_) => throw PlatformException(
            code: 'not_found',
            message: 'No such geofence.',
            details: {'status': 404, 'code': 'not_found', 'message': 'No such geofence.'},
          );
      await expectLater(
        MapSocket.checkGeofence('store', 'nope', 0, 0),
        throwsA(isA<MapSocketException>()
            .having((e) => e.status, 'status', 404)
            .having((e) => e.code, 'code', MapSocketErrorCode.notFound)),
      );
    });

    test('checkGeofence rejects an empty tag or externalId without calling native', () async {
      await expectLater(MapSocket.checkGeofence('', 'sf-01', 0, 0), throwsA(isA<MapSocketException>()));
      await expectLater(MapSocket.checkGeofence('store', '', 0, 0), throwsA(isA<MapSocketException>()));
      expect(calls, isEmpty);
    });
  });

  group('trips', () {
    test('startTrip maps options and parses the trip', () async {
      responses['startTrip'] = (_) => tripResultJson;
      final result = await MapSocket.startTrip(TripOptions(
        externalId: 'order-42',
        destinationGeofenceTag: 'store',
        destinationGeofenceExternalId: 'sf-01',
        mode: TripMode.car,
        approachingThreshold: 5,
        scheduledArrivalAt: DateTime.utc(2026, 12, 11, 11),
        metadata: const {'priority': 'high'},
      ));
      expect(argsOf('startTrip'), {
        'externalId': 'order-42',
        'destinationGeofenceTag': 'store',
        'destinationGeofenceExternalId': 'sf-01',
        'mode': 'car',
        'approachingThreshold': 5,
        'scheduledArrivalAt': '2026-12-11T11:00:00.000Z',
        'metadata': {'priority': 'high'},
      });
      final trip = result.trip;
      expect(trip.id, 'trp_1');
      expect(trip.mode, TripMode.car);
      expect(trip.status, TripStatus.started);
      expect(trip.destinationLocation, const Coordinate(37.7, -122.4));
      expect(trip.eta!.duration, 12.5);
      expect(trip.eta!.distance, 4200.0);
      expect(trip.delay!.delayed, isFalse);
      expect(trip.delay!.scheduledArrivalTimeDelay, -3.0);
      expect(result.events.single.type, GeoEventType.startedTrip);
      expect(result.events.single.trip, {'id': 'trp_1'});
    });

    test('startTrip sends only externalId when nothing else is set', () async {
      responses['startTrip'] = (_) => tripResultJson;
      await MapSocket.startTrip(const TripOptions(externalId: 'order-43'));
      expect(argsOf('startTrip'), {'externalId': 'order-43'});
    });

    test('scheduledArrivalAt is sent in UTC', () {
      final local = DateTime(2026, 12, 11, 11);
      expect(TripOptions(externalId: 'x', scheduledArrivalAt: local).toMap()['scheduledArrivalAt'],
          local.toUtc().toIso8601String());
    });

    test('updateTrip, completeTrip, cancelTrip', () async {
      responses['updateTrip'] = (_) => tripResultJson;
      responses['completeTrip'] = (_) => tripResultJson;
      responses['cancelTrip'] = (_) => tripResultJson;
      await MapSocket.updateTrip(const TripUpdate(status: TripStatus.arrived, mode: TripMode.foot), tripId: 'trp_1');
      await MapSocket.completeTrip();
      await MapSocket.cancelTrip(tripId: 'order-42');
      expect(argsOf('updateTrip'), {
        'tripId': 'trp_1',
        'update': {'status': 'arrived', 'mode': 'foot'},
      });
      expect(argsOf('completeTrip'), {'tripId': null});
      expect(argsOf('cancelTrip'), {'tripId': 'order-42'});
    });

    test('unknown trip status is kept raw', () async {
      responses['completeTrip'] = (_) => {
            'trip': {'id': 't', 'externalId': 'e', 'userId': 'u', 'status': 'teleported'},
          };
      final result = await MapSocket.completeTrip();
      expect(result.trip.status, isNull);
      expect(result.trip.rawStatus, 'teleported');
      expect(result.events, isEmpty);
    });

    test('a trip with stops and task ids', () async {
      responses['updateTrip'] = (_) => {'trip': stopsTripJson};
      final trip = (await MapSocket.updateTrip(const TripUpdate(status: TripStatus.started))).trip;
      expect(trip.externalProjectId, 'proj-1');
      expect(trip.externalTaskId, 'task-9');
      expect(trip.currentStopIndex, 1);
      // The non-map entry is dropped; the rest keep their API index, or their place in the list.
      expect(trip.stops, hasLength(3));

      final first = trip.stops[0];
      expect(first.index, 0);
      expect(first.externalId, 'drop-a');
      expect(first.geofenceTag, 'customer');
      expect(first.geofenceExternalId, 'c-1');
      expect(first.location, const Coordinate(37.77, -122.41));
      expect(first.radius, isNull);
      expect(first.status, TripStopStatus.arrived);
      expect(first.arrivedAt, '2026-12-11T10:10:00.000Z');
      expect(first.eta, isNull);

      final current = trip.currentStop!;
      expect(current.externalId, 'drop-b');
      expect(current.radius, 75.0);
      expect(current.status, TripStopStatus.approaching);
      expect(current.eta!.duration, 4.5);
      expect(current.eta!.distance, 1200.0);

      final odd = trip.stops[2];
      expect(odd.index, 3);
      expect(odd.status, isNull);
      expect(odd.rawStatus, 'rerouted');
      expect(odd.location, isNull);
    });

    test('a single-destination trip has no stops', () async {
      responses['startTrip'] = (_) => tripResultJson;
      final trip = (await MapSocket.startTrip(const TripOptions(externalId: 'order-42'))).trip;
      expect(trip.stops, isEmpty);
      expect(trip.currentStopIndex, isNull);
      expect(trip.currentStop, isNull);
      expect(trip.externalProjectId, isNull);
      expect(trip.externalTaskId, isNull);
    });

    test('currentStop is null when the index is out of range', () {
      final trip = Trip.fromJson({...stopsTripJson, 'currentStopIndex': 9});
      expect(trip.currentStop, isNull);
      expect(Trip.fromJson({...stopsTripJson, 'stops': 'nope'}).stops, isEmpty);
    });

    test('getActiveTripId', () async {
      responses['getActiveTripId'] = (_) => 'trp_1';
      expect(await MapSocket.getActiveTripId(), 'trp_1');
    });

    test('a non-map result is an invalid_response', () async {
      responses['startTrip'] = (_) => 'oops';
      await expectLater(
        MapSocket.startTrip(const TripOptions(externalId: 'x')),
        throwsA(isA<MapSocketException>().having((e) => e.code, 'code', 'invalid_response')),
      );
    });
  });

  group('error mapping', () {
    test('PlatformException without details', () {
      final e = MapSocketException.fromPlatformException(PlatformException(code: 'boom', message: 'Broke.'));
      expect(e, const MapSocketException(status: 0, code: 'boom', message: 'Broke.'));
      expect(e.retryAfter, isNull);
    });

    test('details win over the top-level code and message', () {
      final e = MapSocketException.fromPlatformException(PlatformException(
        code: 'x',
        message: 'y',
        details: {'status': 402, 'code': 'plan_limit', 'message': 'Upgrade your plan.', 'retryAfter': null},
      ));
      expect(e.status, 402);
      expect(e.code, 'plan_limit');
      expect(e.message, 'Upgrade your plan.');
      expect(e.isRetryable, isFalse);
    });

    test('isRetryable follows the spec', () {
      MapSocketException err(int status, String code) => MapSocketException(status: status, code: code, message: '');
      expect(err(429, 'rate_limited').isRetryable, isTrue);
      expect(err(429, 'monthly_quota_exceeded').isRetryable, isFalse);
      expect(err(503, 'server_error').isRetryable, isTrue);
      expect(err(0, 'network_error').isRetryable, isTrue);
      expect(err(400, 'invalid_request').isRetryable, isFalse);
    });

    test('toString includes retryAfter when present', () {
      expect(const MapSocketException(status: 429, code: 'rate_limited', message: 'm', retryAfter: 2).toString(),
          'MapSocketException(status: 429, code: rate_limited, message: m, retryAfter: 2.0)');
    });
  });

  group('streams', () {
    void pushEvents(List<Object?> payloads) {
      messenger.setMockStreamHandler(
        MapSocket.eventChannel,
        MockStreamHandler.inline(onListen: (arguments, sink) {
          for (final p in payloads) {
            sink.success(p);
          }
          sink.endOfStream();
        }),
      );
    }

    final eventsPayload = <String, Object?>{
      'type': 'events',
      'events': trackResultJson['events'],
      'user': (trackResultJson['user']),
    };
    const locationPayload = <String, Object?>{
      'type': 'location',
      'location': {
        'latitude': 37.7749,
        'longitude': -122.4194,
        'accuracy': 8.0,
        'recordedAtMillis': 1796983200000,
        'speed': null,
        'mocked': false,
      },
      'stopped': true,
      'status': 'skipped',
      'skipReason': 'stationary',
    };
    const errorPayload = <String, Object?>{
      'type': 'error',
      'status': 503,
      'code': 'server_error',
      'message': 'Unavailable',
      'retryAfter': null,
    };

    test('events stream yields typed batches', () async {
      pushEvents([eventsPayload, locationPayload, errorPayload]);
      final batches = await MapSocket.events.toList();
      expect(batches, hasLength(1));
      expect(batches.single.events.first.type, GeoEventType.enteredGeofence);
      expect(batches.single.user!.userId, 'courier-118');
    });

    test('locations stream yields typed updates', () async {
      pushEvents([eventsPayload, locationPayload, errorPayload]);
      final updates = await MapSocket.locations.toList();
      final update = updates.single;
      expect(update.status, LocationUpdateStatus.skipped);
      expect(update.skipReason, 'stationary');
      expect(update.stopped, isTrue);
      expect(update.location.latitude, 37.7749);
      expect(update.location.accuracy, 8.0);
      expect(update.location.speed, isNull);
      expect(update.location.mocked, isFalse);
      expect(update.location.recordedAt, DateTime.fromMillisecondsSinceEpoch(1796983200000, isUtc: true));
    });

    test('errors stream yields MapSocketException', () async {
      pushEvents([eventsPayload, locationPayload, errorPayload]);
      final errors = await MapSocket.errors.toList();
      expect(errors.single, const MapSocketException(status: 503, code: 'server_error', message: 'Unavailable'));
    });

    test('one native subscription feeds every stream; junk payloads are ignored', () async {
      var listens = 0;
      final controller = StreamController<Object?>();
      messenger.setMockStreamHandler(
        MapSocket.eventChannel,
        MockStreamHandler.inline(onListen: (arguments, sink) {
          listens++;
          controller.stream.listen(sink.success, onDone: sink.endOfStream);
        }),
      );
      final events = <GeoEventBatch>[];
      final locations = <LocationUpdate>[];
      final errors = <MapSocketException>[];
      final subs = [
        MapSocket.events.listen(events.add),
        MapSocket.locations.listen(locations.add),
        MapSocket.errors.listen(errors.add),
      ];
      controller
        ..add('not a map')
        ..add({'type': 'mystery'})
        ..add(eventsPayload)
        ..add(locationPayload)
        ..add(errorPayload);
      await controller.close();
      await pumpEventQueue();
      expect(listens, 1);
      expect(events, hasLength(1));
      expect(locations, hasLength(1));
      expect(errors, hasLength(1));
      for (final s in subs) {
        await s.cancel();
      }
    });
  });

  group('models', () {
    test('AttestationVerdict reads known values and keeps unknown ones as other', () {
      expect(AttestationVerdict.fromName('passed'), AttestationVerdict.passed);
      expect(AttestationVerdict.fromName('failed'), AttestationVerdict.failed);
      expect(AttestationVerdict.fromName('unknown'), AttestationVerdict.unknown);
      expect(AttestationVerdict.fromName('other'), AttestationVerdict.other);
      // Missing or empty reads as unknown, as on the native SDKs.
      expect(AttestationVerdict.fromName(null), AttestationVerdict.unknown);
      expect(AttestationVerdict.fromName(''), AttestationVerdict.unknown);
      expect(DeviceAttestation.fromJson({'platform': 'ios'})!.verdict, AttestationVerdict.unknown);
      final device = DeviceAttestation.fromJson({'platform': 'android', 'verdict': 'suspicious'})!;
      expect(device.verdict, AttestationVerdict.other);
      expect(device.rawVerdict, 'suspicious');
      expect(device.expiresAt, isNull);
    });

    test('GeoEventType round-trips every API value', () {
      for (final t in GeoEventType.values.where((t) => t != GeoEventType.unknown)) {
        expect(GeoEventType.fromValue(t.value), t);
      }
      expect(GeoEventType.fromValue('unknown'), GeoEventType.unknown);
      expect(GeoEventType.fromValue(null), GeoEventType.unknown);
    });

    test('the trip stop and fraud check event types', () {
      expect(GeoEventType.fromValue('user.approaching_trip_stop'), GeoEventType.approachingTripStop);
      expect(GeoEventType.fromValue('user.arrived_at_trip_stop'), GeoEventType.arrivedAtTripStop);
      expect(GeoEventType.fromValue('user.failed_fraud_check'), GeoEventType.failedFraudCheck);
    });

    test('GeoEvent.data and tripStop', () {
      final event = GeoEvent.fromJson({
        'id': 'evt_3',
        'type': 'user.arrived_at_trip_stop',
        'userId': 'courier-118',
        'trip': {'id': 'trp_2'},
        'data': {
          'stopIndex': 1,
          'stopCount': 3,
          'stop': {
            'externalId': 'drop-b',
            'status': 'arrived',
            'location': {
              'type': 'Point',
              'coordinates': [-122.27, 37.80],
            },
            'arrivedAt': '2026-12-11T10:30:00.000Z',
          },
        },
      });
      expect(event.type, GeoEventType.arrivedAtTripStop);
      expect(event.data!['stopCount'], 3);
      final tripStop = event.tripStop!;
      expect(tripStop.stopIndex, 1);
      expect(tripStop.stopCount, 3);
      // The stop has no index of its own here: it takes stopIndex.
      expect(tripStop.stop.index, 1);
      expect(tripStop.stop.externalId, 'drop-b');
      expect(tripStop.stop.status, TripStopStatus.arrived);
      expect(tripStop.stop.location, const Coordinate(37.80, -122.27));
    });

    test('GeoEvent.data is free-form; tripStop needs a stop object', () {
      final fraud = GeoEvent.fromJson({
        'id': 'evt_4',
        'type': 'user.failed_fraud_check',
        'userId': 'u',
        'data': {
          'reasons': ['mocked'],
        },
      });
      expect(fraud.type, GeoEventType.failedFraudCheck);
      expect(fraud.data, {
        'reasons': ['mocked'],
      });
      expect(fraud.tripStop, isNull);
      expect(GeoEvent.fromJson({'id': 'e', 'type': 'user.entered_geofence'}).data, isNull);
      expect(GeoEvent.fromJson({'id': 'e', 'data': 'not a map'}).data, isNull);
      expect(
          GeoEvent.fromJson({
            'id': 'e',
            'data': {'stop': 'nope'}
          }).tripStop,
          isNull);
    });

    test('TrackedUser.trip', () {
      final user = TrackedUser.fromJson({'userId': 'courier-118', 'trip': stopsTripJson})!;
      expect(user.trip!.id, 'trp_2');
      expect(user.trip!.currentStop!.externalId, 'drop-b');
      expect(TrackedUser.fromJson({'userId': 'u'})!.trip, isNull);
      expect(TrackedUser.fromJson({'userId': 'u', 'trip': 'nope'})!.trip, isNull);
    });

    test('GeofenceRef and Geofence task ids are optional', () {
      final ref = GeofenceRef.fromJson({'id': 'gf_1', 'externalProjectId': 'p', 'externalTaskId': 7})!;
      expect(ref.externalProjectId, 'p');
      expect(ref.externalTaskId, isNull);
      final geofence = Geofence.fromJson({'id': 'gf_1', 'distance': 'far'});
      expect(geofence.distance, isNull);
      expect(geofence.externalProjectId, isNull);
    });

    test('TripStopStatus.fromName', () {
      for (final s in TripStopStatus.values) {
        expect(TripStopStatus.fromName(s.name), s);
      }
      expect(TripStopStatus.fromName('teleported'), isNull);
      expect(TripStopStatus.fromName(null), isNull);
    });

    test('CheckPoint toMap and equality', () {
      expect(const CheckPoint(1, 2).toMap(), {'latitude': 1.0, 'longitude': 2.0});
      expect(const CheckPoint(1, 2, id: 'a').toMap(), {'id': 'a', 'latitude': 1.0, 'longitude': 2.0});
      expect(const CheckPoint(1, 2, id: 'a'), const CheckPoint(1, 2, id: 'a'));
      expect(const CheckPoint(1, 2, id: 'a') == const CheckPoint(1, 2), isFalse);
    });

    test('Coordinate reads plain and GeoJSON shapes', () {
      expect(Coordinate.fromJson({'latitude': 1, 'longitude': 2}), const Coordinate(1, 2));
      expect(
          Coordinate.fromJson({
            'type': 'Point',
            'coordinates': [2, 1],
          }),
          const Coordinate(1, 2));
      expect(Coordinate.fromJson({'coordinates': []}), isNull);
      expect(Coordinate.fromJson(null), isNull);
    });

    test('TrackingOptions equality and copyWith keep the preset', () {
      expect(TrackingOptions.responsive, TrackingOptions.responsive.copyWith());
      expect(TrackingOptions.responsive.copyWith(stopWhenStationary: false).preset, 'responsive');
      expect(TrackingOptions.efficient == TrackingOptions.responsive, isFalse);
    });

    test('ElevationUnits values', () {
      expect(ElevationUnits.meters.value, 'm');
      expect(ElevationUnits.fromValue('ft'), ElevationUnits.feet);
      expect(ElevationUnits.fromValue(null), ElevationUnits.meters);
    });
  });
}
