# Changelog

## Unreleased

Waits for the MapSocket iOS SDK 0.3.0 and Android SDK 0.3.0, which aren't released yet.

- Uses the MapSocket iOS SDK 0.3.0 (the pod dependency is now `~> 0.3.0`; Swift Package Manager `from: "0.3.0"`) and
  the MapSocket Android SDK 0.3.0 by default. Older native SDKs no longer build with the plugin, so
  `mapsocket.androidSdkVersion` must be 0.3.0 or later.
- Device attestation, opt-in: `MapSocketOptions(attestation: true)` turns on App Attest (iOS) or Play Integrity
  (Android) in the native SDK. Default off. `cloudProjectNumber` (Android only) is for apps distributed outside Google
  Play. The host app needs the App Attest capability (iOS) or a linked Google Cloud project and service account
  (Android), plus the dashboard setup in the README. It's skipped silently where unsupported (iOS Simulator, Android
  devices and emulators without Play, Android below 7.0) and never delays tracking. On iOS the setting is saved with
  the rest of the configuration, so `restoreTracking()` keeps it after a background relaunch.
- Models: `TrackedUser.fraud` (`UserFraud`: `passed`, `device`), `DeviceAttestation` (`platform`, `verdict`,
  `rawVerdict`, `attestedAt`, `expiresAt`), `AttestationVerdict` (`passed`, `failed`, `unknown`, `other`), and
  `TrackedUser.recordedAt`. Android event batches now carry `fraud` and `recordedAt` on the user too.
- Track calls send `timeZone`, the device's IANA time zone. The native SDKs add it; there is no option.
- Android: `user.fraud` in event batches is the API's own JSON, as on `trackOnce()` and iOS, so a verdict this
  plugin doesn't know arrives as `AttestationVerdict.other` with its `rawVerdict`.
- Android: a `mapsocket.androidSdkVersion` below 0.3.0 stops the build with a message saying so.

## 0.2.0

- Uses the MapSocket iOS SDK 0.2.0 (the pod dependency is now `~> 0.2.0`; Swift Package Manager `from: "0.2.0"`;
  CocoaPods users take `:tag => 'v0.2.0'` in their Podfile) and the MapSocket Android SDK 0.2.0 by default.
  `mapsocket.androidSdkVersion` still overrides the Android one.
- New calls:
  - `MapSocket.getElevationProfile(line: … | polyline: …, precision:, samples: | spacing:, units:)` →
    `ElevationProfile` (`POST /v1/elevation/profile`): evenly spaced samples along a line or an encoded polyline, its
    length, the lowest and highest point, and the total ascent and descent.
  - `MapSocket.searchGeofences(lat, lng, {radius, tags, limit})` → `List<Geofence>` (`GET /v1/search/geofences`),
    nearest first, each with its `distance`.
  - `MapSocket.checkPoints(points, {tag})` → `List<PointCheckResult>` (`POST /v1/geofences/check`): which geofences
    each of up to 1,000 `CheckPoint`s is inside.
  - `MapSocket.checkGeofence(tag, externalId, lat, lng)` → `GeofenceCheckResult`
    (`GET /v1/geofences/{tag}/{externalId}/check`): inside or not, and the distance to the edge.
  - All four are stateless: no user is updated and no events fire. Arguments out of range throw
    `MapSocketException` `invalid_request` before anything reaches native code.
- Trips with stops (planned by your server with its secret key): `Trip.stops` (`TripStop`, `TripStopStatus`),
  `Trip.currentStopIndex` and `Trip.currentStop`, and `Trip.externalProjectId` / `externalTaskId`.
- `TrackedUser.trip`: the user's active trip, when they have one.
- `GeoEvent.data` (free-form extra facts) and `GeoEvent.tripStop` (`TripStopEventData`: `stopIndex`, `stopCount`,
  `stop`) for the new event types `GeoEventType.approachingTripStop` and `GeoEventType.arrivedAtTripStop`, and for
  the `updatedTrip` a skipped stop sends.
- `GeoEventType.failedFraudCheck` (`user.failed_fraud_check`).
- `Geofence.distance` (from `searchGeofences`), and `externalProjectId` / `externalTaskId` on `Geofence` and
  `GeofenceRef`.
- All new fields parse leniently: missing or mistyped values are null (or empty lists), never an error.

## 0.1.2

- Uses the MapSocket iOS SDK 0.1.2 (the pod dependency is now `~> 0.1.2`; Swift Package Manager `from: "0.1.2"`) and
  the MapSocket Android SDK 0.1.1 by default. Track calls now also send the device-reported `speed`, `course`,
  `emulator` and `rooted` fields for MapSocket's fraud score.
- Android: the Gradle property `mapsocket.androidSdkVersion` picks a different MapSocket Android SDK release than the
  plugin's default, so apps don't have to wait for a plugin release.
- README: lists the fields every track call sends, including the device-reported `speed`, `course`, `emulator` and
  `rooted` that the next native MapSocket SDK releases add for the fraud score. The native SDKs build the track body
  (in the background too), so the plugin needs no code change for them.

## 0.1.1

- README: install from pub.dev (`flutter pub add mapsocket_flutter`).

## 0.1.0

First release.

- `MapSocket.initialize` with a publishable key; secret (`sk_`) keys are refused in Dart before reaching native code.
- User: `setUserId` / `getUserId`, `setDescription`, `setMetadata`.
- Permissions: `getPermissionStatus`, `requestPermissions(background:)`.
- Tracking: `trackOnce`, `startTracking` with the `efficient` / `responsive` / `continuous` presets or custom options,
  `stopTracking`, `isTracking`.
- Streams: `MapSocket.events`, `MapSocket.locations`, `MapSocket.errors`.
- API calls: `getContext`, `searchPlaces`, `getElevation`, `startTrip`, `updateTrip`, `completeTrip`, `cancelTrip`,
  `getActiveTripId`.
- Typed models and one error type, `MapSocketException { status, code, message, retryAfter }`.
- iOS: `MapSocketFlutterPlugin.restoreTracking()` for background relaunches.
- Wraps MapSocket iOS SDK 0.1.1 (iOS 15+; CocoaPods trunk `~> 0.1.1` or Swift Package Manager) and MapSocket Android SDK 0.1.0 (JitPack).
