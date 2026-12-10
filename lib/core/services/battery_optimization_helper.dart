import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Helper class to manage battery optimization on Android devices.
/// فئة مساعدة لإدارة تحسين البطارية على أجهزة الأندرويد.
///
/// This is critical for keeping background services alive to receive
/// incoming calls via FCM when the device is in Doze mode.
/// هذا ضروري للحفاظ على تشغيل الخدمات في الخلفية لتلقي المكالمات الواردة
/// عبر FCM عندما يكون الجهاز في وضع السكون (Doze mode).
class BatteryOptimizationHelper {
  // Private constructor to prevent instantiation
  BatteryOptimizationHelper._();

  static const String _lastPromptKey = 'battery_opt_last_prompt';

  /// Checks if battery optimization is disabled for the app.
  /// يتحقق مما إذا كان قد تم تعطيل تحسين البطارية للتطبيق.
  ///
  /// Returns `true` if the app is exempt from battery optimization, `false` otherwise.
  static Future<bool> isOptimizationDisabled() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    
    final status = await Permission.ignoreBatteryOptimizations.status;
    return status.isGranted;
  }

  /// Requests battery optimization exemption if needed.
  /// يطلب الاستثناء من تحسين البطارية إذا لزم الأمر.
  ///
  /// Shows an Arabic bottom sheet explaining the need for this permission
  /// to ensure incoming calls arrive reliably. Limits prompts to once every 7 days.
  /// يعرض نافذة منبثقة سفلية باللغة العربية تشرح الحاجة إلى هذا الإذن لضمان
  /// وصول المكالمات الواردة بشكل موثوق. يحد من المطالبات إلى مرة واحدة كل 7 أيام.
  static Future<void> requestIfNeeded(BuildContext context) async {
    if (kIsWeb || !Platform.isAndroid) {
      if (kDebugMode) {
        debugPrint('Battery optimization check skipped: Not Android platform.');
      }
      return;
    }

    final isExempt = await isOptimizationDisabled();
    if (isExempt) {
      if (kDebugMode) {
        debugPrint('App is already exempt from battery optimizations.');
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final lastPromptMillis = prefs.getInt(_lastPromptKey) ?? 0;
    final lastPromptDate = DateTime.fromMillisecondsSinceEpoch(lastPromptMillis);
    final now = DateTime.now();

    // Do not prompt if asked within the last 7 days
    if (now.difference(lastPromptDate).inDays < 7) {
      if (kDebugMode) {
        debugPrint('Battery optimization prompt skipped: Prompted within the last 7 days.');
      }
      return;
    }

    if (!context.mounted) return;

    // Show explanation BottomSheet
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.battery_alert,
                  size: 60,
                  color: Colors.blueAccent,
                ),
                const SizedBox(height: 16),
                const Text(
                  'إعدادات البطارية',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'لضمان استلام المكالمات والإشعارات الطبية المهمة في وقتها، يرجى السماح للتطبيق بالعمل في الخلفية وعدم تقييده بواسطة موفر البطارية.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                      },
                      child: const Text(
                        'لاحقاً',
                        style: TextStyle(color: Colors.grey, fontSize: 16),
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        
                        final status = await Permission.ignoreBatteryOptimizations.request();
                        
                        if (kDebugMode) {
                          debugPrint('Battery optimization permission status: $status');
                        }

                        if (!status.isGranted) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'يرجى تعطيل موفر البطارية للتطبيق من إعدادات النظام لضمان استقبال المكالمات',
                                  textAlign: TextAlign.right,
                                ),
                                backgroundColor: Colors.blueAccent,
                              ),
                            );
                          }
                          await openAppSettings();
                        }
                      },
                      child: const Text(
                        'السماح الآن',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    // Save prompt time
    await prefs.setInt(_lastPromptKey, now.millisecondsSinceEpoch);
  }
}
