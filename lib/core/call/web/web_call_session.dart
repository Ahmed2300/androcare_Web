import 'package:elajtech/core/call/call_status_utils.dart';
import 'package:elajtech/core/call/web/web_call_engine.dart';

enum WebCallPhase { idle, ringing, connecting, joined, reconnecting, ended }

/// آلة حالة مكالمة الويب — منطق نقي بلا Flutter/Firebase:
/// تُطعم أحداث المحرك وتحديثات مستند الموعد وتُخرج الطور مع عزل القنوات.
class WebCallSession {
  WebCallSession({this.expectedChannelName});

  String? expectedChannelName;
  WebCallPhase _phase = WebCallPhase.idle;
  String? _endReason;
  String? _endedBy;

  WebCallPhase get phase => _phase;
  String? get endReason => _endReason;
  String? get endedBy => _endedBy;

  void setExplicitEnd({required String endedBy, required String endReason}) {
    _endedBy = endedBy;
    _endReason = endReason;
    _phase = WebCallPhase.ended;
  }

  void onEngineEvent(WebCallEngineEvent e) {
    switch (e.type) {
      case WebCallEngineEventType.joined:
        if (_phase == WebCallPhase.idle) _phase = WebCallPhase.connecting;
      case WebCallEngineEventType.connectionStateChanged:
        final state = e.connectionState;
        if (_phase == WebCallPhase.ended) return;
        if (state == 'CONNECTED') {
          _phase = WebCallPhase.joined;
        } else if (state == 'DISCONNECTED') {
          _phase = WebCallPhase.reconnecting;
        }
      case WebCallEngineEventType.remoteUserPublished:
        if (_phase != WebCallPhase.ended) {
          _phase = WebCallPhase.joined;
        }
      case WebCallEngineEventType.remoteUserLeft:
      case WebCallEngineEventType.tokenPrivilegeWillExpire:
      case WebCallEngineEventType.error:
        break;
    }
  }

  /// كل تحديث مستند موعد يمر من هنا مع تطبيق عزل القنوات والتحقق الزمني.
  void onAppointmentData(Map<String, dynamic>? data) {
    if (data == null || _phase == WebCallPhase.ended) return;

    // 1. عزل القنوات: إذا تم تحديد expectedChannelName، فإن أي مستند لا يحتوي على اسم القناة
    // أو يحتوي على اسم قناة مختلف هو لقطة كاش قديمة تسبق إنشاء المكالمة ويجب تجاهلها تماماً.
    final channelName = data['agoraChannelName'] as String? ?? data['channelName'] as String?;
    if (expectedChannelName != null && channelName != expectedChannelName) {
      return;
    }

    final docEndReason = data['callEndReason'] as String?;
    final docEndedBy = data['callEndedBy'] as String?;
    if (docEndReason != null && docEndReason.isNotEmpty) {
      _endReason = docEndReason;
      _endedBy = docEndedBy;
    }

    final callStatus = data['callStatus'] as String?;
    final status = data['status'] as String?;
    final callSessionActive = data['callSessionActive'] as bool?;
    final rawStarted = data['callStartedAt'];
    final rawEnded = data['callEndedAt'];

    final startedAt = parseCallTimestamp(rawStarted);
    final endedAt = parseCallTimestamp(rawEnded);

    // التحقق النسبي: هل تم إعادة بدء المكالمة بعد إنهائها؟
    // إذا كان البدء موجوداً والانتهاء غير موجود أو البدء أحدث من الانتهاء، فهذا بدء حديث
    final isNewerStartThanEnd = startedAt != null && (endedAt == null || startedAt.isAfter(endedAt));

    // 2. إذا كانت المكالمة الحالية calling أو in_progress، نتجاهل أي حالة قديمة
    if (callStatus == 'calling') {
      if (_phase == WebCallPhase.idle) {
        _phase = WebCallPhase.connecting;
      }
      return;
    }
    if (callStatus == 'in_progress') {
      if (_phase != WebCallPhase.ended) {
        _phase = WebCallPhase.joined;
      }
      return;
    }

    // 3. حالات الرفض والإلغاء والفوات الصريحة الحالية تنهي المكالمة
    if (callStatus == 'declined' || (!isNewerStartThanEnd && status == 'declined')) {
      _endReason = 'declined';
      _phase = WebCallPhase.ended;
      return;
    }
    if (callStatus == 'cancelled' || (!isNewerStartThanEnd && status == 'cancelled')) {
      _endReason = 'cancelled';
      _phase = WebCallPhase.ended;
      return;
    }
    if (callStatus == 'missed' || (!isNewerStartThanEnd && status == 'missed')) {
      _endReason = 'missed';
      _phase = WebCallPhase.ended;
      return;
    }

    // 4. انتهاء المكالمة
    if (isTerminalCallStatus(callStatus)) {
      if (!isNewerStartThanEnd) {
        _endReason = callStatus;
        _phase = WebCallPhase.ended;
        return;
      }
    }

    if (isTerminalCallStatus(status) || status == 'completed') {
      if (!isNewerStartThanEnd && callSessionActive != true) {
        _endReason = status;
        _phase = WebCallPhase.ended;
        return;
      }
    }

    // الطبيب ألغى المكالمة فاسترجعت الحالة إلى 'scheduled' مع إغلاق الجلسة
    // أو انتهت المكالمة بانتهاء مؤكد بعد البدء
    if (callSessionActive == false && (status == 'scheduled' || (endedAt != null && !isNewerStartThanEnd))) {
      _endReason = endedAt != null ? 'ended' : 'cancelled';
      _phase = WebCallPhase.ended;
      return;
    }
  }
}
