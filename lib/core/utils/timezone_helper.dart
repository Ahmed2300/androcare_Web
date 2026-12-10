import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// أداة إدارة المناطق الزمنية الديناميكية للمواعيد
/// Dynamic Multi-Timezone Utility for Appointments.
///
/// Converts doctor working hours (interpreted in the doctor's IANA timezone)
/// into authoritative UTC instants and local wall-clock times for any patient
/// or doctor worldwide.
///
/// **Example:**
/// ```dart
/// TimeZoneHelper.ensureInitialized();
/// final tzName = TimeZoneHelper.resolveUserTimezone(
///   timezone: doctor.timezone,
///   phoneNumber: doctor.phoneNumber,
/// );
/// ```
class TimeZoneHelper {
  TimeZoneHelper._();

  static bool _initialized = false;

  static const String defaultTimezone = 'Asia/Riyadh';

  static const Map<int, String> _arabicWeekDays = {
    DateTime.sunday: 'الأحد',
    DateTime.monday: 'الاثنين',
    DateTime.tuesday: 'الثلاثاء',
    DateTime.wednesday: 'الأربعاء',
    DateTime.thursday: 'الخميس',
    DateTime.friday: 'الجمعة',
    DateTime.saturday: 'السبت',
  };

  /// تهيئة قاعدة بيانات المناطق الزمنية مرة واحدة.
  /// Initializes the timezone database idempotently.
  static void ensureInitialized() {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _initialized = true;
  }

  /// التحقق من صحة اسم المنطقة الزمنية في قاعدة بيانات IANA.
  /// Returns true if [timezone] is a valid IANA timezone name.
  static bool isValidTimezone(String? timezone) {
    if (timezone == null || timezone.trim().isEmpty) return false;
    ensureInitialized();
    return tz.timeZoneDatabase.locations.containsKey(timezone.trim());
  }

  /// استنتاج المنطقة الزمنية للمستخدم:
  /// 1. المنطقة الصريحة [timezone] إن كانت صالحة
  /// 2. الاستنتاج من مقدمة رقم الهاتف (+20 ← Africa/Cairo، +966 ← Asia/Riyadh)
  /// 3. القيمة الافتراضية Asia/Riyadh
  static String resolveUserTimezone({
    String? timezone,
    String? phoneNumber,
  }) {
    ensureInitialized();
    final trimmedTz = timezone?.trim();
    if (trimmedTz != null && isValidTimezone(trimmedTz)) {
      return trimmedTz;
    }

    final cleanPhone = (phoneNumber ?? '').replaceAll(RegExp(r'\s+'), '');
    if (cleanPhone.startsWith('+20') ||
        cleanPhone.startsWith('0020') ||
        (cleanPhone.startsWith('01') && cleanPhone.length == 11)) {
      return 'Africa/Cairo';
    }
    if (cleanPhone.startsWith('+966') ||
        cleanPhone.startsWith('00966') ||
        (cleanPhone.startsWith('05') && cleanPhone.length == 10)) {
      return 'Asia/Riyadh';
    }
    if (cleanPhone.startsWith('+971') || cleanPhone.startsWith('00971')) {
      return 'Asia/Dubai';
    }
    if (cleanPhone.startsWith('+965') || cleanPhone.startsWith('00965')) {
      return 'Asia/Kuwait';
    }
    if (cleanPhone.startsWith('+974') || cleanPhone.startsWith('00974')) {
      return 'Asia/Qatar';
    }
    if (cleanPhone.startsWith('+973') || cleanPhone.startsWith('00973')) {
      return 'Asia/Bahrain';
    }
    if (cleanPhone.startsWith('+968') || cleanPhone.startsWith('00968')) {
      return 'Asia/Muscat';
    }
    if (cleanPhone.startsWith('+962') || cleanPhone.startsWith('00962')) {
      return 'Asia/Amman';
    }

    return defaultTimezone;
  }

  /// إرجاع كائن [tz.Location] للمستخدم مع ضمان عدم رمي استثناء.
  static tz.Location getLocationForUser({
    String? timezone,
    String? phoneNumber,
  }) {
    ensureInitialized();
    final name = resolveUserTimezone(
      timezone: timezone,
      phoneNumber: phoneNumber,
    );
    return tz.getLocation(name);
  }

  /// اكتشاف المنطقة الزمنية التقريبية لجهاز المستخدم الحالي بصيغة IANA.
  /// Detects the current device's IANA timezone name (works on Mobile & Web).
  static String detectDeviceTimezoneName() {
    ensureInitialized();
    final now = DateTime.now();
    final rawName = now.timeZoneName.trim();
    if (isValidTimezone(rawName)) {
      return rawName;
    }

    final offsetMinutes = now.timeZoneOffset.inMinutes;
    final lowerName = rawName.toLowerCase();

    if (offsetMinutes == 120) return 'Africa/Cairo';
    if (offsetMinutes == 180) {
      if (lowerName.contains('egypt') ||
          lowerName.contains('cairo') ||
          lowerName == 'eest') {
        return 'Africa/Cairo';
      }
      return 'Asia/Riyadh';
    }
    if (offsetMinutes == 240) return 'Asia/Dubai';
    if (offsetMinutes == 0) return 'Europe/London';
    if (offsetMinutes == 60) return 'Europe/Berlin';
    if (offsetMinutes == -300) return 'America/New_York';
    if (offsetMinutes == -360) return 'America/Chicago';
    if (offsetMinutes == -480) return 'America/Los_Angeles';

    final offsetMs = now.timeZoneOffset.inMilliseconds;
    for (final entry in tz.timeZoneDatabase.locations.entries) {
      if (entry.value.currentTimeZone.offset == offsetMs) {
        return entry.key;
      }
    }

    return defaultTimezone;
  }

  /// تنسيق الوقت بصيغة عربية (مثال: `03:30 م` أو `09:00 ص`).
  static String formatArabicTimeSlot(DateTime dt) {
    final hourVal = dt.hour;
    final minuteVal = dt.minute.toString().padLeft(2, '0');
    final period = hourVal >= 12 ? 'م' : 'ص';
    final hour12 = hourVal > 12
        ? hourVal - 12
        : (hourVal == 0 ? 12 : hourVal);
    final hourStr = hour12.toString().padLeft(2, '0');
    return '$hourStr:$minuteVal $period';
  }

  /// توليد الفترات الزمنية المتاحة لجدول الطبيب محولة إلى المنطقة الزمنية [targetTimezone].
  ///
  /// Converts [workingHours] (defined in [doctorTimezone]) into UTC instants
  /// and filters those whose local representation in [targetTimezone] falls on
  /// [targetDate].
  static List<({DateTime utcInstant, DateTime targetTime, String label})>
      generateSlotsForDoctorInTargetZone({
    required DateTime targetDate,
    required Map<String, List<String>>? workingHours,
    required String doctorTimezone,
    String? targetTimezone,
    int slotDurationMinutes = 30,
  }) {
    ensureInitialized();
    if (workingHours == null || workingHours.isEmpty) return const [];

    final doctorLoc = getLocationForUser(timezone: doctorTimezone);
    final targetLoc = targetTimezone != null && isValidTimezone(targetTimezone)
        ? tz.getLocation(targetTimezone)
        : null;

    final results =
        <({DateTime utcInstant, DateTime targetTime, String label})>[];
    final seenUtcMs = <int>{};

    // Check previous, current, and next calendar day in doctor's timezone
    // to catch cross-midnight shifts accurately.
    for (final dayOffset in const [-1, 0, 1]) {
      final docDay = DateTime(targetDate.year, targetDate.month, targetDate.day)
          .add(Duration(days: dayOffset));
      final dayName = _arabicWeekDays[docDay.weekday];
      final hours = workingHours[dayName];
      if (hours == null || hours.length < 2) continue;

      final startParsed = _parseHourMinute(hours[0]);
      final endParsed = _parseHourMinute(hours[1]);
      if (startParsed == null || endParsed == null) continue;

      var currentDoc = tz.TZDateTime(
        doctorLoc,
        docDay.year,
        docDay.month,
        docDay.day,
        startParsed.$1,
        startParsed.$2,
      );
      var endDoc = tz.TZDateTime(
        doctorLoc,
        docDay.year,
        docDay.month,
        docDay.day,
        endParsed.$1,
        endParsed.$2,
      );

      if (!endDoc.isAfter(currentDoc)) {
        // Handle overnight shifts (e.g. 22:00 to 02:00)
        endDoc = endDoc.add(const Duration(days: 1));
      }

      while (currentDoc.isBefore(endDoc)) {
        final utcRaw = currentDoc.toUtc();
        final utcInstant = DateTime.utc(
          utcRaw.year,
          utcRaw.month,
          utcRaw.day,
          utcRaw.hour,
          utcRaw.minute,
        );
        final targetTime = targetLoc != null
            ? tz.TZDateTime.from(utcInstant, targetLoc)
            : utcInstant.toLocal();

        if (targetTime.year == targetDate.year &&
            targetTime.month == targetDate.month &&
            targetTime.day == targetDate.day) {
          final ms = utcInstant.millisecondsSinceEpoch;
          if (seenUtcMs.add(ms)) {
            results.add(
              (
                utcInstant: utcInstant,
                targetTime: targetTime,
                label: formatArabicTimeSlot(targetTime),
              ),
            );
          }
        }

        currentDoc = currentDoc.add(Duration(minutes: slotDurationMinutes));
      }
    }

    results.sort((a, b) => a.utcInstant.compareTo(b.utcInstant));
    return results;
  }

  /// توليد الفترات الزمنية بتوقيت جهاز المستخدم المحلي (موبايل أو ويب).
  /// Generates slots converted from [doctorTimezone] to the local device timezone.
  static List<({DateTime utcInstant, DateTime patientLocalTime, String label})>
      generateLocalSlotsForDoctorDay({
    required DateTime patientSelectedDate,
    required Map<String, List<String>>? workingHours,
    required String doctorTimezone,
    int slotDurationMinutes = 30,
  }) {
    final slots = generateSlotsForDoctorInTargetZone(
      targetDate: patientSelectedDate,
      workingHours: workingHours,
      doctorTimezone: doctorTimezone,
      slotDurationMinutes: slotDurationMinutes,
    );
    return slots
        .map(
          (s) => (
            utcInstant: s.utcInstant,
            patientLocalTime: s.targetTime,
            label: s.label,
          ),
        )
        .toList();
  }

  /// تنسيق مواعيد عمل الطبيب بصيغة عربية (12 ساعة) محولة إلى توقيت المشاهد المحلي.
  /// Formats doctor [workingHours] from [doctorTimezone] into localized 12-hour
  /// Arabic ranges (e.g. `من 12:00 ص إلى 10:55 م`) in [targetTimezone] or device local time.
  static Map<String, String> formatWorkingHoursForViewer({
    required Map<String, List<String>>? workingHours,
    required String doctorTimezone,
    String? targetTimezone,
    DateTime? referenceDate,
  }) {
    ensureInitialized();
    if (workingHours == null || workingHours.isEmpty) return const {};

    final doctorLoc = getLocationForUser(timezone: doctorTimezone);
    final targetLoc = targetTimezone != null && isValidTimezone(targetTimezone)
        ? tz.getLocation(targetTimezone)
        : null;
    final refDay = referenceDate ?? DateTime.now();

    final formatted = <String, String>{};
    for (final entry in workingHours.entries) {
      final hours = entry.value;
      if (hours.length < 2) {
        formatted[entry.key] = hours.join('، ');
        continue;
      }
      final startParsed = _parseHourMinute(hours[0]);
      final endParsed = _parseHourMinute(hours[1]);
      if (startParsed == null || endParsed == null) {
        formatted[entry.key] = hours.join('، ');
        continue;
      }

      final startDoc = tz.TZDateTime(
        doctorLoc,
        refDay.year,
        refDay.month,
        refDay.day,
        startParsed.$1,
        startParsed.$2,
      );
      final endDoc = tz.TZDateTime(
        doctorLoc,
        refDay.year,
        refDay.month,
        refDay.day,
        endParsed.$1,
        endParsed.$2,
      );

      final startView = targetLoc != null
          ? tz.TZDateTime.from(startDoc.toUtc(), targetLoc)
          : startDoc.toUtc().toLocal();
      final endView = targetLoc != null
          ? tz.TZDateTime.from(endDoc.toUtc(), targetLoc)
          : endDoc.toUtc().toLocal();

      formatted[entry.key] =
          'من ${formatArabicTimeSlot(startView)} إلى ${formatArabicTimeSlot(endView)}';
    }
    return formatted;
  }

  static (int, int)? _parseHourMinute(String raw) {
    final clean = raw.trim();
    final parts = clean.split(RegExp(r'\s+'));
    final clockParts = parts[0].split(':');
    if (clockParts.length < 2) return null;

    var hour = int.tryParse(clockParts[0]);
    final minute = int.tryParse(clockParts[1]);
    if (hour == null || minute == null) return null;

    if (parts.length > 1) {
      final period = parts[1].trim().toLowerCase();
      if ((period == 'م' || period == 'pm') && hour != 12) {
        hour += 12;
      } else if ((period == 'ص' || period == 'am') && hour == 12) {
        hour = 0;
      }
    }
    return (hour, minute);
  }
}
