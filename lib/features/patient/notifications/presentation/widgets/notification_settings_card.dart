import 'dart:async';

import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/install_app_banner.dart'
    show showIosInstallInstructions;
import 'package:firebase_messaging/firebase_messaging.dart' as fcm;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

/// بطاقة إعدادات إشعارات/تثبيت الويب — تظهر أعلى شاشة الإشعارات على الويب فقط
class NotificationSettingsCard extends StatefulWidget {
  const NotificationSettingsCard({super.key});

  @override
  State<NotificationSettingsCard> createState() =>
      _NotificationSettingsCardState();
}

class _NotificationSettingsCardState extends State<NotificationSettingsCard> {
  fcm.AuthorizationStatus _status = fcm.AuthorizationStatus.notDetermined;
  bool _busy = false;
  bool _installable = false;
  bool _installed = false;
  bool _tokenMissing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    if (kIsWeb) {
      final service = PwaInstallService.instance..init();
      _installed = service.isInstalled;
      _installable = service.canInstall;
      service.stateStream.listen((_) {
        if (mounted) {
          setState(() {
            _installed = service.isInstalled;
            _installable = service.canInstall;
          });
        }
      });
    }
  }

  Future<void> _refresh() async {
    if (!kIsWeb) return; // build يُرجع shrink على غير الويب — لا قراءة Firestore بلا فائدة
    final fcmService = GetIt.I<FCMService>();
    final status = await fcmService.getWebNotificationStatus();
    final registered = status == fcm.AuthorizationStatus.authorized
        ? await fcmService.isWebTokenRegistered()
        : true;
    if (mounted) {
      setState(() {
        _status = status;
        // null (غير معروف) لا يُعد انقطاعاً — لا إنذار كاذب قبل استعادة الجلسة
        _tokenMissing = registered == false;
      });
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            granted
                ? 'تم تفعيل الإشعارات على هذا الجهاز ✅'
                : 'لم تُمنح الصلاحية — عدّلها من إعدادات المتصفح لهذا الموقع',
          ),
        ),
      );
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();

    var (icon, text, color) = switch (_status) {
      fcm.AuthorizationStatus.authorized => (
          Icons.check_circle,
          'الإشعارات مفعّلة على هذا الجهاز',
          Colors.green,
        ),
      fcm.AuthorizationStatus.denied => (
          Icons.block,
          'الإشعارات مرفوضة — عدّل الإذن من إعدادات المتصفح لهذا الموقع',
          Colors.red,
        ),
      _ => (
          Icons.notifications_off,
          'الإشعارات غير مفعّلة على هذا الجهاز',
          Colors.orange,
        ),
    };
    // تسجيل الجهاز انقطع (توكن ميت نُظِّف خادمياً) — الإشعارات صامتة رغم الصلاحية
    if (_status == fcm.AuthorizationStatus.authorized && _tokenMissing) {
      (icon, text, color) = (
        Icons.warning_amber_rounded,
        'تسجيل هذا الجهاز للإشعارات انقطع — أعد التفعيل لاستئنافها',
        Colors.orange,
      );
    }
    final showEnable = (_status != fcm.AuthorizationStatus.authorized &&
            _status != fcm.AuthorizationStatus.denied) ||
        (_status == fcm.AuthorizationStatus.authorized && _tokenMissing);

    return Card(
      margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الإعدادات', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 10),
                Expanded(child: Text(text)),
                if (showEnable)
                  FilledButton(
                    onPressed: _busy ? null : _enable,
                    child: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('تفعيل'),
                  ),
              ],
            ),
            if (_installable ||
                (!_installed && PwaInstallService.instance.isIos))
              const Divider(height: 24),
            if (_installable)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.install_mobile),
                title: const Text('تثبيت التطبيق على هذا الجهاز'),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    final ok = await PwaInstallService.instance.promptInstall();
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تعذر فتح نافذة التثبيت الآن'),
                        ),
                      );
                    }
                  },
                  child: const Text('تثبيت'),
                ),
              )
            else if (!_installed && PwaInstallService.instance.isIos)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.phone_iphone),
                title: const Text('تثبيت التطبيق على iPhone/iPad'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => showIosInstallInstructions(context),
              ),
          ],
        ),
      ),
    );
  }
}
