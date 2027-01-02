# MapSocket for Flutter

Background location tracking, geofence, place, region and trip events, place and geofence search, geofence checks
and elevation for Flutter apps, backed by the [MapSocket API](https://mapsocket.com/docs/api/).

This plugin wraps the native MapSocket SDKs, which do the tracking, offline queueing, retries and stationary
detection:

- iOS: [mapsocket-ios](https://github.com/mapsocket/mapsocket-ios) 0.3.0 (iOS 15+)
- Android: [mapsocket-android](https://github.com/mapsocket/mapsocket-android) 0.3.0 (minSdk 24 for this plugin)

MIT licence. On [pub.dev](https://pub.dev/packages/mapsocket_flutter).

## Install

```sh
flutter pub add mapsocket_flutter
```

### Android: JitPack

The Android SDK isn't on Maven Central yet; the plugin pulls it from [JitPack](https://jitpack.io) as
`com.github.mapsocket:mapsocket-android:v0.3.0`. The plugin adds the JitPack repository to your Gradle projects
itself. If your app declares repositories centrally in `android/settings.gradle(.kts)`
(`dependencyResolutionManagement` with `RepositoriesMode.FAIL_ON_PROJECT_REPOS`), add it there:

```kotlin
// android/settings.gradle.kts
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
    }
}
```

or, with the default Flutter template, in `android/build.gradle.kts`:

```kotlin
allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
    }
}
```

To use a newer MapSocket Android SDK release than the one this plugin version defaults to, set it in
`android/gradle.properties`:

```properties
mapsocket.androidSdkVersion=0.3.0
```

This plugin version needs Android SDK 0.3.0 or later (for the attestation options and `user.fraud`); older ones don't
compile with it.

### iOS: CocoaPods or Swift Package Manager

With Swift Package Manager (on by default in current Flutter; see `flutter config`), nothing else is needed: the
plugin's `Package.swift` depends on `https://github.com/mapsocket/mapsocket-ios.git` from `0.3.0`.

With CocoaPods, add the MapSocket iOS SDK to `ios/Podfile` from GitHub, inside the `Runner` target. (CocoaPods trunk
stopped accepting new pods in December 2026, so the SDK is not on trunk; the plugin's podspec only names it.)

```ruby
target 'Runner' do
  use_frameworks!
  pod 'MapSocket', :git => 'https://github.com/mapsocket/mapsocket-ios.git', :tag => 'v0.3.0'
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
end
```

Set the app's iOS deployment target to 15.0 or later (`platform :ios, '15.0'` in the Podfile; Xcode → Runner →
Minimum Deployments).

## Platform setup

### iOS: Info.plist

| Key | Why |
|---|---|
| `NSLocationWhenInUseUsageDescription` | Shown when asking for location while the app is in use. Required. |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | Shown when asking for Always (background) access. Required for background tracking. |
| `UIBackgroundModes` → `location` | Lets `responsive` and `continuous` keep tracking in the background (Xcode: Signing & Capabilities → Background Modes → Location updates). |

```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>We use your location to detect when you arrive at and leave places.</string>
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>We use your location in the background to detect arrivals, even when the app is closed.</string>
<key>UIBackgroundModes</key>
<array>
  <string>location</string>
</array>
```

Without the `location` background mode, standard updates stop when the app goes to the background; `efficient`
(significant-change) still works.

**Background relaunch.** When iOS relaunches a terminated app for a location event, the Flutter engine may not start,
so Dart's `MapSocket.initialize` never runs. Call `restoreTracking()` from your `AppDelegate`; it initializes the iOS
SDK with the settings from the last Dart `initialize` call, which resumes tracking if it was on:

```swift
import Flutter
import UIKit
import mapsocket_flutter

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    MapSocketFlutterPlugin.restoreTracking()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
  // …
}
```

(Android needs nothing: the Android SDK restores itself from its saved settings, including after a reboot.)

### Android: AndroidManifest.xml

The SDK's manifest already declares `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`,
`RECEIVE_BOOT_COMPLETED`, `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_LOCATION`; they merge into your app. Add the
two that are your choice to `android/app/src/main/AndroidManifest.xml`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- Tracking while the app is closed ("Allow all the time"). Google Play reviews apps that declare it. -->
    <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />
    <!-- Shows the continuous preset's foreground-service notification on Android 13+. -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    …
</manifest>
```

## Quick start

Use your **publishable** key (`pk_live_…`). Secret keys (`sk_…`) are refused: `initialize` throws a
`MapSocketException` with code `secret_key_not_allowed` ("Secret keys must never ship in apps; use a publishable key
(pk_live_…)") before anything reaches native code.

```dart
import 'package:mapsocket_flutter/mapsocket_flutter.dart';

Future<void> startMapSocket() async {
  await MapSocket.initialize('pk_live_example');
  await MapSocket.setUserId('courier-118'); // required before tracking; persisted
  await MapSocket.setDescription('Van 3');
  await MapSocket.setMetadata({'shift': 2});

  final permission = await MapSocket.requestPermissions(background: true);
  if (!permission.isGranted) return;

  // One location now:
  final result = await MapSocket.trackOnce();
  print('At ${result.place?.name}, ${result.events.length} events');

  // Background tracking (persisted; resumes after restarts):
  await MapSocket.startTracking(TrackingOptions.responsive);
}

void listen() {
  MapSocket.events.listen((batch) {
    for (final event in batch.events) {
      if (event.type == GeoEventType.enteredGeofence) {
        print('Entered ${event.geofence?.externalId}');
      }
    }
  });
  MapSocket.locations.listen((update) => print('${update.status.name} ${update.location.latitude}'));
  MapSocket.errors.listen((error) => print('MapSocket error ${error.code}: ${error.message}'));
}
```

### Tracking options

| Preset | Behaviour |
|---|---|
| `TrackingOptions.efficient` | ~every 15 min, low power. iOS: significant-change service (survives termination). |
| `TrackingOptions.responsive` | ~every 2.5 min while moving; one `stopped` location, then quiet while stationary. |
| `TrackingOptions.continuous` | ~every 30 s at GPS accuracy. Android: foreground service with a notification. |

Each platform applies its own tuned values for a preset. Override fields with `copyWith`, or build your own:

```dart
await MapSocket.startTracking(
  TrackingOptions.continuous.copyWith(notificationTitle: 'On a delivery'),
);

await MapSocket.startTracking(const TrackingOptions.custom(
  desiredIntervalSeconds: 60,
  distanceFilterMeters: 25,
  desiredAccuracy: DesiredAccuracy.high,
  stopWhenStationary: true,
));
```

`useSignificantLocationChanges` is iOS only; `foregroundService`, `notificationTitle` and `notificationText` are
Android only.

### Context, places, elevation

```dart
final context = await MapSocket.getContext(37.7749, -122.4194);
final places = await MapSocket.searchPlaces(37.7749, -122.4194, radius: 500, categories: ['coffee-shop']);
final elevation = await MapSocket.getElevation(
  const [Coordinate(36.5785, -118.2923)],
  units: ElevationUnits.feet,
);

// A profile along a line (2–1,000 points) or an encoded polyline: samples, length, min/max, ascent and descent.
final profile = await MapSocket.getElevationProfile(
  line: const [Coordinate(36.5785, -118.2923), Coordinate(36.5868, -118.2400)],
  samples: 50, // or spacing: 25 (meters); neither: 100 samples
);
print('${profile.length} m, up ${profile.ascent} ${profile.units.value}');
final fromRoute = await MapSocket.getElevationProfile(polyline: encodedPolyline, precision: 5);
```

### Geofence search and checks

All three are stateless: no user is updated and no events fire.

```dart
// The project's geofences near a point, nearest first, with the distance to each one's edge (0 inside).
final nearby = await MapSocket.searchGeofences(37.7749, -122.4194, radius: 2000, tags: ['store']);
print('${nearby.first.externalId} is ${nearby.first.distance} m away');

// Which geofences each of up to 1,000 points is inside, in input order. The id is yours and comes back.
final results = await MapSocket.checkPoints([
  const CheckPoint(37.7749, -122.4194, id: 'stop-1'),
  const CheckPoint(37.8044, -122.2712, id: 'stop-2'),
], tag: 'store');
for (final r in results) {
  print('${r.id}: ${r.inside ? r.geofences.map((g) => g.externalId).join(', ') : 'outside'}');
}

// One geofence: inside or not, and how far from its edge. A 404 `not_found` if the project has no such geofence.
final check = await MapSocket.checkGeofence('store', 'sf-01', 37.7749, -122.4194);
```

### Trips

```dart
await MapSocket.startTrip(const TripOptions(
  externalId: 'order-42',
  destinationGeofenceTag: 'store',
  destinationGeofenceExternalId: 'sf-01',
  mode: TripMode.car,
));
await MapSocket.updateTrip(const TripUpdate(status: TripStatus.arrived));
await MapSocket.completeTrip(); // or cancelTrip(); both default to the active trip
```

**Trips with stops.** A trip with several stops, or one linked to your project and task ids, needs a secret key, so
your server starts it. The app sees it in `TripResult.trip` and in `TrackedUser.trip` (the user's active trip):
`stops` (each a `TripStop` with its `status`, location and, for the current stop, `eta`), `currentStopIndex` /
`currentStop`, `externalProjectId` and `externalTaskId`. Reaching a stop fires `GeoEventType.approachingTripStop` and
`GeoEventType.arrivedAtTripStop`; read which stop from `event.tripStop`:

```dart
MapSocket.events.listen((batch) {
  for (final event in batch.events) {
    if (event.type == GeoEventType.arrivedAtTripStop) {
      final stop = event.tripStop!;
      print('Arrived at stop ${stop.stopIndex! + 1} of ${stop.stopCount}: ${stop.stop.externalId}');
    }
  }
  print('Next stop: ${batch.user?.trip?.currentStop?.externalId}');
});
```

### Errors

Every call throws one type, `MapSocketException`:

| Field | Meaning |
|---|---|
| `status` | HTTP status, or `0` for errors on the device (no network, no permission, not initialized…) |
| `code` | API code (`invalid_request`, `plan_limit`, `rate_limited`, …) or an SDK code (`MapSocketErrorCode`) |
| `message` | Human-readable message |
| `retryAfter` | Seconds from the API's `Retry-After` header, when sent |

The native SDKs already retry 429 `rate_limited`, 502/503/504 and network errors (max 3, with backoff) and queue
failed track calls for later; `isRetryable` tells you whether an error was of that kind.

## API

| Dart | Notes |
|---|---|
| `MapSocket.initialize(publishableKey, {options})` | `MapSocketOptions(baseUrl, logLevel, timeout, attestation, cloudProjectNumber)` |
| `setUserId(id)` / `getUserId()` | Required before tracking. Persisted. |
| `setDescription(text)` / `setMetadata(map)` | Sent with every location. Persisted. |
| `getPermissionStatus()` / `requestPermissions(background:)` | `PermissionStatus.notDetermined / restricted / denied / foreground / background` |
| `trackOnce()` → `TrackResult` | One location now, one `POST /v1/track` |
| `startTracking(options)` / `stopTracking()` / `isTracking()` | Presets or custom `TrackingOptions` |
| `events` / `locations` / `errors` | `Stream<GeoEventBatch>`, `Stream<LocationUpdate>`, `Stream<MapSocketException>` |
| `getContext(lat, lng)` → `ContextResult` | `GET /v1/context` |
| `searchPlaces(lat, lng, {radius, limit, chains, categories})` → `List<Place>` | `GET /v1/search/places` |
| `getElevation(points, {units})` → `ElevationResult` | 1–100 points |
| `getElevationProfile({line or polyline, precision, samples or spacing, units})` → `ElevationProfile` | `POST /v1/elevation/profile`; 2–1,000 points |
| `searchGeofences(lat, lng, {radius, tags, limit})` → `List<Geofence>` | `GET /v1/search/geofences`; with `distance` |
| `checkPoints(points, {tag})` → `List<PointCheckResult>` | `POST /v1/geofences/check`; 1–1,000 `CheckPoint`s |
| `checkGeofence(tag, externalId, lat, lng)` → `GeofenceCheckResult` | `GET /v1/geofences/{tag}/{externalId}/check` |
| `startTrip`, `updateTrip`, `completeTrip`, `cancelTrip` → `TripResult` | `getActiveTripId()` |

Models keep the API's original JSON in `raw` for fields this version doesn't model yet. Event types unknown to this
version parse as `GeoEventType.unknown` with the string in `rawType`.

## Platform differences

- **User-Agent:** iOS requests are sent as `mapsocket-flutter/<version>`. The Android SDK has no User-Agent
  override, so Android requests go out as `mapsocket-android/<version>`.
- **Permissions:** Android 11+ sends the user to Settings for "Allow all the time"; `requestPermissions` asks for
  foreground access (and notifications on Android 13+) first, then background. Android can't tell "not asked" from
  "denied" on its own; the plugin remembers whether it asked.
- **Errors stream:** iOS also reports `trackOnce` failures on `MapSocket.errors`; Android reports only background
  tracking errors there (call errors are thrown either way).
- **Events from trips:** Android emits trip events on `MapSocket.events` too (with no user).

## What gets sent with each location

The native SDKs build every `POST /v1/track` call, including the background ones sent while Flutter isn't running.
Each call carries `latitude`, `longitude`, `accuracy`, `recordedAt`, `stopped` (stationary detection), `foreground`
(app state), `mocked` (the OS's mock / simulated-location flag), `deviceType`, `deviceOS`, `deviceMake`,
`deviceModel`, a per-install `deviceId`, and your `description` and `metadata`.

The native SDKs this plugin uses by default (iOS 0.3.0, Android 0.3.0) also send these device-reported fields:

- `speed` (m/s) and `course` (degrees, 0–360) from the fix, left out when the OS reports them as unknown;
- `emulator`: the iOS Simulator, or an Android emulator detected from `Build` fingerprint/model/hardware checks;
- `rooted`: a best-effort jailbreak / root check;
- `timeZone`: the device's IANA time zone (e.g. `Europe/Lisbon`), which the server compares with the location for
  its time-zone mismatch check. The native SDKs send it on every call; there is no option for it.

They only add to MapSocket's server-side fraud score. Nothing on the device is blocked or changes because of them,
and they need no extra permissions. `speed`, `course`, `emulator` and `rooted` came with iOS 0.1.2 and Android
0.1.1, `timeZone` with iOS 0.3.0 and Android 0.3.0.

## Device attestation

Off by default. With `attestation: true`, the native SDKs prove to MapSocket that track calls come from your genuine
app on a real device: Apple's App Attest on iOS, Google Play Integrity on Android. The verdict feeds MapSocket's fraud
checks. It isn't on the free Sandbox: it needs pay as you go.

```dart
await MapSocket.initialize('pk_live_example', options: const MapSocketOptions(attestation: true));

// Android app distributed only outside Google Play: also pass its Google Cloud project number.
await MapSocket.initialize(
  'pk_live_example',
  options: const MapSocketOptions(attestation: true, cloudProjectNumber: 123456789012),
);
```

Set up, once:

- **iOS:** in Xcode, Runner → Signing & Capabilities → + Capability → **App Attest** (entitlement
  `com.apple.developer.devicecheck.appattest-environment`). In the MapSocket dashboard, set your **Team ID** and
  **bundle ID** under the fraud checks' device attestation setup.
- **Android:** in the Google Play Console, link a Google Cloud project to the app for the Play Integrity API (Protected
  with Play → Play Integrity API → Link Cloud project). Create a service account in that project and download a JSON
  key. In the MapSocket dashboard, turn on device integrity checks and set the **package name** and the **service
  account key**. `cloudProjectNumber` is only for apps not on Google Play. Needs Android 7.0 (API 24) or later; read
  Google's Play Integrity terms before turning it on. The native SDK's README has the details.

What happens:

- The native SDK attests at start-up (once a user id is set) and again shortly before the verdict expires, with
  backoff after errors. It runs in the background: track calls never wait for it.
- It is skipped silently where it can't run: the iOS Simulator, Macs, Android devices and emulators without the Play
  Store, Android below 7.0.
- No new permissions or Info.plist keys.

The verdict comes back on track results as `user.fraud.device`:

```dart
final result = await MapSocket.trackOnce();
final device = result.user?.fraud?.device;
print('${device?.verdict} until ${device?.expiresAt}'); // AttestationVerdict.passed / failed / unknown
```

With the publishable key the app uses, `user.fraud` holds only `passed` and `device`; the score, signals and block
state are for your server (secret key, webhooks). Both may be null. Like the device fields above, the verdict only
feeds MapSocket's server-side checks; the SDK doesn't change anything on the device because of it.

`TrackedUser.recordedAt` is the stored location's own time (the `recordedAt` it was sent with); `lastSeenAt` is when
MapSocket received it, by the server's clock.

## Example

[`example/`](example/) is a small app: permissions, track once, start/stop tracking, context, elevation and a live log
of the three streams. Run it with your publishable key:

```sh
cd example
flutter run --dart-define=MAPSOCKET_KEY=pk_live_example
```

## Development

```sh
flutter pub get
flutter analyze
flutter test
```

Building the example against local SDK checkouts (before the native SDKs have release tags):

```sh
# Android: publish the SDK to a folder and point the plugin at it.
(cd ../mapsocket-android && ./gradlew :mapsocket:publishReleasePublicationToMavenLocal -Dmaven.repo.local=$PWD/../.m2-mapsocket)
MAPSOCKET_ANDROID_MAVEN_REPO=$PWD/../.m2-mapsocket flutter build apk --debug   # from example/
# If the checkout's version (mapsocket/build.gradle.kts) isn't the plugin's default, name it:
#   env MAPSOCKET_ANDROID_MAVEN_REPO=… ORG_GRADLE_PROJECT_mapsocket.androidSdkVersion=<version> flutter build apk --debug

# iOS (Swift Package Manager): build against a local mapsocket-ios checkout.
MAPSOCKET_IOS_PATH=/path/to/mapsocket-ios flutter build ios --simulator --no-codesign   # from example/
```

The Dart tests mock the method and event channels; they make no network calls.

## Licence

MIT. Copyright (c) 2026 MapSocket.
