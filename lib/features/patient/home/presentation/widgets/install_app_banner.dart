import 'package:elajtech/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// حوار تعليمات «أضف إلى الشاشة الرئيسية» — iOS لا يدعم beforeinstallprompt
Future<void> showIosInstallInstructions(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('تثبيت AndroCare360 على iOS'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _step(context, '1', 'افتح موقع AndroCare360 في Safari'),
          _step(context, '2', 'اضغط زر المشاركة (المربع مع السهم لأعلى)'),
          _step(context, '3', 'اختر «إضافة إلى الشاشة الرئيسية»'),
          _step(context, '4', 'اضغط «إضافة» — سيظهر التطبيق كأيقونة على جهازك'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('فهمت'),
        ),
      ],
    ),
  );
}

Widget _step(BuildContext context, String number, String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: AppColors.primary,
          child: Text(
            number,
            style: const TextStyle(fontSize: 12, color: Colors.white),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}

/// بانر «ثبّت التطبيق» — يظهر فقط لمن يمكن تثبيت الـ PWA ولم يثبتها ولم يرفض البانر
class InstallAppBanner extends StatelessWidget {
  const InstallAppBanner({
    required this.onInstall,
    required this.onDismiss,
    super.key,
    this.isIos = false,
  });

  final VoidCallback onInstall;
  final VoidCallback onDismiss;
  final bool isIos;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.install_mobile, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'ثبّت AndroCare360 على جهازك لوصول أسرع وتجربة أفضل',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 20),
              tooltip: 'إخفاء',
              onPressed: onDismiss,
            ),
            FilledButton.tonal(
              onPressed: onInstall,
              child: Text(isIos ? 'كيف؟' : 'تثبيت'),
            ),
          ],
        ),
      ),
    );
  }
}
