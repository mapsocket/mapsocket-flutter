/// MapSocket for Flutter: background location tracking, geofence events, trips, places and elevation.
///
/// Wraps the native MapSocket iOS and Android SDKs. See https://mapsocket.com/docs/api/ .
library;

export 'src/exception.dart';
export 'src/mapsocket.dart';
export 'src/models.dart' hide asJsonMap, errorFromJson, normalizeJson;
export 'src/options.dart';
