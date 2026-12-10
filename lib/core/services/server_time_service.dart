import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

/// Server Time Service - خدمة الحصول على وقت خادم موثوق
///
/// This service fetches the trusted GMT/UTC time from a reliable server (via HTTP header)
/// to detect and compute the device's clock skew/offset. This offset is then cached and
/// applied to all subsequent time checks, preventing users from bypassing the advance
/// booking restriction by manipulating their device's system clock.
@lazySingleton
class ServerTimeService {
  ServerTimeService();

  /// Cached clock skew offset between the trusted server time and the device's local clock.
  Duration _clockSkewOffset = Duration.zero;

  /// Whether the clock skew offset has been successfully fetched.
  bool _isOffsetInitialized = false;

  /// Exposes the trusted current date and time.
  ///
  /// Applies the cached clock skew offset to the local device time.
  DateTime get now {
    return DateTime.now().add(_clockSkewOffset);
  }

  /// Exposes the trusted current date and time in UTC.
  DateTime get nowUtc {
    return DateTime.now().toUtc().add(_clockSkewOffset);
  }

  /// Initial offset fetch. Returns the offset duration.
  Future<Duration> initializeOffset() async {
    if (_isOffsetInitialized) return _clockSkewOffset;

    // على منصة الويب: المتصفح يمنع طلبات CORS HEAD لخوادم خارجية،
    // وساعة المتصفح متزامنة تلقائياً. نتجنب الطلب لمنع أخطاء CORS غير ملتقطة.
    if (kIsWeb) {
      _isOffsetInitialized = true;
      return _clockSkewOffset;
    }

    try {
      if (kDebugMode) {
        debugPrint('⏰ [ServerTimeService] Initializing server time offset...');
      }

      // We perform a lightweight HEAD request to firebase.google.com
      // The HTTP response includes a 'date' header indicating the exact UTC/GMT server time.
      final response = await http
          .head(Uri.parse('https://firebase.google.com'))
          .timeout(const Duration(seconds: 4));

      final dateHeader = response.headers['date'];
      if (dateHeader != null) {
        // HttpDate.parse parses HTTP Date format (RFC 1123)
        final serverTime = HttpDate.parse(dateHeader).toUtc();
        final localTime = DateTime.now().toUtc();
        
        _clockSkewOffset = serverTime.difference(localTime);
        _isOffsetInitialized = true;

        if (kDebugMode) {
          debugPrint('⏰ [ServerTimeService] Trusted Server Time (UTC): $serverTime');
          debugPrint('⏰ [ServerTimeService] Local Device Time (UTC): $localTime');
          debugPrint('⏰ [ServerTimeService] Clock Skew Offset: $_clockSkewOffset');
        }
      }
    } on Object catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [ServerTimeService] Failed to fetch server time offset: $e. Falling back to device clock.');
      }
    }

    return _clockSkewOffset;
  }

  /// Force refresh the clock skew offset (e.g. before validating booking).
  Future<void> refreshOffset() async {
    _isOffsetInitialized = false;
    await initializeOffset();
  }
}
