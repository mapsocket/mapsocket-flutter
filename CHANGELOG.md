# Changelog

## Unreleased

- Android: the Gradle property `mapsocket.androidSdkVersion` picks a newer MapSocket Android SDK release than the
  plugin's default (0.1.0), so apps don't have to wait for a plugin release.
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
