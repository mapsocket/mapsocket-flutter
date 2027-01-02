import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'exception.dart';
import 'models.dart';
import 'options.dart';

/// The MapSocket Flutter plugin. A thin layer over the native MapSocket iOS and Android SDKs, which do the tracking,
/// queueing and retries.
///
/// ```dart
/// await MapSocket.initialize('pk_live_example');
/// await MapSocket.setUserId('courier-118');
/// await MapSocket.requestPermissions(background: true);
/// await MapSocket.startTracking(TrackingOptions.responsive);
/// MapSocket.events.listen((batch) => print(batch.events.map((e) => e.type)));
/// ```
abstract final class MapSocket {
  /// The plugin version, sent as `User-Agent: mapsocket-flutter/<version>` where the native SDK allows it.
  static const version = '0.2.0';
  static const userAgent = 'mapsocket-flutter/$version';

  static const secretKeyMessage = 'Secret keys must never ship in apps; use a publishable key (pk_live_…)';

  @visibleForTesting
  static const MethodChannel channel = MethodChannel('com.mapsocket/flutter');

  @visibleForTesting
  static const EventChannel eventChannel = EventChannel('com.mapsocket/flutter/events');

  static Stream<Map<String, Object?>>? _stream;

  /// Forgets the shared event stream, so the next listener subscribes afresh. For tests.
  @visibleForTesting
  static void resetForTesting() {
    _stream = null;
  }

  static Stream<Map<String, Object?>> get _payloads => _stream ??=
      eventChannel.receiveBroadcastStream().where((e) => e is Map).map((e) => asJsonMap(e)).asBroadcastStream();

  static Future<T?> _invoke<T>(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw MapSocketException.fromPlatformException(e);
    }
  }

  static Future<List<Map<String, Object?>>> _invokeList(String method, [Map<String, Object?>? arguments]) async {
    final result = await _invoke<Object?>(method, arguments);
    if (result != null && result is! List) {
      throw MapSocketException(
        status: 0,
        code: MapSocketErrorCode.invalidResponse,
        message: '$method returned ${result.runtimeType}, expected a list.',
      );
    }
    return (result as List<Object?>? ?? const []).whereType<Map<Object?, Object?>>().map(asJsonMap).toList();
  }

  static Never _invalid(String message) =>
      throw MapSocketException(status: 0, code: MapSocketErrorCode.invalidRequest, message: message);

  static Future<Map<String, Object?>> _invokeMap(String method, [Map<String, Object?>? arguments]) async {
    final result = await _invoke<Object?>(method, arguments);
    if (result is! Map) {
      throw MapSocketException(
        status: 0,
        code: MapSocketErrorCode.invalidResponse,
        message: '$method returned ${result.runtimeType}, expected a map.',
      );
    }
    return asJsonMap(result);
  }

  // ---------------------------------------------------------------- setup

  /// Sets the key and options, and resumes tracking if it was on when the app last ran. With
  /// [MapSocketOptions.attestation], the native SDK also starts device attestation (App Attest / Play Integrity) in
  /// the background.
  ///
  /// Throws [MapSocketException] `secret_key_not_allowed` for an `sk_` key (checked here, before the native SDK
  /// sees it), `invalid_key` for an empty one, and `invalid_request` for a [MapSocketOptions.cloudProjectNumber]
  /// that isn't positive.
  static Future<void> initialize(String publishableKey, {MapSocketOptions options = const MapSocketOptions()}) async {
    final key = publishableKey.trim();
    if (key.isEmpty) {
      throw const MapSocketException(
        status: 0,
        code: MapSocketErrorCode.invalidKey,
        message: 'The publishable key is empty.',
      );
    }
    if (key.startsWith('sk_')) {
      throw const MapSocketException(
        status: 0,
        code: MapSocketErrorCode.secretKeyNotAllowed,
        message: secretKeyMessage,
      );
    }
    final cloudProjectNumber = options.cloudProjectNumber;
    if (cloudProjectNumber != null && cloudProjectNumber <= 0) {
      throw const MapSocketException(
        status: 0,
        code: MapSocketErrorCode.invalidRequest,
        message: 'cloudProjectNumber must be a positive Google Cloud project number.',
      );
    }
    await _invoke<void>('initialize', {
      'publishableKey': key,
      ...options.toMap(),
      'userAgent': userAgent,
    });
  }

  // ---------------------------------------------------------------- user

  /// Your id for the person or device (1–128 characters). Required before tracking. Persisted. Null clears it.
  static Future<void> setUserId(String? userId) => _invoke<void>('setUserId', {'userId': userId});

  static Future<String?> getUserId() => _invoke<String>('getUserId');

  /// Sent as `description` with every location (≤256 characters). Persisted. Null clears it.
  static Future<void> setDescription(String? description) =>
      _invoke<void>('setDescription', {'description': description});

  /// Sent as `metadata` with every location (≤32 keys, JSON values). Persisted. Null clears it.
  static Future<void> setMetadata(Map<String, Object?>? metadata) =>
      _invoke<void>('setMetadata', {'metadata': metadata});

  // ---------------------------------------------------------------- permissions

  /// The current location permission. Doesn't need [initialize].
  static Future<PermissionStatus> getPermissionStatus() async =>
      PermissionStatus.fromName(await _invoke<String>('getPermissionStatus'));

  /// Asks for foreground location, then (with [background]) Always / "Allow all the time". Returns the resulting
  /// status. Doesn't need [initialize].
  ///
  /// Android 11+ sends the user to Settings for background access; on Android 13+ notification permission is asked
  /// with the first step (the `continuous` preset's notification).
  static Future<PermissionStatus> requestPermissions({bool background = false}) async =>
      PermissionStatus.fromName(await _invoke<String>('requestPermissions', {'background': background}));

  // ---------------------------------------------------------------- tracking

  /// Gets one fresh location and sends it (one `POST /v1/track`).
  static Future<TrackResult> trackOnce() async => TrackResult.fromJson(await _invokeMap('trackOnce'));

  /// Starts background tracking with a preset ([TrackingOptions.efficient], [TrackingOptions.responsive],
  /// [TrackingOptions.continuous]) or custom options. Persisted: tracking resumes after the app restarts, as far as
  /// the OS allows.
  ///
  /// Throws `not_initialized`, `missing_user_id` and (Android) `permission_denied`.
  static Future<void> startTracking([TrackingOptions options = TrackingOptions.responsive]) =>
      _invoke<void>('startTracking', options.toMap());

  static Future<void> stopTracking() => _invoke<void>('stopTracking');

  static Future<bool> isTracking() async => await _invoke<bool>('isTracking') ?? false;

  // ---------------------------------------------------------------- listening

  /// Events (geofence entries, trip arrivals…) from every track call, with the user after it.
  static Stream<GeoEventBatch> get events => _payloads.where((p) => p['type'] == 'events').map(GeoEventBatch.fromJson);

  /// Every location fix the SDK handled, sent or not.
  static Stream<LocationUpdate> get locations =>
      _payloads.where((p) => p['type'] == 'location').map(LocationUpdate.fromJson);

  /// Background tracking errors (iOS also reports `trackOnce` failures here).
  static Stream<MapSocketException> get errors => _payloads.where((p) => p['type'] == 'error').map(errorFromJson);

  // ---------------------------------------------------------------- context, places, geofences, elevation

  /// The geofences, place, country and state at a point (`GET /v1/context`). Stateless.
  static Future<ContextResult> getContext(double latitude, double longitude) async =>
      ContextResult.fromJson(await _invokeMap('getContext', {'latitude': latitude, 'longitude': longitude}));

  /// Places near a point, nearest first (`GET /v1/search/places`). [radius] in meters (default 1000, max 10,000),
  /// [limit] default 10 (max 100).
  static Future<List<Place>> searchPlaces(
    double latitude,
    double longitude, {
    double? radius,
    int? limit,
    List<String>? chains,
    List<String>? categories,
  }) async {
    final result = await _invoke<List<Object?>>('searchPlaces', {
      'latitude': latitude,
      'longitude': longitude,
      if (radius != null) 'radius': radius,
      if (limit != null) 'limit': limit,
      if (chains != null) 'chains': chains,
      if (categories != null) 'categories': categories,
    });
    return (result ?? const []).whereType<Map<Object?, Object?>>().map(Place.fromJson).toList();
  }

  /// The project's geofences near a point, nearest first, each with its [Geofence.distance] (meters to its edge, 0
  /// inside) (`GET /v1/search/geofences`). [radius] in meters (default 1000, max 50,000), [tags] keeps geofences with
  /// one of these tags, [limit] default 50 (max 100). Stateless.
  static Future<List<Geofence>> searchGeofences(
    double latitude,
    double longitude, {
    double? radius,
    List<String>? tags,
    int? limit,
  }) async {
    final result = await _invokeList('searchGeofences', {
      'latitude': latitude,
      'longitude': longitude,
      if (radius != null) 'radius': radius,
      if (tags != null) 'tags': tags,
      if (limit != null) 'limit': limit,
    });
    return result.map(Geofence.fromJson).toList();
  }

  /// Which of the project's enabled geofences each of 1–1,000 points is inside (`POST /v1/geofences/check`), in the
  /// order of [points]. [tag] keeps geofences with this tag. Stateless: no user is updated and no events fire.
  static Future<List<PointCheckResult>> checkPoints(List<CheckPoint> points, {String? tag}) async {
    if (points.isEmpty || points.length > 1000) _invalid('checkPoints takes 1–1,000 points.');
    final result = await _invokeList('checkPoints', {
      'points': points.map((p) => p.toMap()).toList(),
      if (tag != null) 'tag': tag,
    });
    return result.map(PointCheckResult.fromJson).toList();
  }

  /// Whether a point is inside one geofence, and how far it is from its edge
  /// (`GET /v1/geofences/{tag}/{externalId}/check`). Checks a disabled geofence too. Stateless.
  ///
  /// Throws [MapSocketException] 404 `not_found` when the project has no such geofence.
  static Future<GeofenceCheckResult> checkGeofence(
    String tag,
    String externalId,
    double latitude,
    double longitude,
  ) async {
    if (tag.isEmpty || externalId.isEmpty) _invalid('checkGeofence needs a tag and an externalId.');
    return GeofenceCheckResult.fromJson(await _invokeMap('checkGeofence', {
      'tag': tag,
      'externalId': externalId,
      'latitude': latitude,
      'longitude': longitude,
    }));
  }

  /// Ground elevation for 1–100 points (`GET /v1/elevation`).
  static Future<ElevationResult> getElevation(
    List<Coordinate> points, {
    ElevationUnits units = ElevationUnits.meters,
  }) async {
    if (points.isEmpty || points.length > 100) {
      throw const MapSocketException(
        status: 0,
        code: MapSocketErrorCode.invalidRequest,
        message: 'getElevation takes 1–100 points.',
      );
    }
    return ElevationResult.fromJson(await _invokeMap('getElevation', {
      'points': points.map((p) => p.toMap()).toList(),
      'units': units.value,
    }));
  }

  /// The elevation profile along a line (`POST /v1/elevation/profile`): evenly spaced samples, the line's length,
  /// the lowest and highest point, and the total ascent and descent. One API call, whatever the line's length.
  ///
  /// Give the line as exactly one of [line] (2–1,000 points, in order) or [polyline] (Google's encoded polyline, as
  /// routing engines return it; [precision] is the decimal places it was encoded with, 5 (the API's default) or 6).
  ///
  /// Give at most one of [samples] (2–100, the first at the start and the last at the end) and [spacing] (meters
  /// between samples, at least 1, plus one at the end; more than 100 samples that way is a 400). With neither, the
  /// API takes 100 samples. [units] is for the elevations and totals; distances are always meters.
  static Future<ElevationProfile> getElevationProfile({
    List<Coordinate>? line,
    String? polyline,
    int? precision,
    int? samples,
    double? spacing,
    ElevationUnits units = ElevationUnits.meters,
  }) async {
    if ((line == null) == (polyline == null)) _invalid('getElevationProfile takes either a line or a polyline.');
    if (line != null && (line.length < 2 || line.length > 1000)) {
      _invalid('getElevationProfile takes 2–1,000 points.');
    }
    if (polyline != null && (polyline.isEmpty || polyline.length > 20000)) {
      _invalid('polyline must be 1–20,000 characters.');
    }
    if (precision != null && polyline == null) _invalid('precision is only for a polyline.');
    if (precision != null && precision != 5 && precision != 6) _invalid('precision must be 5 or 6.');
    if (samples != null && spacing != null) _invalid('Give samples or spacing, not both.');
    if (samples != null && (samples < 2 || samples > 100)) _invalid('samples must be 2–100.');
    if (spacing != null && !(spacing.isFinite && spacing >= 1)) _invalid('spacing must be at least 1 meter.');
    return ElevationProfile.fromJson(await _invokeMap('getElevationProfile', {
      if (line != null) 'line': line.map((p) => p.toMap()).toList(),
      if (polyline != null) 'polyline': polyline,
      if (precision != null) 'precision': precision,
      if (samples != null) 'samples': samples,
      if (spacing != null) 'spacing': spacing,
      'units': units.value,
    }));
  }

  // ---------------------------------------------------------------- trips

  /// Starts a trip for the current user and remembers it as the active trip.
  static Future<TripResult> startTrip(TripOptions options) async =>
      TripResult.fromJson(await _invokeMap('startTrip', options.toMap()));

  /// Updates a trip (default: the active one).
  static Future<TripResult> updateTrip(TripUpdate update, {String? tripId}) async =>
      TripResult.fromJson(await _invokeMap('updateTrip', {'tripId': tripId, 'update': update.toMap()}));

  /// Sets a trip (default: the active one) to `completed`.
  static Future<TripResult> completeTrip({String? tripId}) async =>
      TripResult.fromJson(await _invokeMap('completeTrip', {'tripId': tripId}));

  /// Sets a trip (default: the active one) to `canceled`.
  static Future<TripResult> cancelTrip({String? tripId}) async =>
      TripResult.fromJson(await _invokeMap('cancelTrip', {'tripId': tripId}));

  /// The trip started with [startTrip], until it is completed or canceled.
  static Future<String?> getActiveTripId() => _invoke<String>('getActiveTripId');
}
