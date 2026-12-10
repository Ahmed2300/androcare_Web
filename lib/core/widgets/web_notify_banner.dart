import 'dart:async';

import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:elajtech/core/widgets/enable_notifications_banner.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/install_app_banner.dart'
    show showIosInstallInstructions;
import 'package:firebase_messaging/firebase_messaging.dart' as fcm;
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بانر تفعيل إشعارات الويب — منطق مشترك (مريض/طبيب).
///
/// قاعدة الظهور (للاطلاع لا الإنذار الكاذب): يظهر عند `status != authorized`
/// أو `registered == false` (توكن ميت نُظِّف خادمياً — تشخيص 2026-09-26).
/// `registered == null` (غير معروف — كأثناء استعادة جلسة المصادقة) **لا يُظهر**
/// البانر. يُخفى نهائياً بإخفاء المستخدم عبر [dismissPrefsKey].
class WebNotifyBanner extends StatefulWidget {
  const WebNotifyBanner({
    super.key,
    this.dismissPrefsKey = 'pwa_notify_banner_dismissed',
    this.title,
    this.subtitle,
  });

  final String dismissPrefsKey;
  final String? title;
  final String? subtitle;

  @override
  State<WebNotifyBanner> createState() => _WebNotifyBannerState();
}

class _WebNotifyBannerState extends State<WebNotifyBanner> {
  bool _show = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVisibility());
  }

  Future<void> _loadVisibility() async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(widget.dismissPrefsKey) ?? false) return;
      final fcmService = GetIt.I<FCMService>();
      final status = await fcmService.getWebNotificationStatus();
      final registered = await fcmService.isWebTokenRegistered();
      // صيغة الاحتياج لا صيغة الصحة: null غير معروف لا يفعّل البانر
      final needsBanner = status != fcm.AuthorizationStatus.authorized ||
          registered == false;
      if (!mounted) return;
      setState(() => _show = needsBanner);
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('⚠️ WebNotifyBanner visibility check failed: $e');
    }
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    try {
      final fcmService = GetIt.I<FCMService>();
      final supported = await fcmService.isSupported();
      if (!supported) {
        if (!mounted) return;
        final pwa = PwaInstallService.instance..init();
        if (pwa.isIos && !pwa.isInstalled) {
          await showIosInstallInstructions(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'هذا المتصفح لا يدعم الإشعارات الفورية — استخدم Safari مع «إضافة إلى الشاشة الرئيسية» على آيفون',
              ),
            ),
          );
        }
        return;
      }

      final granted = await fcmService.enableWebNotifications();
      if (!mounted) return;
      if (granted) {
        setState(() => _show = false);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لم تُمنح صلاحية الإشعارات — يمكنك تفعيلها لاحقاً من شاشة الإشعارات أو إعدادات المتصفح',
            ),
          ),
        );
        setState(() => _show = false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(widget.dismissPrefsKey, true);
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || !_show) return const SizedBox.shrink();
    return EnableNotificationsBanner(
      onEnable: _enable,
      onDismiss: _dismiss,
      busy: _busy,
      title: widget.title,
      subtitle: widget.subtitle,
    );
  }
}
