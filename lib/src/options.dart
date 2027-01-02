/// How much the native SDK logs (Xcode console / Logcat).
enum LogLevel { none, error, warning, info, debug }

/// Options for [MapSocket.initialize].
class MapSocketOptions {
  const MapSocketOptions({
    this.baseUrl = defaultBaseUrl,
    this.logLevel = LogLevel.warning,
    this.timeout = const Duration(seconds: 10),
    this.attestation = false,
    this.cloudProjectNumber,
  });

  static const defaultBaseUrl = 'https://api.mapsocket.com';

  /// The API origin, without `/v1`.
  final String baseUrl;

  /// Native console verbosity.
  final LogLevel logLevel;

  /// Per-request timeout.
  final Duration timeout;

  /// Device attestation for MapSocket's fraud checks. Off by default: nothing changes until you turn it on.
  ///
  /// - iOS: Apple's App Attest. Add the **App Attest** capability in Xcode (entitlement
  ///   `com.apple.developer.devicecheck.appattest-environment`) and set your Team ID and bundle ID in the MapSocket
  ///   dashboard.
  /// - Android: Google Play Integrity. Link a Google Cloud project to the app in the Play Console, upload that
  ///   project's service account key and your package name in the MapSocket dashboard, and set
  ///   [cloudProjectNumber] if the app is distributed outside Google Play. Needs Android 7.0 (API 24) or later.
  ///
  /// It isn't on the free Sandbox: it needs pay as you go. The native SDKs run it in the background, never delay tracking, and skip it silently
  /// where it can't run (iOS Simulator, Android emulators without the Play Store, older devices). The verdict comes
  /// back on track results as `user.fraud.device`.
  final bool attestation;

  /// Android only: the number of the Google Cloud project with the Play Integrity API, for apps distributed outside
  /// Google Play. Apps on Google Play use the project linked in the Play Console and leave it null. iOS ignores it.
  final int? cloudProjectNumber;

  Map<String, Object?> toMap() => {
        'baseUrl': baseUrl,
        'logLevel': logLevel.name,
        'timeoutMillis': timeout.inMilliseconds,
        'attestation': attestation,
        if (cloudProjectNumber != null) 'cloudProjectNumber': cloudProjectNumber,
      };
}

/// How precise background fixes should be. Higher accuracy costs more battery.
enum DesiredAccuracy { high, medium, low }

/// How background tracking runs.
///
/// Use a preset ([efficient], [responsive], [continuous]) — each platform applies its own tuned values for it — and
/// optionally override fields with [copyWith], or build one from scratch with [TrackingOptions.custom].
class TrackingOptions {
  const TrackingOptions._({
    required this.preset,
    this.desiredIntervalSeconds,
    this.distanceFilterMeters,
    this.desiredAccuracy,
    this.stopWhenStationary,
    this.useSignificantLocationChanges,
    this.foregroundService,
    this.notificationTitle,
    this.notificationText,
  });

  /// Custom options. Fields left null use the platform defaults.
  const TrackingOptions.custom({
    required int this.desiredIntervalSeconds,
    this.distanceFilterMeters = 0,
    this.desiredAccuracy = DesiredAccuracy.medium,
    this.stopWhenStationary = false,
    this.useSignificantLocationChanges,
    this.foregroundService,
    this.notificationTitle,
    this.notificationText,
  }) : preset = customName;

  static const efficientName = 'efficient';
  static const responsiveName = 'responsive';
  static const continuousName = 'continuous';
  static const customName = 'custom';

  /// About every 15 minutes, low power (iOS: significant-change service; Android: Wi-Fi/cell accuracy).
  static const efficient = TrackingOptions._(preset: efficientName);

  /// About every 2.5 minutes while moving; one `stopped` location, then quiet while stationary.
  static const responsive = TrackingOptions._(preset: responsiveName);

  /// About every 30 seconds at GPS accuracy (Android: in a foreground service with a notification).
  static const continuous = TrackingOptions._(preset: continuousName);

  /// `efficient`, `responsive`, `continuous` or `custom`.
  final String preset;

  /// Minimum time between two sent locations while moving.
  final int? desiredIntervalSeconds;

  /// Minimum movement between fixes; 0 for none.
  final double? distanceFilterMeters;
  final DesiredAccuracy? desiredAccuracy;

  /// Once a `stopped=true` location has been sent, send nothing more until the device moves.
  final bool? stopWhenStationary;

  /// iOS only: use the significant-change service (lowest power, relaunches a terminated app).
  final bool? useSignificantLocationChanges;

  /// Android only: run a foreground service with an ongoing notification so fixes keep coming at the full rate.
  final bool? foregroundService;

  /// Android only: the foreground-service notification's title and text.
  final String? notificationTitle;
  final String? notificationText;

  /// A copy with some fields changed. On a preset, the platform's preset values are the base.
  TrackingOptions copyWith({
    int? desiredIntervalSeconds,
    double? distanceFilterMeters,
    DesiredAccuracy? desiredAccuracy,
    bool? stopWhenStationary,
    bool? useSignificantLocationChanges,
    bool? foregroundService,
    String? notificationTitle,
    String? notificationText,
  }) =>
      TrackingOptions._(
        preset: preset,
        desiredIntervalSeconds: desiredIntervalSeconds ?? this.desiredIntervalSeconds,
        distanceFilterMeters: distanceFilterMeters ?? this.distanceFilterMeters,
        desiredAccuracy: desiredAccuracy ?? this.desiredAccuracy,
        stopWhenStationary: stopWhenStationary ?? this.stopWhenStationary,
        useSignificantLocationChanges: useSignificantLocationChanges ?? this.useSignificantLocationChanges,
        foregroundService: foregroundService ?? this.foregroundService,
        notificationTitle: notificationTitle ?? this.notificationTitle,
        notificationText: notificationText ?? this.notificationText,
      );

  /// What the native side receives: the preset name and only the fields that were set.
  Map<String, Object?> toMap() => {
        'preset': preset,
        if (desiredIntervalSeconds != null) 'desiredIntervalSeconds': desiredIntervalSeconds,
        if (distanceFilterMeters != null) 'distanceFilterMeters': distanceFilterMeters,
        if (desiredAccuracy != null) 'desiredAccuracy': desiredAccuracy!.name,
        if (stopWhenStationary != null) 'stopWhenStationary': stopWhenStationary,
        if (useSignificantLocationChanges != null) 'useSignificantLocationChanges': useSignificantLocationChanges,
        if (foregroundService != null) 'foregroundService': foregroundService,
        if (notificationTitle != null) 'notificationTitle': notificationTitle,
        if (notificationText != null) 'notificationText': notificationText,
      };

  @override
  bool operator ==(Object other) =>
      other is TrackingOptions &&
      other.preset == preset &&
      other.desiredIntervalSeconds == desiredIntervalSeconds &&
      other.distanceFilterMeters == distanceFilterMeters &&
      other.desiredAccuracy == desiredAccuracy &&
      other.stopWhenStationary == stopWhenStationary &&
      other.useSignificantLocationChanges == useSignificantLocationChanges &&
      other.foregroundService == foregroundService &&
      other.notificationTitle == notificationTitle &&
      other.notificationText == notificationText;

  @override
  int get hashCode => Object.hash(
        preset,
        desiredIntervalSeconds,
        distanceFilterMeters,
        desiredAccuracy,
        stopWhenStationary,
        useSignificantLocationChanges,
        foregroundService,
        notificationTitle,
        notificationText,
      );

  @override
  String toString() => 'TrackingOptions(${toMap()})';
}

/// Location permission.
enum PermissionStatus {
  /// Not asked yet.
  notDetermined,

  /// iOS: location services are off, or parental controls / MDM forbid it.
  restricted,

  /// The user said no.
  denied,

  /// While the app is in use.
  foreground,

  /// Always / "Allow all the time".
  background;

  bool get isGranted => this == foreground || this == background;

  static PermissionStatus fromName(String? name) =>
      PermissionStatus.values.firstWhere((s) => s.name == name, orElse: () => PermissionStatus.notDetermined);
}

/// Travel modes for trips.
enum TripMode {
  foot,
  bike,
  car,
  truck,
  motorbike;

  static TripMode? fromName(String? name) {
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}

/// Trip statuses. `expired` is only ever set by the server.
enum TripStatus {
  started,
  approaching,
  arrived,
  completed,
  canceled,
  expired;

  static TripStatus? fromName(String? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

/// Trip stop statuses.
enum TripStopStatus {
  pending,
  approaching,
  arrived,
  skipped;

  static TripStopStatus? fromName(String? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

/// Units for [MapSocket.getElevation] and [MapSocket.getElevationProfile].
enum ElevationUnits {
  meters('m'),
  feet('ft');

  const ElevationUnits(this.value);

  /// The API value, `m` or `ft`.
  final String value;

  static ElevationUnits fromValue(String? value) => value == 'ft' ? feet : meters;
}

/// Starting a trip for the current user (`POST /v1/trips`).
class TripOptions {
  const TripOptions({
    required this.externalId,
    this.destinationGeofenceTag,
    this.destinationGeofenceExternalId,
    this.mode,
    this.approachingThreshold,
    this.scheduledArrivalAt,
    this.metadata,
  });

  /// Your id for the trip, e.g. an order number (≤128 characters).
  final String externalId;
  final String? destinationGeofenceTag;
  final String? destinationGeofenceExternalId;

  /// Default `car` on the server.
  final TripMode? mode;

  /// ETA in minutes at which the trip becomes approaching (1–120).
  final int? approachingThreshold;

  /// When it should arrive; enables delay tracking.
  final DateTime? scheduledArrivalAt;
  final Map<String, Object?>? metadata;

  Map<String, Object?> toMap() => {
        'externalId': externalId,
        if (destinationGeofenceTag != null) 'destinationGeofenceTag': destinationGeofenceTag,
        if (destinationGeofenceExternalId != null) 'destinationGeofenceExternalId': destinationGeofenceExternalId,
        if (mode != null) 'mode': mode!.name,
        if (approachingThreshold != null) 'approachingThreshold': approachingThreshold,
        if (scheduledArrivalAt != null) 'scheduledArrivalAt': scheduledArrivalAt!.toUtc().toIso8601String(),
        if (metadata != null) 'metadata': metadata,
      };
}

/// Changing a trip (`PATCH /v1/trips/{id}`). Only the fields set are sent.
class TripUpdate {
  const TripUpdate({
    required this.status,
    this.mode,
    this.destinationGeofenceTag,
    this.destinationGeofenceExternalId,
    this.approachingThreshold,
    this.scheduledArrivalAt,
    this.metadata,
  });

  /// `started`, `approaching`, `arrived`, `completed` or `canceled`.
  final TripStatus status;
  final TripMode? mode;
  final String? destinationGeofenceTag;
  final String? destinationGeofenceExternalId;
  final int? approachingThreshold;
  final DateTime? scheduledArrivalAt;
  final Map<String, Object?>? metadata;

  Map<String, Object?> toMap() => {
        'status': status.name,
        if (mode != null) 'mode': mode!.name,
        if (destinationGeofenceTag != null) 'destinationGeofenceTag': destinationGeofenceTag,
        if (destinationGeofenceExternalId != null) 'destinationGeofenceExternalId': destinationGeofenceExternalId,
        if (approachingThreshold != null) 'approachingThreshold': approachingThreshold,
        if (scheduledArrivalAt != null) 'scheduledArrivalAt': scheduledArrivalAt!.toUtc().toIso8601String(),
        if (metadata != null) 'metadata': metadata,
      };
}
