package com.mapsocket.flutter

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import com.mapsocket.CheckPoint
import com.mapsocket.Coordinate
import com.mapsocket.DesiredAccuracy
import com.mapsocket.DeviceAttestation
import com.mapsocket.ElevationProfile
import com.mapsocket.ElevationResult
import com.mapsocket.ElevationUnits
import com.mapsocket.GeoEvent
import com.mapsocket.GeofenceCheckResult
import com.mapsocket.GeofenceRef
import com.mapsocket.LocationUpdate
import com.mapsocket.LogLevel
import com.mapsocket.MapSocket
import com.mapsocket.MapSocketError
import com.mapsocket.MapSocketListener
import com.mapsocket.MapSocketOptions
import com.mapsocket.MapSocketPermissions
import com.mapsocket.PlaceRef
import com.mapsocket.PointCheckResult
import com.mapsocket.RegionRef
import com.mapsocket.TrackedUser
import com.mapsocket.TrackingOptions
import com.mapsocket.TripMode
import com.mapsocket.TripOptions
import com.mapsocket.TripStatus
import com.mapsocket.TripUpdate
import com.mapsocket.UserFraud
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/**
 * Bridges the MapSocket Android SDK (`com.mapsocket.MapSocket`) to Dart. All tracking logic lives in the SDK; this
 * class only converts arguments and results.
 *
 * Method channel `com.mapsocket/flutter`; event channel `com.mapsocket/flutter/events`, whose payloads are maps with
 * `type` = `events` | `location` | `error`.
 */
public class MapSocketFlutterPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var channel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private lateinit var appContext: Context
    private val main = Handler(Looper.getMainLooper())
    private var scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    private var sink: EventChannel.EventSink? = null
    private var activityBinding: ActivityPluginBinding? = null

    private var pendingPermission: MethodChannel.Result? = null
    private var pendingBackground = false
    private val askedThisRequest = mutableSetOf<String>()

    private val listener = object : MapSocketListener {
        override fun onEvents(events: List<GeoEvent>, user: TrackedUser?) {
            emit(
                mapOf(
                    "type" to "events",
                    "events" to events.map(::eventToMap),
                    "user" to user?.let(::userToMap),
                ),
            )
        }

        override fun onLocationUpdated(update: LocationUpdate) {
            emit(locationUpdateToMap(update) + ("type" to "location"))
        }

        override fun onError(error: MapSocketError) {
            emit(errorToMap(error) + ("type" to "error"))
        }
    }

    /* ---------------- FlutterPlugin ---------------- */

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        channel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel.setStreamHandler(this)
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        MapSocket.addListener(listener)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        MapSocket.removeListener(listener)
        channel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        sink = null
        scope.cancel()
    }

    /* ---------------- EventChannel ---------------- */

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    /** Listener callbacks already run on the main thread, which is where the sink must be used. */
    private fun emit(payload: Map<String, Any?>) {
        main.post { sink?.success(payload) }
    }

    /* ---------------- ActivityAware ---------------- */

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = detachActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() = detachActivity()

    private fun detachActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
    }

    /* ---------------- MethodChannel ---------------- */

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "initialize" -> {
                    MapSocket.initialize(
                        appContext,
                        call.requireString("publishableKey"),
                        MapSocketOptions(
                            baseUrl = call.argument<String>("baseUrl") ?: "https://api.mapsocket.com",
                            logLevel = logLevel(call.argument<String>("logLevel")),
                            timeoutMillis = call.argument<Number>("timeoutMillis")?.toInt() ?: 10_000,
                            // Play Integrity; the Android SDK skips it on API < 24 and where Play Integrity can't run.
                            attestation = call.argument<Boolean>("attestation") ?: false,
                            cloudProjectNumber = call.argument<Number>("cloudProjectNumber")?.toLong(),
                        ),
                    )
                    // The Android SDK has no User-Agent override yet; requests go out as mapsocket-android/<version>.
                    result.success(null)
                }
                "setUserId" -> {
                    MapSocket.setUserId(call.argument<String>("userId"))
                    result.success(null)
                }
                "getUserId" -> result.success(if (MapSocket.isInitialized()) MapSocket.getUserId() else null)
                "setDescription" -> {
                    MapSocket.setDescription(call.argument<String>("description"))
                    result.success(null)
                }
                "setMetadata" -> {
                    MapSocket.setMetadata(call.argument<Map<String, Any?>>("metadata"))
                    result.success(null)
                }
                "getPermissionStatus" -> result.success(permissionStatus(appContext))
                "requestPermissions" -> requestPermissions(call.argument<Boolean>("background") ?: false, result)
                "trackOnce" -> async(result) { jsonToMap(MapSocket.trackOnce().rawJson) }
                "startTracking" -> {
                    MapSocket.startTracking(trackingOptions(call))
                    result.success(null)
                }
                "stopTracking" -> {
                    if (MapSocket.isInitialized()) MapSocket.stopTracking()
                    result.success(null)
                }
                "isTracking" -> result.success(MapSocket.isTracking())
                "getContext" -> {
                    val lat = call.requireDouble("latitude")
                    val lng = call.requireDouble("longitude")
                    async(result) { jsonToMap(MapSocket.getContext(lat, lng).rawJson) }
                }
                "searchPlaces" -> {
                    val lat = call.requireDouble("latitude")
                    val lng = call.requireDouble("longitude")
                    val radius = call.argument<Number>("radius")?.toDouble()
                    val limit = call.argument<Number>("limit")?.toInt()
                    val chains = call.argument<List<String>>("chains")
                    val categories = call.argument<List<String>>("categories")
                    async(result) {
                        MapSocket.searchPlaces(lat, lng, radius, limit, chains, categories).map { jsonToMap(it.rawJson) }
                    }
                }
                "getElevation" -> {
                    val points = coordinates(call.argument<List<Map<String, Any?>>>("points"))
                    val units = elevationUnits(call)
                    async(result) { elevationToMap(MapSocket.getElevation(points, units)) }
                }
                "getElevationProfile" -> {
                    val line = call.argument<List<Map<String, Any?>>>("line")?.let(::coordinates)
                    val polyline = call.argument<String>("polyline")
                    val precision = call.argument<Number>("precision")?.toInt()
                    val samples = call.argument<Number>("samples")?.toInt()
                    val spacing = call.argument<Number>("spacing")?.toDouble()
                    val units = elevationUnits(call)
                    async(result) {
                        val profile = when {
                            line != null ->
                                MapSocket.getElevationProfile(line = line, samples = samples, spacing = spacing, units = units)
                            polyline != null -> MapSocket.getElevationProfile(
                                polyline = polyline,
                                precision = precision,
                                samples = samples,
                                spacing = spacing,
                                units = units,
                            )
                            else -> invalid("line or polyline is required.")
                        }
                        elevationProfileToMap(profile)
                    }
                }
                "searchGeofences" -> {
                    val lat = call.requireDouble("latitude")
                    val lng = call.requireDouble("longitude")
                    val radius = call.argument<Number>("radius")?.toDouble()
                    val tags = call.argument<List<String>>("tags")
                    val limit = call.argument<Number>("limit")?.toInt()
                    async(result) {
                        MapSocket.searchGeofences(lat, lng, radius, tags, limit).map { jsonToMap(it.rawJson) }
                    }
                }
                "checkPoints" -> {
                    val points = (call.argument<List<Map<String, Any?>>>("points") ?: emptyList()).map {
                        CheckPoint(
                            (it["latitude"] as? Number)?.toDouble() ?: invalid("Each point needs a latitude."),
                            (it["longitude"] as? Number)?.toDouble() ?: invalid("Each point needs a longitude."),
                            it["id"] as? String,
                        )
                    }
                    val tag = call.argument<String>("tag")
                    async(result) { MapSocket.checkPoints(points, tag).map(::pointCheckToMap) }
                }
                "checkGeofence" -> {
                    val tag = call.requireString("tag")
                    val externalId = call.requireString("externalId")
                    val lat = call.requireDouble("latitude")
                    val lng = call.requireDouble("longitude")
                    async(result) { geofenceCheckToMap(MapSocket.checkGeofence(tag, externalId, lat, lng)) }
                }
                "startTrip" -> {
                    val options = tripOptions(call.arguments.asStringMap())
                    async(result) { jsonToMap(MapSocket.startTrip(options).rawJson) }
                }
                "updateTrip" -> {
                    val update = tripUpdate(call.argument<Map<String, Any?>>("update") ?: invalid("update is required."))
                    val tripId = call.argument<String>("tripId")
                    async(result) { jsonToMap(MapSocket.updateTrip(update, tripId).rawJson) }
                }
                "completeTrip" -> {
                    val tripId = call.argument<String>("tripId")
                    async(result) { jsonToMap(MapSocket.completeTrip(tripId).rawJson) }
                }
                "cancelTrip" -> {
                    val tripId = call.argument<String>("tripId")
                    async(result) { jsonToMap(MapSocket.cancelTrip(tripId).rawJson) }
                }
                "getActiveTripId" -> result.success(if (MapSocket.isInitialized()) MapSocket.getActiveTripId() else null)
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            fail(result, e)
        }
    }

    /** Runs a suspend SDK call off the main thread and answers on the main thread. */
    private fun async(result: MethodChannel.Result, block: suspend () -> Any?) {
        scope.launch {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: Throwable) {
                main.post { fail(result, e) }
            }
        }
    }

    private fun fail(result: MethodChannel.Result, e: Throwable) {
        val error = when (e) {
            is MapSocketError -> e
            is IllegalArgumentException ->
                MapSocketError(0, MapSocketError.INVALID_REQUEST, e.message ?: "Invalid argument.", cause = e)
            else -> MapSocketError(0, "unknown", e.message ?: e.javaClass.simpleName, cause = e)
        }
        result.error(error.code, error.message, errorToMap(error))
    }

    /* ---------------- permissions ---------------- */

    private fun requestPermissions(background: Boolean, result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (activity == null) {
            fail(result, MapSocketError(0, MapSocketError.PERMISSION_DENIED, "requestPermissions needs a foreground activity."))
            return
        }
        if (pendingPermission != null) {
            fail(result, MapSocketError(0, MapSocketError.INVALID_REQUEST, "A permission request is already running."))
            return
        }
        pendingPermission = result
        pendingBackground = background
        askedThisRequest.clear()
        askNext(activity)
    }

    /** Asks for the next step (foreground, then background), never the same permission twice in one request. */
    private fun askNext(activity: Activity) {
        val needed = MapSocketPermissions.permissionsToRequest(activity, pendingBackground)
            .filter { it !in askedThisRequest }
        if (needed.isEmpty()) {
            finishPermissions()
            return
        }
        askedThisRequest += needed
        prefs(activity).edit().putBoolean(PREF_ASKED, true).apply()
        activity.requestPermissions(needed.toTypedArray(), MapSocketPermissions.REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != MapSocketPermissions.REQUEST_CODE || pendingPermission == null) return false
        val activity = activityBinding?.activity
        val anyGranted = grantResults.any { it == PackageManager.PERMISSION_GRANTED }
        if (activity != null && anyGranted) askNext(activity) else finishPermissions()
        return true
    }

    private fun finishPermissions() {
        val result = pendingPermission ?: return
        pendingPermission = null
        askedThisRequest.clear()
        result.success(permissionStatus(appContext))
    }

    private fun permissionStatus(ctx: Context): String = when {
        MapSocketPermissions.hasLocationPermission(ctx) && MapSocketPermissions.hasBackgroundLocationPermission(ctx) ->
            "background"
        MapSocketPermissions.hasLocationPermission(ctx) -> "foreground"
        prefs(ctx).getBoolean(PREF_ASKED, false) -> "denied"
        else -> "notDetermined"
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /* ---------------- argument mapping ---------------- */

    private fun trackingOptions(call: MethodCall): TrackingOptions {
        val preset = call.argument<String>("preset") ?: TrackingOptions.CUSTOM
        val interval = call.argument<Number>("desiredIntervalSeconds")?.toLong()
        val base = TrackingOptions.fromPreset(preset)
            ?: TrackingOptions(
                desiredIntervalSeconds = interval ?: invalid("desiredIntervalSeconds is required for custom options."),
            )
        return base.copy(
            desiredIntervalSeconds = interval ?: base.desiredIntervalSeconds,
            distanceFilterMeters = call.argument<Number>("distanceFilterMeters")?.toFloat() ?: base.distanceFilterMeters,
            desiredAccuracy = call.argument<String>("desiredAccuracy")?.let { DesiredAccuracy.fromValue(it) }
                ?: base.desiredAccuracy,
            stopWhenStationary = call.argument<Boolean>("stopWhenStationary") ?: base.stopWhenStationary,
            foregroundService = call.argument<Boolean>("foregroundService") ?: base.foregroundService,
            notificationTitle = call.argument<String>("notificationTitle") ?: base.notificationTitle,
            notificationText = call.argument<String>("notificationText") ?: base.notificationText,
        )
    }

    private fun tripOptions(args: Map<String, Any?>): TripOptions = TripOptions(
        externalId = args["externalId"] as? String ?: invalid("externalId is required."),
        mode = TripMode.fromValue(args["mode"] as? String),
        destinationGeofenceTag = args["destinationGeofenceTag"] as? String,
        destinationGeofenceExternalId = args["destinationGeofenceExternalId"] as? String,
        approachingThreshold = (args["approachingThreshold"] as? Number)?.toInt(),
        scheduledArrivalAt = args["scheduledArrivalAt"] as? String,
        metadata = args["metadata"].asStringMapOrNull(),
    )

    private fun tripUpdate(args: Map<String, Any?>): TripUpdate = TripUpdate(
        status = TripStatus.fromValue(args["status"] as? String) ?: invalid("Unknown trip status ${args["status"]}."),
        mode = TripMode.fromValue(args["mode"] as? String),
        destinationGeofenceTag = args["destinationGeofenceTag"] as? String,
        destinationGeofenceExternalId = args["destinationGeofenceExternalId"] as? String,
        approachingThreshold = (args["approachingThreshold"] as? Number)?.toInt(),
        scheduledArrivalAt = args["scheduledArrivalAt"] as? String,
        metadata = args["metadata"].asStringMapOrNull(),
    )

    private fun coordinates(points: List<Map<String, Any?>>?): List<Coordinate> = (points ?: emptyList()).map {
        Coordinate(
            (it["latitude"] as? Number)?.toDouble() ?: invalid("Each point needs a latitude."),
            (it["longitude"] as? Number)?.toDouble() ?: invalid("Each point needs a longitude."),
        )
    }

    private fun elevationUnits(call: MethodCall): ElevationUnits =
        if (call.argument<String>("units") == "ft") ElevationUnits.FEET else ElevationUnits.METERS

    private fun logLevel(name: String?): LogLevel =
        LogLevel.entries.firstOrNull { it.name.equals(name, ignoreCase = true) } ?: LogLevel.WARNING

    /* ---------------- result mapping ---------------- */

    private fun eventToMap(event: GeoEvent): Map<String, Any?> = jsonToMap(event.rawJson)

    private fun point(c: Coordinate?): Map<String, Any?>? =
        c?.let { mapOf("type" to "Point", "coordinates" to listOf(it.longitude, it.latitude)) }

    private fun geofenceRefToMap(g: GeofenceRef): Map<String, Any?> = mapOf(
        "id" to g.id,
        "tag" to g.tag,
        "externalId" to g.externalId,
        "description" to g.description,
        "metadata" to g.metadata,
        "externalProjectId" to g.externalProjectId,
        "externalTaskId" to g.externalTaskId,
    )

    private fun placeRefToMap(p: PlaceRef?): Map<String, Any?>? = p?.let {
        mapOf("id" to it.id, "name" to it.name, "chain" to it.chain, "categories" to it.categories)
    }

    private fun regionToMap(r: RegionRef?): Map<String, Any?>? = r?.let {
        mapOf("type" to it.type, "code" to it.code, "name" to it.name, "flag" to it.flag, "allowed" to it.allowed)
    }

    /** The Android SDK hands listeners a parsed user without its JSON; rebuild the API shape. */
    private fun userToMap(u: TrackedUser): Map<String, Any?> = mapOf(
        "userId" to u.userId,
        "deviceId" to u.deviceId,
        "description" to u.description,
        "location" to point(u.location),
        "accuracy" to u.accuracy,
        "stopped" to u.stopped,
        "geofenceIds" to u.geofenceIds,
        "geofences" to u.geofences.map(::geofenceRefToMap),
        "place" to placeRefToMap(u.place),
        "country" to regionToMap(u.country),
        "state" to regionToMap(u.state),
        "metadata" to u.metadata,
        "recordedAt" to u.recordedAt,
        "lastSeenAt" to u.lastSeenAt,
        "updatedAt" to u.updatedAt,
        "trip" to u.trip?.let { jsonToMap(it.rawJson) },
        "fraud" to fraudToMap(u.fraud),
    )

    /** `user.fraud` as the API sends it to a publishable key: `passed` and `device` (the same shape iOS sends). */
    private fun fraudToMap(f: UserFraud?): Map<String, Any?>? = f?.let {
        mapOf("passed" to it.passed, "device" to deviceToMap(it.device))
    }

    private fun deviceToMap(d: DeviceAttestation?): Map<String, Any?>? = d?.let {
        mapOf(
            "platform" to it.platform,
            "verdict" to it.verdict.value,
            "attestedAt" to it.attestedAt,
            "expiresAt" to it.expiresAt,
        )
    }

    private fun locationUpdateToMap(u: LocationUpdate): Map<String, Any?> = mapOf(
        "location" to mapOf(
            "latitude" to u.location.latitude,
            "longitude" to u.location.longitude,
            "accuracy" to u.location.accuracy,
            "recordedAtMillis" to u.location.recordedAtMillis,
            "speed" to u.location.speed,
            "mocked" to u.location.mocked,
        ),
        "stopped" to u.stopped,
        "status" to u.status.name.lowercase(),
        "skipReason" to u.skipReason,
    )

    private fun elevationToMap(r: ElevationResult): Map<String, Any?> = mapOf(
        "units" to r.units.value,
        "elevations" to r.elevations.map {
            mapOf("latitude" to it.latitude, "longitude" to it.longitude, "elevation" to it.elevation)
        },
    )

    private fun elevationProfileToMap(p: ElevationProfile): Map<String, Any?> = mapOf(
        "units" to p.units.value,
        "length" to p.length,
        "minElevation" to p.minElevation,
        "maxElevation" to p.maxElevation,
        "ascent" to p.ascent,
        "descent" to p.descent,
        "elevations" to p.elevations.map {
            mapOf(
                "latitude" to it.latitude,
                "longitude" to it.longitude,
                "distance" to it.distance,
                "elevation" to it.elevation,
            )
        },
    )

    /** Check results come in the geofences' short form, without metadata. */
    private fun shortGeofenceToMap(g: GeofenceRef): Map<String, Any?> = geofenceRefToMap(g) - "metadata"

    private fun pointCheckToMap(r: PointCheckResult): Map<String, Any?> = mapOf(
        "id" to r.id,
        "latitude" to r.latitude,
        "longitude" to r.longitude,
        "inside" to r.inside,
        "geofences" to r.geofences.map(::shortGeofenceToMap),
    )

    private fun geofenceCheckToMap(r: GeofenceCheckResult): Map<String, Any?> = mapOf(
        "inside" to r.inside,
        "distance" to r.distance,
        "geofence" to r.geofence?.let(::shortGeofenceToMap),
    )

    private fun errorToMap(e: MapSocketError): Map<String, Any?> = mapOf(
        "status" to e.status,
        "code" to e.code,
        "message" to e.message,
        "retryAfter" to e.retryAfter,
    )

    public companion object {
        public const val METHOD_CHANNEL: String = "com.mapsocket/flutter"
        public const val EVENT_CHANNEL: String = "com.mapsocket/flutter/events"
        private const val PREFS = "mapsocket_flutter"
        private const val PREF_ASKED = "permissions_asked"

        private fun invalid(message: String): Nothing =
            throw MapSocketError(0, MapSocketError.INVALID_REQUEST, message)

        private fun MethodCall.requireString(key: String): String =
            argument<String>(key) ?: invalid("$key is required.")

        private fun MethodCall.requireDouble(key: String): Double =
            argument<Number>(key)?.toDouble() ?: invalid("$key is required.")

        @Suppress("UNCHECKED_CAST")
        private fun Any?.asStringMap(): Map<String, Any?> = (this as? Map<String, Any?>) ?: emptyMap()

        @Suppress("UNCHECKED_CAST")
        private fun Any?.asStringMapOrNull(): Map<String, Any?>? = this as? Map<String, Any?>

        /** API JSON (as the SDK keeps it in `rawJson`) to values the Flutter codec can send. */
        internal fun jsonToMap(json: String): Map<String, Any?> {
            @Suppress("UNCHECKED_CAST")
            return jsonToValue(JSONObject(json)) as Map<String, Any?>
        }

        private fun jsonToValue(value: Any?): Any? = when (value) {
            null, JSONObject.NULL -> null
            is JSONObject -> {
                val out = LinkedHashMap<String, Any?>()
                val keys = value.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    out[k] = jsonToValue(value.opt(k))
                }
                out
            }
            is JSONArray -> List(value.length()) { jsonToValue(value.opt(it)) }
            is Int, is Long, is Double, is String, is Boolean -> value
            is Number -> value.toDouble()
            else -> value.toString()
        }
    }
}
