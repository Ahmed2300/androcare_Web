const fs = require('fs');

const filePath = 'lib/core/call/call_status_utils.dart';
let content = fs.readFileSync(filePath, 'utf8');

const target = `bool isLiveIncomingCall({
  required String? status,
  required String? callStatus,
  required bool? callSessionActive,
  required dynamic rawCallStartedAt,
  required dynamic rawCallEndedAt,
  int maxAgeSeconds = 60,
}) {
  if (callSessionActive != true) return false;
  if (rawCallEndedAt != null) return false;
  if (isTerminalCallStatus(status) || isTerminalCallStatus(callStatus)) return false;
  if (status == 'completed' || status == 'cancelled' || status == 'declined' || status == 'missed') return false;
  if (callStatus == 'patient_answered' || callStatus == 'in_progress' || status == 'in_progress') return false;
  if (status != 'calling' && callStatus != 'calling' && callStatus != 'ringing') return false;

  final startedAt = parseCallTimestamp(rawCallStartedAt);
  if (startedAt == null) return false;
  final ageSeconds = DateTime.now().difference(startedAt).inSeconds;
  return ageSeconds >= 0 && ageSeconds <= maxAgeSeconds;
}`;

const replace = `bool isLiveIncomingCall({
  required String? status,
  required String? callStatus,
  required bool? callSessionActive,
  required dynamic rawCallStartedAt,
  required dynamic rawCallEndedAt,
  int maxAgeSeconds = 120,
}) {
  if (callSessionActive != true) return false;
  if (rawCallEndedAt != null) return false;
  if (isTerminalCallStatus(status) || isTerminalCallStatus(callStatus)) return false;
  if (status == 'completed' || status == 'cancelled' || status == 'declined' || status == 'missed') return false;
  if (callStatus == 'patient_answered' || callStatus == 'in_progress' || status == 'in_progress') return false;
  if (status != 'calling' && callStatus != 'calling' && callStatus != 'ringing') return false;

  final startedAt = parseCallTimestamp(rawCallStartedAt);
  // إذا كانت المكالمة نشطة وبدأت للتو لكن السيرفر لم يزامن التاريخ بعد، نعتبرها حية
  if (startedAt == null) return true;

  final ageSeconds = DateTime.now().difference(startedAt).inSeconds;
  // التسامح مع فارق التوقيت بين أجهزة العملاء وسيرفر جوجل حتى -30 ثانية
  return ageSeconds >= -30 && ageSeconds <= maxAgeSeconds;
}`;

const isCrlf = content.includes('\r\n');
const findStr = isCrlf ? target.replace(/\r?\n/g, '\r\n') : target.replace(/\r\n/g, '\n');
const replStr = isCrlf ? replace.replace(/\r?\n/g, '\r\n') : replace.replace(/\r\n/g, '\n');

if (!content.includes(findStr)) {
  console.error('Target not found in call_status_utils.dart');
  process.exit(1);
}

content = content.replace(findStr, replStr);
fs.writeFileSync(filePath, content, 'utf8');
console.log('Successfully patched call_status_utils.dart');
