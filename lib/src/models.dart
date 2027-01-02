// Response models. They parse the API's JSON (as handed over by the native SDKs) leniently: unknown fields are
// ignored, missing optional ones are null, so an API that adds or drops a field never breaks an app. Every model
// that maps an API object keeps the original in `raw`. Timestamps are the ISO-8601 strings the API sends.

import 'exception.dart';
import 'options.dart';

/// Deep-converts what the platform channel hands over (`Map<Object?, Object?>`, `List<Object?>`) into
/// `Map<String, Object?>` / `List<Object?>`.
Object? normalizeJson(Object? value) {
  if (value is Map) {
    return <String, Object?>{for (final e in value.entries) e.key.toString(): normalizeJson(e.value)};
  }
  if (value is List) {
    return value.map(normalizeJson).toList();
  }
  return value;
}

Map<String, Object?> asJsonMap(Object? value) =>
    value is Map ? normalizeJson(value) as Map<String, Object?> : const <String, Object?>{};

Map<String, Object?>? _mapOrNull(Object? v) => v is Map ? asJsonMap(v) : null;

List<Map<String, Object?>> _mapList(Object? v) =>
    v is List ? v.whereType<Map<Object?, Object?>>().map(asJsonMap).toList() : const <Map<String, Object?>>[];

List<String> _stringList(Object? v) => v is List ? v.whereType<String>().toList() : const <String>[];

double? _double(Object? v) => v is num ? v.toDouble() : null;

int? _int(Object? v) => v is num ? v.toInt() : null;

String? _string(Object? v) => v is String ? v : null;

bool? _bool(Object? v) => v is bool ? v : null;

/// A latitude/longitude pair (WGS 84 degrees).
class Coordinate {
  const Coordinate(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// From `{latitude, longitude}` or a GeoJSON Point (`coordinates: [longitude, latitude]`).
  static Coordinate? fromJson(Object? json) {
    if (json is! Map) return null;
    final m = asJsonMap(json);
    final coords = m['coordinates'];
    if (coords is List && coords.length >= 2 && coords[0] is num && coords[1] is num) {
      return Coordinate((coords[1] as num).toDouble(), (coords[0] as num).toDouble());
    }
    final lat = _double(m['latitude']);
    final lng = _double(m['longitude']);
    if (lat == null || lng == null) return null;
    return Coordinate(lat, lng);
  }

  Map<String, Object?> toMap() => {'latitude': latitude, 'longitude': longitude};

  @override
  bool operator ==(Object other) => other is Coordinate && other.latitude == latitude && other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'Coordinate($latitude, $longitude)';
}

/// Event types. [unknown] keeps apps working when the API adds a type; read [GeoEvent.rawType] then.
enum GeoEventType {
  enteredGeofence('user.entered_geofence'),
  exitedGeofence('user.exited_geofence'),
  dwelledInGeofence('user.dwelled_in_geofence'),
  enteredPlace('user.entered_place'),
  exitedPlace('user.exited_place'),
  enteredRegionCountry('user.entered_region_country'),
  exitedRegionCountry('user.exited_region_country'),
  enteredRegionState('user.entered_region_state'),
  exitedRegionState('user.exited_region_state'),
  enteredBeacon('user.entered_beacon'),
  exitedBeacon('user.exited_beacon'),
  startedTrip('user.started_trip'),
  updatedTrip('user.updated_trip'),
  approachingTripDestination('user.approaching_trip_destination'),
  arrivedAtTripDestination('user.arrived_at_trip_destination'),
  arrivedAtWrongTripDestination('user.arrived_at_wrong_trip_destination'),

  /// Trips with stops: the current stop's ETA reached the approaching threshold. See [GeoEvent.tripStop].
  approachingTripStop('user.approaching_trip_stop'),

  /// Trips with stops: the user reached the current stop. For the last stop it comes with [arrivedAtTripDestination].
  arrivedAtTripStop('user.arrived_at_trip_stop'),
  stoppedTrip('user.stopped_trip'),

  /// The location failed the project's fraud checks.
  failedFraudCheck('user.failed_fraud_check'),
  unknown('unknown');

  const GeoEventType(this.value);

  /// The API string, e.g. `user.entered_geofence`.
  final String value;

  static GeoEventType fromValue(String? value) =>
      values.firstWhere((t) => t.value == value && t != unknown, orElse: () => unknown);
}

/// A place chain (brand), e.g. `starbucks` / `Starbucks`.
class Chain {
  const Chain({this.slug, this.name});

  final String? slug;
  final String? name;

  static Chain? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return Chain(slug: _string(m['slug']), name: _string(m['name']));
  }
}

/// A geofence as embedded in events, users and geofence checks.
class GeofenceRef {
  const GeofenceRef({
    required this.id,
    this.tag,
    this.externalId,
    this.description,
    this.metadata,
    this.externalProjectId,
    this.externalTaskId,
  });

  final String id;
  final String? tag;
  final String? externalId;
  final String? description;

  /// Not in geofence check results.
  final Map<String, Object?>? metadata;

  /// Your project id for the geofence's task, when it has one (set from your server).
  final String? externalProjectId;

  /// Your task id, when the geofence has one.
  final String? externalTaskId;

  static GeofenceRef? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return GeofenceRef(
      id: _string(m['id']) ?? '',
      tag: _string(m['tag']),
      externalId: _string(m['externalId']),
      description: _string(m['description']),
      metadata: _mapOrNull(m['metadata']),
      externalProjectId: _string(m['externalProjectId']),
      externalTaskId: _string(m['externalTaskId']),
    );
  }
}

/// A geofence. The full API object is in [raw].
class Geofence {
  const Geofence({
    required this.id,
    this.type,
    this.tag,
    this.externalId,
    this.description,
    this.metadata,
    this.geometry,
    this.radius,
    this.center,
    this.enabled,
    this.dwellThresholdMinutes,
    this.stopDetection,
    this.currentlyOperating,
    this.distance,
    this.externalProjectId,
    this.externalTaskId,
    this.raw = const {},
  });

  final String id;

  /// `circle`, `polygon` or `isochrone`.
  final String? type;
  final String? tag;
  final String? externalId;
  final String? description;
  final Map<String, Object?>? metadata;

  /// GeoJSON: a Point center for circles, a Polygon or MultiPolygon otherwise.
  final Map<String, Object?>? geometry;

  /// Circles: meters.
  final double? radius;
  final Coordinate? center;
  final bool? enabled;
  final int? dwellThresholdMinutes;
  final bool? stopDetection;
  final bool? currentlyOperating;

  /// [MapSocket.searchGeofences] only: meters from the search point to the geofence's edge (0 inside).
  final double? distance;

  /// Your project id for the geofence's task, when it has one (set from your server).
  final String? externalProjectId;

  /// Your task id, when the geofence has one.
  final String? externalTaskId;
  final Map<String, Object?> raw;

  static Geofence fromJson(Object? json) {
    final m = asJsonMap(json);
    return Geofence(
      id: _string(m['id']) ?? '',
      type: _string(m['type']),
      tag: _string(m['tag']),
      externalId: _string(m['externalId']),
      description: _string(m['description']),
      metadata: _mapOrNull(m['metadata']),
      geometry: _mapOrNull(m['geometry']),
      radius: _double(m['radius']),
      center: Coordinate.fromJson(m['center']),
      enabled: _bool(m['enabled']),
      dwellThresholdMinutes: _int(m['dwellThresholdMinutes']),
      stopDetection: _bool(m['stopDetection']),
      currentlyOperating: _bool(m['currentlyOperating']),
      distance: _double(m['distance']),
      externalProjectId: _string(m['externalProjectId']),
      externalTaskId: _string(m['externalTaskId']),
      raw: m,
    );
  }
}

/// A place as embedded in track results, users and events.
class PlaceRef {
  const PlaceRef({this.id, this.name, this.chain, this.categories = const []});

  final String? id;
  final String? name;
  final Chain? chain;
  final List<String> categories;

  static PlaceRef? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return PlaceRef(
      id: _string(m['id']),
      name: _string(m['name']),
      chain: Chain.fromJson(m['chain']),
      categories: _stringList(m['categories']),
    );
  }
}

/// A country or state.
class Region {
  const Region({this.type, required this.code, required this.name, this.flag, this.allowed});

  /// `country` or `state`.
  final String? type;
  final String code;
  final String name;
  final String? flag;
  final bool? allowed;

  static Region? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return Region(
      type: _string(m['type']),
      code: _string(m['code']) ?? '',
      name: _string(m['name']) ?? '',
      flag: _string(m['flag']),
      allowed: _bool(m['allowed']),
    );
  }
}

/// One geofence, place, region, beacon or trip event.
class GeoEvent {
  const GeoEvent({
    required this.id,
    required this.type,
    required this.rawType,
    required this.userId,
    this.deviceId,
    this.geofence,
    this.place,
    this.region,
    this.beacon,
    this.trip,
    this.location,
    this.accuracy,
    this.confidence,
    this.duration,
    this.currentlyOperating,
    this.verification,
    this.createdAt,
    this.actualCreatedAt,
    this.data,
    this.raw = const {},
  });

  final String id;
  final GeoEventType type;

  /// The type string as the API sent it (useful when [type] is [GeoEventType.unknown]).
  final String rawType;
  final String userId;
  final String? deviceId;
  final GeofenceRef? geofence;
  final PlaceRef? place;
  final Region? region;

  /// Beacon events: the beacon (free-form).
  final Map<String, Object?>? beacon;

  /// Trip events: the trip (free-form).
  final Map<String, Object?>? trip;
  final Coordinate? location;
  final double? accuracy;

  /// 3: fully inside allowing for accuracy; 2: inside, the accuracy circle crosses the edge; 1: outside, within
  /// accuracy.
  final int? confidence;

  /// Dwell and exit events: minutes inside.
  final double? duration;
  final bool? currentlyOperating;

  /// `unverified`, `accepted` or `rejected`.
  final String? verification;

  /// When the location was recorded.
  final String? createdAt;

  /// When the server received it.
  final String? actualCreatedAt;

  /// Extra facts for some event types (free-form JSON), null for the others. Trip stop events carry `stopIndex`,
  /// `stopCount` and `stop`; read them typed with [tripStop].
  final Map<String, Object?>? data;
  final Map<String, Object?> raw;

  /// The [data] of [GeoEventType.approachingTripStop] and [GeoEventType.arrivedAtTripStop], and of the
  /// [GeoEventType.updatedTrip] a skipped stop sends; null for other events.
  TripStopEventData? get tripStop => TripStopEventData.fromJson(data);

  static GeoEvent fromJson(Object? json) {
    final m = asJsonMap(json);
    final rawType = _string(m['type']) ?? '';
    return GeoEvent(
      id: _string(m['id']) ?? '',
      type: GeoEventType.fromValue(rawType),
      rawType: rawType,
      userId: _string(m['userId']) ?? '',
      deviceId: _string(m['deviceId']),
      geofence: GeofenceRef.fromJson(m['geofence']),
      place: PlaceRef.fromJson(m['place']),
      region: Region.fromJson(m['region']),
      beacon: _mapOrNull(m['beacon']),
      trip: _mapOrNull(m['trip']),
      location: Coordinate.fromJson(m['location']),
      accuracy: _double(m['accuracy']),
      confidence: _int(m['confidence']),
      duration: _double(m['duration']),
      currentlyOperating: _bool(m['currentlyOperating']),
      verification: _string(m['verification']),
      createdAt: _string(m['createdAt']),
      actualCreatedAt: _string(m['actualCreatedAt']),
      data: _mapOrNull(m['data']),
      raw: m,
    );
  }
}

/// Which stop a trip stop event is about ([GeoEvent.tripStop]).
class TripStopEventData {
  const TripStopEventData({this.stopIndex, this.stopCount, required this.stop});

  /// The stop's index, from 0.
  final int? stopIndex;

  /// How many stops the trip has.
  final int? stopCount;
  final TripStop stop;

  /// From an event's `data`; null when it has no `stop` object.
  static TripStopEventData? fromJson(Object? json) {
    final m = _mapOrNull(json);
    final stop = _mapOrNull(m?['stop']);
    if (m == null || stop == null) return null;
    final stopIndex = _int(m['stopIndex']);
    return TripStopEventData(
      stopIndex: stopIndex,
      stopCount: _int(m['stopCount']),
      stop: TripStop.fromJson(stop, position: stopIndex ?? 0),
    );
  }
}

/// A device attestation verdict, as MapSocket's server decided it.
enum AttestationVerdict {
  passed,
  failed,

  /// Apple or Google couldn't give a verdict this time.
  unknown,

  /// A value this plugin version doesn't know; see [DeviceAttestation.rawVerdict].
  other;

  /// A missing or empty verdict reads as [unknown], as on the native SDKs.
  static AttestationVerdict fromName(String? name) {
    if (name == null || name.isEmpty) return unknown;
    for (final v in values) {
      if (v != other && v.name == name) return v;
    }
    return other;
  }
}

/// `user.fraud.device`: the server's verdict on the device's last attestation (App Attest on iOS, Play Integrity on
/// Android).
class DeviceAttestation {
  const DeviceAttestation({
    required this.verdict,
    required this.rawVerdict,
    this.platform,
    this.attestedAt,
    this.expiresAt,
    this.raw = const {},
  });

  /// `ios` or `android`.
  final String? platform;
  final AttestationVerdict verdict;

  /// The verdict string as the API sent it.
  final String rawVerdict;

  /// ISO-8601, when the verdict was made.
  final String? attestedAt;

  /// ISO-8601, when the verdict stops counting; null when unknown.
  final String? expiresAt;
  final Map<String, Object?> raw;

  static DeviceAttestation? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    final rawVerdict = _string(m['verdict']) ?? '';
    return DeviceAttestation(
      platform: _string(m['platform']),
      verdict: AttestationVerdict.fromName(rawVerdict),
      rawVerdict: rawVerdict,
      attestedAt: _string(m['attestedAt']),
      expiresAt: _string(m['expiresAt']),
      raw: m,
    );
  }
}

/// `user.fraud`: the fraud check on the user's last fix.
///
/// With the publishable key the app uses, the API sends only `passed` and `device`; the score, signals and block
/// state go to your server (secret key, webhooks). Both may be missing.
class UserFraud {
  const UserFraud({this.passed, this.device, this.raw = const {}});

  /// Whether the fix passed the project's fraud checks.
  final bool? passed;

  /// The device's last attestation; null when the device hasn't attested.
  final DeviceAttestation? device;
  final Map<String, Object?> raw;

  static UserFraud? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return UserFraud(passed: _bool(m['passed']), device: DeviceAttestation.fromJson(m['device']), raw: m);
  }
}

/// The tracked user after a location.
class TrackedUser {
  const TrackedUser({
    required this.userId,
    this.deviceId,
    this.description,
    this.location,
    this.accuracy,
    this.stopped,
    this.geofenceIds = const [],
    this.geofences = const [],
    this.place,
    this.country,
    this.state,
    this.metadata,
    this.recordedAt,
    this.lastSeenAt,
    this.updatedAt,
    this.trip,
    this.fraud,
    this.raw = const {},
  });

  final String userId;
  final String? deviceId;
  final String? description;
  final Coordinate? location;
  final double? accuracy;
  final bool? stopped;
  final List<String> geofenceIds;
  final List<GeofenceRef> geofences;
  final PlaceRef? place;
  final Region? country;
  final Region? state;
  final Map<String, Object?>? metadata;

  /// ISO-8601. The stored location's own time (the `recordedAt` it was sent with).
  final String? recordedAt;

  /// ISO-8601. When MapSocket last received a fix for this user, by the server's clock.
  final String? lastSeenAt;
  final String? updatedAt;

  /// The user's active trip (started, approaching or arrived), or null. With a publishable key its stops have no
  /// `metadata`.
  final Trip? trip;

  /// The fraud check on the user's last fix, when the API sends one.
  final UserFraud? fraud;
  final Map<String, Object?> raw;

  static TrackedUser? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return TrackedUser(
      userId: _string(m['userId']) ?? '',
      deviceId: _string(m['deviceId']),
      description: _string(m['description']),
      location: Coordinate.fromJson(m['location']),
      accuracy: _double(m['accuracy']),
      stopped: _bool(m['stopped']),
      geofenceIds: _stringList(m['geofenceIds']),
      geofences: _mapList(m['geofences']).map(GeofenceRef.fromJson).whereType<GeofenceRef>().toList(),
      place: PlaceRef.fromJson(m['place']),
      country: Region.fromJson(m['country']),
      state: Region.fromJson(m['state']),
      metadata: _mapOrNull(m['metadata']),
      recordedAt: _string(m['recordedAt']),
      lastSeenAt: _string(m['lastSeenAt']),
      updatedAt: _string(m['updatedAt']),
      trip: m['trip'] is Map ? Trip.fromJson(m['trip']) : null,
      fraud: UserFraud.fromJson(m['fraud']),
      raw: m,
    );
  }
}

/// `POST /v1/track` response: the user after this location and what changed.
class TrackResult {
  const TrackResult({
    this.user,
    this.events = const [],
    this.geofences = const [],
    this.place,
    this.country,
    this.state,
    this.raw = const {},
  });

  final TrackedUser? user;
  final List<GeoEvent> events;
  final List<Geofence> geofences;
  final PlaceRef? place;
  final Region? country;
  final Region? state;
  final Map<String, Object?> raw;

  static TrackResult fromJson(Object? json) {
    final m = asJsonMap(json);
    return TrackResult(
      user: TrackedUser.fromJson(m['user']),
      events: _mapList(m['events']).map(GeoEvent.fromJson).toList(),
      geofences: _mapList(m['geofences']).map(Geofence.fromJson).toList(),
      place: PlaceRef.fromJson(m['place']),
      country: Region.fromJson(m['country']),
      state: Region.fromJson(m['state']),
      raw: m,
    );
  }
}

/// `GET /v1/context` response: what's at a point. Stateless: no user is updated and no events fire.
class ContextResult {
  const ContextResult({this.geofences = const [], this.place, this.country, this.state, this.raw = const {}});

  final List<Geofence> geofences;
  final PlaceRef? place;
  final Region? country;
  final Region? state;
  final Map<String, Object?> raw;

  static ContextResult fromJson(Object? json) {
    final m = asJsonMap(json);
    return ContextResult(
      geofences: _mapList(m['geofences']).map(Geofence.fromJson).toList(),
      place: PlaceRef.fromJson(m['place']),
      country: Region.fromJson(m['country']),
      state: Region.fromJson(m['state']),
      raw: m,
    );
  }
}

/// A point of interest from `GET /v1/search/places`.
class Place {
  const Place({
    required this.id,
    this.name,
    this.chain,
    this.categories = const [],
    this.geometry,
    this.source,
    this.distance,
    this.raw = const {},
  });

  final String id;
  final String? name;
  final Chain? chain;
  final List<String> categories;

  /// GeoJSON Point or Polygon.
  final Map<String, Object?>? geometry;

  /// `osm` or `custom`.
  final String? source;

  /// Meters from the search point.
  final double? distance;
  final Map<String, Object?> raw;

  static Place fromJson(Object? json) {
    final m = asJsonMap(json);
    return Place(
      id: _string(m['id']) ?? '',
      name: _string(m['name']),
      chain: Chain.fromJson(m['chain']),
      categories: _stringList(m['categories']),
      geometry: _mapOrNull(m['geometry']),
      source: _string(m['source']),
      distance: _double(m['distance']),
      raw: m,
    );
  }
}

/// One elevation sample. [elevation] is null where there's no data.
class Elevation {
  const Elevation({required this.latitude, required this.longitude, this.elevation});

  final double latitude;
  final double longitude;
  final double? elevation;

  static Elevation fromJson(Object? json) {
    final m = asJsonMap(json);
    return Elevation(
      latitude: _double(m['latitude']) ?? 0,
      longitude: _double(m['longitude']) ?? 0,
      elevation: _double(m['elevation']),
    );
  }
}

/// `GET /v1/elevation` response: one result per point, in order.
class ElevationResult {
  const ElevationResult({required this.units, this.elevations = const []});

  final ElevationUnits units;
  final List<Elevation> elevations;

  static ElevationResult fromJson(Object? json) {
    final m = asJsonMap(json);
    return ElevationResult(
      units: ElevationUnits.fromValue(_string(m['units'])),
      elevations: _mapList(m['elevations']).map(Elevation.fromJson).toList(),
    );
  }
}

/// One sample of an elevation profile.
class ElevationProfilePoint {
  const ElevationProfilePoint({required this.latitude, required this.longitude, this.distance, this.elevation});

  final double latitude;
  final double longitude;

  /// Meters along the line from its start.
  final double? distance;

  /// In the profile's units; null where there's no data.
  final double? elevation;

  static ElevationProfilePoint fromJson(Object? json) {
    final m = asJsonMap(json);
    return ElevationProfilePoint(
      latitude: _double(m['latitude']) ?? 0,
      longitude: _double(m['longitude']) ?? 0,
      distance: _double(m['distance']),
      elevation: _double(m['elevation']),
    );
  }
}

/// `POST /v1/elevation/profile` response: evenly spaced samples along a line, and the totals.
class ElevationProfile {
  const ElevationProfile({
    required this.units,
    this.length,
    this.minElevation,
    this.maxElevation,
    this.ascent,
    this.descent,
    this.elevations = const [],
    this.raw = const {},
  });

  /// The units of the elevations, [minElevation], [maxElevation], [ascent] and [descent]. Distances and [length]
  /// are always meters.
  final ElevationUnits units;

  /// The line's length in meters.
  final double? length;

  /// The lowest sample with data; null when no sample has data. Likewise [maxElevation], [ascent] and [descent].
  final double? minElevation;
  final double? maxElevation;

  /// Total climb: rises of 2 m or more between counted samples, added up.
  final double? ascent;

  /// Total descent, counted the same way.
  final double? descent;
  final List<ElevationProfilePoint> elevations;
  final Map<String, Object?> raw;

  static ElevationProfile fromJson(Object? json) {
    final m = asJsonMap(json);
    return ElevationProfile(
      units: ElevationUnits.fromValue(_string(m['units'])),
      length: _double(m['length']),
      minElevation: _double(m['minElevation']),
      maxElevation: _double(m['maxElevation']),
      ascent: _double(m['ascent']),
      descent: _double(m['descent']),
      elevations: _mapList(m['elevations']).map(ElevationProfilePoint.fromJson).toList(),
      raw: m,
    );
  }
}

/// A point for [MapSocket.checkPoints]. [id] is yours (≤128 characters), echoed back in the result.
class CheckPoint {
  const CheckPoint(this.latitude, this.longitude, {this.id});

  final double latitude;
  final double longitude;
  final String? id;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'latitude': latitude,
        'longitude': longitude,
      };

  @override
  bool operator ==(Object other) =>
      other is CheckPoint && other.latitude == latitude && other.longitude == longitude && other.id == id;

  @override
  int get hashCode => Object.hash(latitude, longitude, id);

  @override
  String toString() => 'CheckPoint($latitude, $longitude${id == null ? '' : ', id: $id'})';
}

/// One point's answer from [MapSocket.checkPoints] (`POST /v1/geofences/check`): the enabled geofences it is
/// inside, in their short form (no metadata).
class PointCheckResult {
  const PointCheckResult({
    this.id,
    required this.latitude,
    required this.longitude,
    required this.inside,
    this.geofences = const [],
    this.raw = const {},
  });

  /// The id you gave the point, if any.
  final String? id;
  final double latitude;
  final double longitude;
  final bool inside;
  final List<GeofenceRef> geofences;
  final Map<String, Object?> raw;

  static PointCheckResult fromJson(Object? json) {
    final m = asJsonMap(json);
    final geofences = _mapList(m['geofences']).map(GeofenceRef.fromJson).whereType<GeofenceRef>().toList();
    return PointCheckResult(
      id: _string(m['id']),
      latitude: _double(m['latitude']) ?? 0,
      longitude: _double(m['longitude']) ?? 0,
      inside: _bool(m['inside']) ?? geofences.isNotEmpty,
      geofences: geofences,
      raw: m,
    );
  }
}

/// The answer from [MapSocket.checkGeofence] (`GET /v1/geofences/{tag}/{externalId}/check`).
class GeofenceCheckResult {
  const GeofenceCheckResult({required this.inside, this.distance, this.geofence, this.raw = const {}});

  final bool inside;

  /// Meters from the point to the geofence's edge; 0 inside.
  final double? distance;

  /// The geofence in its short form (id, tag, externalId, description and, when it has a task, externalProjectId
  /// and externalTaskId); no metadata.
  final GeofenceRef? geofence;
  final Map<String, Object?> raw;

  static GeofenceCheckResult fromJson(Object? json) {
    final m = asJsonMap(json);
    return GeofenceCheckResult(
      inside: _bool(m['inside']) ?? false,
      distance: _double(m['distance']),
      geofence: GeofenceRef.fromJson(m['geofence']),
      raw: m,
    );
  }
}

/// A trip's ETA to its destination.
class TripEta {
  const TripEta({this.duration, this.distance, this.source});

  /// Minutes.
  final double? duration;

  /// Meters.
  final double? distance;

  /// `routing` or `estimate`.
  final String? source;

  static TripEta? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return TripEta(duration: _double(m['duration']), distance: _double(m['distance']), source: _string(m['source']));
  }
}

/// A trip's delay against its scheduled arrival.
class TripDelay {
  const TripDelay({this.scheduledArrivalTimeDelay, this.delayed});

  /// Minutes late (negative: early).
  final double? scheduledArrivalTimeDelay;
  final bool? delayed;

  static TripDelay? fromJson(Object? json) {
    final m = _mapOrNull(json);
    if (m == null) return null;
    return TripDelay(
      scheduledArrivalTimeDelay: _double(m['scheduledArrivalTimeDelay']),
      delayed: _bool(m['delayed']),
    );
  }
}

/// One of a trip's stops. Trips with stops are planned by your server with its secret key; the app reads them in
/// [Trip.stops]. A publishable key's responses leave out the stop's `metadata` (see [raw]).
class TripStop {
  const TripStop({
    required this.index,
    this.externalId,
    this.geofenceTag,
    this.geofenceExternalId,
    this.location,
    this.radius,
    this.status,
    required this.rawStatus,
    this.approachingAt,
    this.arrivedAt,
    this.skippedAt,
    this.eta,
    this.raw = const {},
  });

  /// The stop's place in the trip, from 0.
  final int index;

  /// Your id for the stop, or null.
  final String? externalId;

  /// Together with [geofenceExternalId], the geofence the stop is; null for a point stop.
  final String? geofenceTag;
  final String? geofenceExternalId;

  /// Where the stop is: the point given, a circle geofence's center, or a point on another geofence.
  final Coordinate? location;

  /// Point stops: meters from [location] that count as there; null for geofence stops.
  final double? radius;

  /// Null for a status this version doesn't know; see [rawStatus].
  final TripStopStatus? status;
  final String rawStatus;
  final String? approachingAt;
  final String? arrivedAt;
  final String? skippedAt;

  /// The current stop only: the ETA from the user's last location.
  final TripEta? eta;
  final Map<String, Object?> raw;

  /// [position] is the index to use when the stop has none (its place in the list).
  static TripStop fromJson(Object? json, {int position = 0}) {
    final m = asJsonMap(json);
    final rawStatus = _string(m['status']) ?? '';
    return TripStop(
      index: _int(m['index']) ?? position,
      externalId: _string(m['externalId']),
      geofenceTag: _string(m['geofenceTag']),
      geofenceExternalId: _string(m['geofenceExternalId']),
      location: Coordinate.fromJson(m['location']),
      radius: _double(m['radius']),
      status: TripStopStatus.fromName(rawStatus),
      rawStatus: rawStatus,
      approachingAt: _string(m['approachingAt']),
      arrivedAt: _string(m['arrivedAt']),
      skippedAt: _string(m['skippedAt']),
      eta: TripEta.fromJson(m['eta']),
      raw: m,
    );
  }
}

/// A trip.
class Trip {
  const Trip({
    required this.id,
    required this.externalId,
    required this.userId,
    this.mode,
    this.status,
    required this.rawStatus,
    this.destinationGeofenceTag,
    this.destinationGeofenceExternalId,
    this.destinationLocation,
    this.approachingThreshold,
    this.scheduledArrivalAt,
    this.metadata,
    this.eta,
    this.delay,
    this.startedAt,
    this.approachingAt,
    this.arrivedAt,
    this.endedAt,
    this.externalProjectId,
    this.externalTaskId,
    this.stops = const [],
    this.currentStopIndex,
    this.raw = const {},
  });

  final String id;
  final String externalId;
  final String userId;
  final TripMode? mode;

  /// Null for a status this version doesn't know; see [rawStatus].
  final TripStatus? status;
  final String rawStatus;
  final String? destinationGeofenceTag;
  final String? destinationGeofenceExternalId;
  final Coordinate? destinationLocation;
  final int? approachingThreshold;
  final String? scheduledArrivalAt;
  final Map<String, Object?>? metadata;
  final TripEta? eta;
  final TripDelay? delay;
  final String? startedAt;
  final String? approachingAt;
  final String? arrivedAt;
  final String? endedAt;

  /// Your project id, when your server linked the trip to a task (secret key only); else null.
  final String? externalProjectId;

  /// Your task id, when your server linked the trip to a task (secret key only); else null.
  final String? externalTaskId;

  /// A trip with stops: its stops in order, the last being the destination (the trip's destination fields, status
  /// and ETA are about it). Empty for a single-destination trip. Stops are set by your server (secret key).
  final List<TripStop> stops;

  /// A trip with stops: the first stop still pending or approaching; null once every stop is done, and for a
  /// single-destination trip.
  final int? currentStopIndex;
  final Map<String, Object?> raw;

  /// The stop at [currentStopIndex], if any.
  TripStop? get currentStop {
    final i = currentStopIndex;
    if (i == null || i < 0 || i >= stops.length) return null;
    return stops[i];
  }

  static Trip fromJson(Object? json) {
    final m = asJsonMap(json);
    final rawStatus = _string(m['status']) ?? '';
    final rawStops = m['stops'];
    return Trip(
      id: _string(m['id']) ?? '',
      externalId: _string(m['externalId']) ?? '',
      userId: _string(m['userId']) ?? '',
      mode: TripMode.fromName(_string(m['mode'])),
      status: TripStatus.fromName(rawStatus),
      rawStatus: rawStatus,
      destinationGeofenceTag: _string(m['destinationGeofenceTag']),
      destinationGeofenceExternalId: _string(m['destinationGeofenceExternalId']),
      destinationLocation: Coordinate.fromJson(m['destinationLocation']),
      approachingThreshold: _int(m['approachingThreshold']),
      scheduledArrivalAt: _string(m['scheduledArrivalAt']),
      metadata: _mapOrNull(m['metadata']),
      eta: TripEta.fromJson(m['eta']),
      delay: TripDelay.fromJson(m['delay']),
      startedAt: _string(m['startedAt']),
      approachingAt: _string(m['approachingAt']),
      arrivedAt: _string(m['arrivedAt']),
      endedAt: _string(m['endedAt']),
      externalProjectId: _string(m['externalProjectId']),
      externalTaskId: _string(m['externalTaskId']),
      stops: [
        if (rawStops is List)
          for (final (i, stop) in rawStops.indexed)
            if (stop is Map) TripStop.fromJson(stop, position: i),
      ],
      currentStopIndex: _int(m['currentStopIndex']),
      raw: m,
    );
  }
}

/// `POST /v1/trips` and `PATCH /v1/trips/{id}` response.
class TripResult {
  const TripResult({required this.trip, this.events = const [], this.raw = const {}});

  final Trip trip;
  final List<GeoEvent> events;
  final Map<String, Object?> raw;

  static TripResult fromJson(Object? json) {
    final m = asJsonMap(json);
    return TripResult(
      trip: Trip.fromJson(m['trip']),
      events: _mapList(m['events']).map(GeoEvent.fromJson).toList(),
      raw: m,
    );
  }
}

/// One location fix from the OS.
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    required this.recordedAt,
    this.speed,
    this.mocked,
  });

  final double latitude;
  final double longitude;

  /// Horizontal accuracy in meters, when the OS reported one.
  final double? accuracy;
  final DateTime recordedAt;

  /// Meters per second, when known.
  final double? speed;

  /// The OS flagged the fix as simulated / from a mock provider. Null when the OS can't tell (iOS 14).
  final bool? mocked;

  static LocationFix fromJson(Object? json) {
    final m = asJsonMap(json);
    final millis = _int(m['recordedAtMillis']);
    return LocationFix(
      latitude: _double(m['latitude']) ?? 0,
      longitude: _double(m['longitude']) ?? 0,
      accuracy: _double(m['accuracy']),
      recordedAt: millis == null
          ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
          : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true),
      speed: _double(m['speed']),
      mocked: _bool(m['mocked']),
    );
  }
}

/// What the SDK did with one fix.
enum LocationUpdateStatus {
  /// Sent to MapSocket.
  sent,

  /// Couldn't be sent (offline, rate limited, server error); queued and replayed later in order.
  queued,

  /// Not sent: too old, too inaccurate, throttled, or stationary.
  skipped,

  /// Rejected for good (bad request, bad key, plan limit); not queued.
  failed;

  static LocationUpdateStatus fromName(String? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => LocationUpdateStatus.failed);
}

/// One fix and what the SDK did with it ([MapSocket.locations]).
class LocationUpdate {
  const LocationUpdate({required this.location, required this.stopped, required this.status, this.skipReason});

  final LocationFix location;

  /// The SDK judged the device stationary (`stopped=true` was or would have been sent).
  final bool stopped;
  final LocationUpdateStatus status;

  /// Why it was skipped (`too_old`, `too_inaccurate`, `throttled`, `stationary`, `invalid`), when
  /// [status] is [LocationUpdateStatus.skipped].
  final String? skipReason;

  static LocationUpdate fromJson(Object? json) {
    final m = asJsonMap(json);
    return LocationUpdate(
      location: LocationFix.fromJson(m['location']),
      stopped: _bool(m['stopped']) ?? false,
      status: LocationUpdateStatus.fromName(_string(m['status'])),
      skipReason: _string(m['skipReason']),
    );
  }
}

/// The events from one track call (or trip change) and, for track calls, the user after it ([MapSocket.events]).
class GeoEventBatch {
  const GeoEventBatch({required this.events, this.user});

  final List<GeoEvent> events;
  final TrackedUser? user;

  static GeoEventBatch fromJson(Object? json) {
    final m = asJsonMap(json);
    return GeoEventBatch(
      events: _mapList(m['events']).map(GeoEvent.fromJson).toList(),
      user: TrackedUser.fromJson(m['user']),
    );
  }
}

/// Parses an error pushed on the event channel.
MapSocketException errorFromJson(Object? json) => MapSocketException.fromMap(asJsonMap(json));
