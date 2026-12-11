import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mapsocket_flutter/mapsocket_flutter.dart';

/// Pass your publishable key with `--dart-define=MAPSOCKET_KEY=pk_live_…`. Never put a secret (sk_) key in an app.
const publishableKey = String.fromEnvironment('MAPSOCKET_KEY', defaultValue: 'pk_live_example');

void main() {
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MapSocket example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _log = <String>[];
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _userId = TextEditingController(text: 'example-user-1');
  bool _tracking = false;
  PermissionStatus _permission = PermissionStatus.notDetermined;

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(MapSocket.events.listen((batch) {
        for (final e in batch.events) {
          _add('event ${e.rawType} ${e.geofence?.externalId ?? e.place?.name ?? ''}');
        }
      }))
      ..add(MapSocket.locations.listen((u) {
        final l = u.location;
        _add('location ${u.status.name}${u.skipReason == null ? '' : ' (${u.skipReason})'} '
            '${l.latitude.toStringAsFixed(5)}, ${l.longitude.toStringAsFixed(5)}');
      }))
      ..add(MapSocket.errors.listen((e) => _add('error ${e.code}: ${e.message}')));
    unawaited(_setUp());
  }

  Future<void> _setUp() async {
    await _guard('initialize', () async {
      await MapSocket.initialize(publishableKey, options: const MapSocketOptions(logLevel: LogLevel.debug));
      final saved = await MapSocket.getUserId();
      if (saved != null) _userId.text = saved;
      final permission = await MapSocket.getPermissionStatus();
      final tracking = await MapSocket.isTracking();
      setState(() {
        _permission = permission;
        _tracking = tracking;
      });
    });
  }

  void _add(String line) {
    if (!mounted) return;
    setState(() => _log.insert(0, '${TimeOfDay.now().format(context)}  $line'));
  }

  Future<void> _guard(String label, Future<void> Function() body) async {
    try {
      await body();
    } on MapSocketException catch (e) {
      _add('$label failed: ${e.code} (${e.status}) ${e.message}');
    }
  }

  Future<void> _requestPermissions() => _guard('requestPermissions', () async {
        final status = await MapSocket.requestPermissions(background: true);
        setState(() => _permission = status);
        _add('permission ${status.name}');
      });

  Future<void> _trackOnce() => _guard('trackOnce', () async {
        await MapSocket.setUserId(_userId.text.trim());
        final result = await MapSocket.trackOnce();
        _add('trackOnce: ${result.events.length} events, place ${result.place?.name ?? '-'}, '
            'country ${result.country?.code ?? '-'}');
      });

  Future<void> _toggleTracking() => _guard('tracking', () async {
        if (_tracking) {
          await MapSocket.stopTracking();
        } else {
          await MapSocket.setUserId(_userId.text.trim());
          await MapSocket.startTracking(TrackingOptions.responsive);
        }
        final tracking = await MapSocket.isTracking();
        setState(() => _tracking = tracking);
        _add(tracking ? 'tracking started (responsive)' : 'tracking stopped');
      });

  Future<void> _context() => _guard('getContext', () async {
        final c = await MapSocket.getContext(37.7749, -122.4194);
        _add('context: ${c.geofences.length} geofences, ${c.country?.name ?? '-'} / ${c.state?.name ?? '-'}');
      });

  Future<void> _elevation() => _guard('getElevation', () async {
        final r = await MapSocket.getElevation(const [Coordinate(36.5785, -118.2923)]);
        _add('elevation: ${r.elevations.first.elevation} ${r.units.value}');
      });

  @override
  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _userId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('MapSocket')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _userId,
              decoration: const InputDecoration(labelText: 'User id', border: OutlineInputBorder()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Permission: ${_permission.name} · Tracking: ${_tracking ? 'on' : 'off'}'),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(onPressed: _requestPermissions, child: const Text('Permissions')),
                FilledButton(onPressed: _trackOnce, child: const Text('Track once')),
                FilledButton(
                  onPressed: _toggleTracking,
                  child: Text(_tracking ? 'Stop tracking' : 'Start tracking'),
                ),
                OutlinedButton(onPressed: _context, child: const Text('Context')),
                OutlinedButton(onPressed: _elevation, child: const Text('Elevation')),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: _log.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(_log[i], style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
