import Flutter
import Foundation
import MapSocket
import UIKit

/// Bridges the MapSocket iOS SDK (`enum MapSocket`) to Dart. All tracking logic lives in the SDK; this class only
/// converts arguments and results.
///
/// Method channel `com.mapsocket/flutter`; event channel `com.mapsocket/flutter/events`, whose payloads are maps with
/// `type` = `events` | `location` | `error`.
public final class MapSocketFlutterPlugin: NSObject, FlutterPlugin, FlutterStreamHandler, MapSocketDelegate {
    static let methodChannelName = "com.mapsocket/flutter"
    static let eventChannelName = "com.mapsocket/flutter/events"

    private var sink: FlutterEventSink?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let instance = MapSocketFlutterPlugin()
        let channel = FlutterMethodChannel(name: methodChannelName, binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(instance, channel: channel)
        let events = FlutterEventChannel(name: eventChannelName, binaryMessenger: registrar.messenger())
        events.setStreamHandler(instance)
        // Held weakly by the SDK; the registrar keeps the instance alive.
        MapSocket.delegate = instance
    }

    // MARK: - Background relaunch

    static let configKey = "com.mapsocket.flutter.initialize"

    /// Initializes the SDK with the settings from the last `MapSocket.initialize` call in Dart, which resumes tracking
    /// if it was on. Call it from `application(_:didFinishLaunchingWithOptions:)`: when iOS relaunches a terminated app
    /// for a location event it may not start the Flutter engine, and without this tracking would stay off until the
    /// user opens the app. Does nothing if the SDK is already initialized or Dart never initialized it.
    @objc public static func restoreTracking() {
        guard !MapSocket.isInitialized,
              let saved = UserDefaults.standard.dictionary(forKey: configKey) else { return }
        try? initialize(with: saved)
    }

    static func initialize(with args: [String: Any]) throws {
        guard let key = args["publishableKey"] as? String else { throw invalid("publishableKey is required.") }
        var options = MapSocketOptions()
        if let raw = args["baseUrl"] as? String {
            guard let url = URL(string: raw) else { throw invalid("baseUrl isn't a valid URL.") }
            options.baseUrl = url
        }
        options.logLevel = logLevel(args["logLevel"] as? String)
        if let millis = args["timeoutMillis"] as? NSNumber {
            options.timeout = millis.doubleValue / 1000
        }
        options.userAgent = args["userAgent"] as? String
        // App Attest; skipped silently by the iOS SDK where unsupported (Simulator, Mac). `cloudProjectNumber` is
        // Android-only.
        options.attestation = (args["attestation"] as? Bool) ?? false
        try MapSocket.initialize(publishableKey: key, options: options)
    }

    /// Only plist-safe values (no NSNull).
    static func savedConfig(_ args: [String: Any]) -> [String: Any] {
        args.filter { $0.value is String || $0.value is NSNumber }
    }

    // MARK: - FlutterStreamHandler

    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        sink = events
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        sink = nil
        return nil
    }

    // MARK: - MapSocketDelegate (main thread)

    public func didReceiveEvents(_ events: [GeoEvent], user: TrackedUser?) {
        sink?([
            "type": "events",
            "events": events.compactMap { try? Self.encode($0) },
            "user": user.flatMap { try? Self.encode($0) } ?? NSNull(),
        ])
    }

    public func didUpdateLocation(_ update: LocationUpdate) {
        var payload = Self.locationUpdateMap(update)
        payload["type"] = "location"
        sink?(payload)
    }

    public func didFail(_ error: MapSocketError) {
        var payload = Self.errorMap(error)
        payload["type"] = "error"
        sink?(payload)
    }

    // MARK: - Method calls

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        do {
            switch call.method {
            case "initialize":
                try Self.initialize(with: args)
                // Saved so restoreTracking() can bring the SDK back when iOS relaunches the app without Flutter.
                UserDefaults.standard.set(Self.savedConfig(args), forKey: Self.configKey)
                result(nil)

            case "setUserId":
                try Self.requireInitialized()
                MapSocket.setUserId(args["userId"] as? String)
                result(nil)

            case "getUserId":
                result(MapSocket.getUserId())

            case "setDescription":
                try Self.requireInitialized()
                MapSocket.setDescription(args["description"] as? String)
                result(nil)

            case "setMetadata":
                try Self.requireInitialized()
                MapSocket.setMetadata(try Self.jsonObject(args["metadata"]))
                result(nil)

            case "getPermissionStatus":
                result(MapSocket.permissionStatus.rawValue)

            case "requestPermissions":
                let background = args["background"] as? Bool ?? false
                MapSocket.requestPermissions(background: background) { status in
                    result(status.rawValue)
                }

            case "trackOnce":
                run(result) { try Self.encode(try await MapSocket.trackOnce()) }

            case "startTracking":
                try MapSocket.startTracking(options: try Self.trackingOptions(args))
                result(nil)

            case "stopTracking":
                MapSocket.stopTracking()
                result(nil)

            case "isTracking":
                result(MapSocket.isTracking)

            case "getContext":
                let lat = try Self.double(args, "latitude")
                let lng = try Self.double(args, "longitude")
                run(result) { try Self.encode(try await MapSocket.getContext(latitude: lat, longitude: lng)) }

            case "searchPlaces":
                let lat = try Self.double(args, "latitude")
                let lng = try Self.double(args, "longitude")
                let radius = (args["radius"] as? NSNumber)?.doubleValue
                let limit = (args["limit"] as? NSNumber)?.intValue
                let chains = args["chains"] as? [String]
                let categories = args["categories"] as? [String]
                run(result) {
                    let places = try await MapSocket.searchPlaces(
                        latitude: lat, longitude: lng, radius: radius, limit: limit, chains: chains, categories: categories
                    )
                    return try places.map { try Self.encode($0) }
                }

            case "getElevation":
                let points = try Self.coordinates(args["points"])
                let units = Self.elevationUnits(args)
                run(result) { try Self.encode(try await MapSocket.getElevation(points, units: units)) }

            case "getElevationProfile":
                let sampling = try Self.sampling(args)
                let units = Self.elevationUnits(args)
                if let rawLine = args["line"], !(rawLine is NSNull) {
                    let line = try Self.coordinates(rawLine)
                    run(result) { try Self.encode(try await MapSocket.getElevationProfile(line, sampling: sampling, units: units)) }
                } else if let polyline = args["polyline"] as? String {
                    let precision = (args["precision"] as? NSNumber)?.intValue
                    run(result) {
                        try Self.encode(
                            try await MapSocket.getElevationProfile(
                                polyline: polyline, precision: precision, sampling: sampling, units: units
                            )
                        )
                    }
                } else {
                    throw Self.invalid("line or polyline is required.")
                }

            case "searchGeofences":
                let lat = try Self.double(args, "latitude")
                let lng = try Self.double(args, "longitude")
                let radius = (args["radius"] as? NSNumber)?.doubleValue
                let tags = args["tags"] as? [String]
                let limit = (args["limit"] as? NSNumber)?.intValue
                run(result) {
                    let geofences = try await MapSocket.searchGeofences(
                        latitude: lat, longitude: lng, radius: radius, tags: tags, limit: limit
                    )
                    return try geofences.map { try Self.encode($0) }
                }

            case "checkPoints":
                let rawPoints = args["points"] as? [[String: Any]] ?? []
                let points = try rawPoints.map {
                    CheckPoint(
                        id: $0["id"] as? String,
                        latitude: try Self.double($0, "latitude"),
                        longitude: try Self.double($0, "longitude")
                    )
                }
                let tag = args["tag"] as? String
                run(result) {
                    let results = try await MapSocket.checkPoints(points, tag: tag)
                    return try results.map { try Self.encode($0) }
                }

            case "checkGeofence":
                guard let tag = args["tag"] as? String, let externalId = args["externalId"] as? String else {
                    throw Self.invalid("tag and externalId are required.")
                }
                let lat = try Self.double(args, "latitude")
                let lng = try Self.double(args, "longitude")
                run(result) {
                    try Self.encode(
                        try await MapSocket.checkGeofence(tag: tag, externalId: externalId, latitude: lat, longitude: lng)
                    )
                }

            case "startTrip":
                let options = try Self.tripOptions(args)
                run(result) { try Self.encode(try await MapSocket.startTrip(options)) }

            case "updateTrip":
                guard let raw = args["update"] as? [String: Any] else { throw Self.invalid("update is required.") }
                let update = try Self.tripUpdate(raw)
                let tripId = args["tripId"] as? String
                run(result) { try Self.encode(try await MapSocket.updateTrip(update, tripId: tripId)) }

            case "completeTrip":
                let tripId = args["tripId"] as? String
                run(result) { try Self.encode(try await MapSocket.completeTrip(tripId: tripId)) }

            case "cancelTrip":
                let tripId = args["tripId"] as? String
                run(result) { try Self.encode(try await MapSocket.cancelTrip(tripId: tripId)) }

            case "getActiveTripId":
                result(MapSocket.activeTripId)

            default:
                result(FlutterMethodNotImplemented)
            }
        } catch {
            result(Self.flutterError(error))
        }
    }

    /// Runs an async SDK call and answers on the main thread.
    private func run(_ result: @escaping FlutterResult, _ body: @escaping () async throws -> Any) {
        Task {
            do {
                let value = try await body()
                DispatchQueue.main.async { result(value) }
            } catch {
                let flutterError = Self.flutterError(error)
                DispatchQueue.main.async { result(flutterError) }
            }
        }
    }

    // MARK: - Argument mapping

    static func requireInitialized() throws {
        if !MapSocket.isInitialized {
            throw MapSocketError(
                status: 0,
                code: MapSocketError.Code.notInitialized,
                message: "Call MapSocket.initialize(publishableKey) first."
            )
        }
    }

    static func invalid(_ message: String) -> MapSocketError {
        MapSocketError(status: 0, code: MapSocketError.Code.invalidRequest, message: message)
    }

    static func double(_ args: [String: Any], _ key: String) throws -> Double {
        guard let n = args[key] as? NSNumber else { throw invalid("\(key) is required.") }
        return n.doubleValue
    }

    static func coordinates(_ value: Any?) throws -> [Coordinate] {
        let raw = value as? [[String: Any]] ?? []
        return try raw.map { Coordinate(latitude: try double($0, "latitude"), longitude: try double($0, "longitude")) }
    }

    static func elevationUnits(_ args: [String: Any]) -> ElevationUnits {
        ElevationUnits(rawValue: args["units"] as? String ?? "m") ?? .meters
    }

    /// `samples` or `spacing` from Dart (at most one), or nil for the API's default.
    static func sampling(_ args: [String: Any]) throws -> ElevationProfileSampling? {
        let samples = args["samples"] as? NSNumber
        let spacing = args["spacing"] as? NSNumber
        switch (samples, spacing) {
        case (nil, nil): return nil
        case let (samples?, nil): return .samples(samples.intValue)
        case let (nil, spacing?): return .spacing(spacing.doubleValue)
        default: throw invalid("Give samples or spacing, not both.")
        }
    }

    static func logLevel(_ name: String?) -> LogLevel {
        switch name {
        case "none": return .none
        case "error": return .error
        case "info": return .info
        case "debug": return .debug
        default: return .warning
        }
    }

    /// A JSON object from Dart, or nil for null / absent.
    static func jsonObject(_ value: Any?) throws -> [String: JSONValue]? {
        guard let value = value, !(value is NSNull) else { return nil }
        guard let json = JSONValue(any: value), let object = json.objectValue else {
            throw invalid("metadata must be a map of JSON values.")
        }
        return object
    }

    static func date(_ value: Any?) throws -> Date? {
        guard let raw = value as? String else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: raw) { return d }
        if let d = ISO8601DateFormatter().date(from: raw) { return d }
        throw invalid("scheduledArrivalAt must be an ISO-8601 date-time.")
    }

    static func tripMode(_ value: Any?) throws -> TripMode? {
        guard let raw = value as? String else { return nil }
        guard let mode = TripMode(rawValue: raw) else { throw invalid("Unknown trip mode \(raw).") }
        return mode
    }

    /// A preset (with the platform's values) plus any fields Dart set, or fully custom options.
    static func trackingOptions(_ args: [String: Any]) throws -> TrackingOptions {
        let preset = args["preset"] as? String ?? TrackingOptions.customName
        let interval = (args["desiredIntervalSeconds"] as? NSNumber)?.doubleValue
        var options: TrackingOptions
        if let base = TrackingOptions.preset(named: preset) {
            options = base
        } else {
            guard let interval = interval else {
                throw invalid("desiredIntervalSeconds is required for custom options.")
            }
            options = TrackingOptions(desiredIntervalSeconds: interval)
        }
        if let interval = interval { options.desiredIntervalSeconds = max(0, interval) }
        if let d = args["distanceFilterMeters"] as? NSNumber { options.distanceFilterMeters = max(0, d.doubleValue) }
        if let a = args["desiredAccuracy"] as? String {
            guard let accuracy = TrackingOptions.Accuracy(rawValue: a) else { throw invalid("Unknown accuracy \(a).") }
            options.desiredAccuracy = accuracy
        }
        if let s = args["stopWhenStationary"] as? Bool { options.stopWhenStationary = s }
        if let s = args["useSignificantLocationChanges"] as? Bool { options.useSignificantLocationChanges = s }
        return options
    }

    static func tripOptions(_ args: [String: Any]) throws -> TripOptions {
        guard let externalId = args["externalId"] as? String else { throw invalid("externalId is required.") }
        return TripOptions(
            externalId: externalId,
            destinationGeofenceTag: args["destinationGeofenceTag"] as? String,
            destinationGeofenceExternalId: args["destinationGeofenceExternalId"] as? String,
            mode: try tripMode(args["mode"]),
            approachingThreshold: (args["approachingThreshold"] as? NSNumber)?.intValue,
            scheduledArrivalAt: try date(args["scheduledArrivalAt"]),
            metadata: try jsonObject(args["metadata"])
        )
    }

    static func tripUpdate(_ args: [String: Any]) throws -> TripUpdate {
        guard let raw = args["status"] as? String, let status = TripStatus(rawValue: raw) else {
            throw invalid("Unknown trip status \(String(describing: args["status"])).")
        }
        return TripUpdate(
            status: status,
            mode: try tripMode(args["mode"]),
            destinationGeofenceTag: args["destinationGeofenceTag"] as? String,
            destinationGeofenceExternalId: args["destinationGeofenceExternalId"] as? String,
            approachingThreshold: (args["approachingThreshold"] as? NSNumber)?.intValue,
            scheduledArrivalAt: try date(args["scheduledArrivalAt"]),
            metadata: try jsonObject(args["metadata"])
        )
    }

    // MARK: - Result mapping

    /// A Codable SDK model as Foundation values in the API's JSON shape.
    static func encode<T: Encodable>(_ value: T) throws -> Any {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    static func locationUpdateMap(_ update: LocationUpdate) -> [String: Any] {
        let fix = update.location
        return [
            "location": [
                "latitude": fix.latitude,
                "longitude": fix.longitude,
                "accuracy": fix.accuracy >= 0 ? fix.accuracy as Any : NSNull(),
                "recordedAtMillis": Int64((fix.timestamp.timeIntervalSince1970 * 1000).rounded()),
                "speed": fix.speed.map { $0 as Any } ?? NSNull(),
                "mocked": fix.isSimulated.map { $0 as Any } ?? NSNull(),
            ] as [String: Any],
            "stopped": update.stopped,
            "status": update.status.rawValue,
            "skipReason": update.skipReason?.rawValue ?? NSNull(),
        ]
    }

    static func errorMap(_ error: MapSocketError) -> [String: Any] {
        [
            "status": error.status,
            "code": error.code,
            "message": error.message,
            "retryAfter": error.retryAfter.map { $0 as Any } ?? NSNull(),
        ]
    }

    static func flutterError(_ error: Error) -> FlutterError {
        let e = MapSocketError.from(error)
        return FlutterError(code: e.code, message: e.message, details: errorMap(e))
    }
}
