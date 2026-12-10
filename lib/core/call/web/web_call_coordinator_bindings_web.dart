import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// يستمع لرسائل postMessage القادمة من Service Worker (رنين/مسح أثناء
/// خلفية التبويب) ويمرر الشكل {kind:'call_event', data:{...}} كما هو.
void listenForWebCallSwMessages(
  void Function(Map<String, dynamic> message) onMessage,
) {
  final listener = (web.MessageEvent e) {
    final d = e.data.dartify();
    if (d is Map && d['kind'] == 'call_event') {
      onMessage(Map<String, dynamic>.from(d));
    }
  }.toJS;
  web.window.addEventListener('message', listener);
}

/// تنظيف معامل appointment من عنوان المتصفح حتى لا يتكرر استدعاؤه عند عمل Refresh.
void cleanUrlAppointmentParam() {
  try {
    final uri = Uri.base;
    if (uri.queryParameters.containsKey('appointment')) {
      final newParams = Map<String, String>.from(uri.queryParameters)
        ..remove('appointment');
      final newUri = uri.replace(
        queryParameters: newParams.isEmpty ? null : newParams,
      );
      web.window.history.replaceState(null, '', newUri.toString());
    }
  } on Object catch (_) {}
}
