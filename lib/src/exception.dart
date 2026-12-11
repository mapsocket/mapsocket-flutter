import 'package:flutter/services.dart';

/// The one error type the plugin throws and reports on [MapSocket.errors].
///
/// - [status] is the HTTP status, or `0` when the error happened on the device (no network, bad key, no
///   permission…).
/// - [code] is the API's error code (`invalid_request`, `plan_limit`, `rate_limited`, …) or one of the SDK's own
///   codes in [MapSocketErrorCode].
/// - [retryAfter] is the `Retry-After` value in seconds when the API sent one.
class MapSocketException implements Exception {
  const MapSocketException({
    required this.status,
    required this.code,
    required this.message,
    this.retryAfter,
  });

  final int status;
  final String code;
  final String message;

  /// Seconds to wait before retrying, from the API's `Retry-After` header.
  final double? retryAfter;

  /// Builds the exception from a map sent by the native side (`status`, `code`, `message`, `retryAfter`).
  factory MapSocketException.fromMap(Map<Object?, Object?> map) {
    final status = map['status'];
    final retryAfter = map['retryAfter'];
    return MapSocketException(
      status: status is num ? status.toInt() : 0,
      code: map['code'] as String? ?? MapSocketErrorCode.unknown,
      message: map['message'] as String? ?? '',
      retryAfter: retryAfter is num ? retryAfter.toDouble() : null,
    );
  }

  /// Maps a [PlatformException] from the method channel. The native side puts the full error in `details`.
  factory MapSocketException.fromPlatformException(PlatformException e) {
    final details = e.details;
    if (details is Map) {
      final merged = <Object?, Object?>{
        'code': e.code,
        'message': e.message,
        ...details,
      };
      return MapSocketException.fromMap(merged);
    }
    return MapSocketException(
      status: 0,
      code: e.code,
      message: e.message ?? e.code,
    );
  }

  /// Whether the native SDK would retry this error on its own: 429 `rate_limited`, 502/503/504 and network errors.
  bool get isRetryable {
    switch (status) {
      case 429:
        return code == MapSocketErrorCode.rateLimited;
      case 502:
      case 503:
      case 504:
        return true;
      case 0:
        return code == MapSocketErrorCode.networkError;
      default:
        return false;
    }
  }

  Map<String, Object?> toMap() => {
        'status': status,
        'code': code,
        'message': message,
        if (retryAfter != null) 'retryAfter': retryAfter,
      };

  @override
  bool operator ==(Object other) =>
      other is MapSocketException &&
      other.status == status &&
      other.code == code &&
      other.message == message &&
      other.retryAfter == retryAfter;

  @override
  int get hashCode => Object.hash(status, code, message, retryAfter);

  @override
  String toString() {
    final retry = retryAfter == null ? '' : ', retryAfter: $retryAfter';
    return 'MapSocketException(status: $status, code: $code, message: $message$retry)';
  }
}

/// Error codes. API codes come from the response body; the SDK's own codes always have `status == 0`.
abstract final class MapSocketErrorCode {
  // From the API.
  static const invalidRequest = 'invalid_request';
  static const invalidKey = 'invalid_key';
  static const planLimit = 'plan_limit';
  static const secretKeyRequired = 'secret_key_required';
  static const originNotAllowed = 'origin_not_allowed';
  static const notFound = 'not_found';
  static const rateLimited = 'rate_limited';
  static const monthlyQuotaExceeded = 'monthly_quota_exceeded';

  // From the SDK (status 0).
  static const networkError = 'network_error';
  static const invalidResponse = 'invalid_response';
  static const secretKeyNotAllowed = 'secret_key_not_allowed';
  static const notInitialized = 'not_initialized';
  static const missingUserId = 'missing_user_id';
  static const permissionDenied = 'permission_denied';
  static const locationUnavailable = 'location_unavailable';
  static const locationSkipped = 'location_skipped';
  static const cancelled = 'cancelled';
  static const unknown = 'unknown';
}
