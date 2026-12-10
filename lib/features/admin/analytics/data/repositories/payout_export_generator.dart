import 'package:elajtech/features/admin/analytics/domain/entities/payout_report.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

/// مولّد ملفات تقارير المستحقات (PDF و Excel) المُحمَّل بشكل مؤجّل.
///
/// Deferred helper for generating and sharing monthly doctor payout PDF and
/// Excel files so heavy libraries (`pdf`, `printing`, `syncfusion_flutter_xlsio`)
/// stay out of the initial web bundle (`main.dart.js`).
///
/// Usage example:
/// ```dart
/// await export_gen.loadLibrary();
/// final pdfBytes = await export_gen.generatePayoutPdfBytes(report);
/// ```
Future<Uint8List> generatePayoutPdfBytes(PayoutReport report) async {
  final currencyFmt = NumberFormat.currency(
    locale: 'ar',
    symbol: 'ر.س ',
    decimalDigits: 2,
  );
  final arabicFont = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'),
  );
  final arabicBoldFont = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'),
  );

  final pdf = pw.Document()
    ..addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(
          base: arabicFont,
          bold: arabicBoldFont,
        ),
        build: (context) => [
          _buildPdfHeader(),
          pw.SizedBox(height: 16),
          _buildPdfDoctorInfo(report),
          pw.SizedBox(height: 16),
          _buildPdfTable(report, currencyFmt),
          pw.SizedBox(height: 16),
          _buildPdfFooter(report, currencyFmt),
        ],
      ),
    );

  return pdf.save();
}

/// مشاركة ملف PDF عبر واجهة الطباعة/المشاركة في المنصة.
///
/// Shares generated PDF [bytes] under [fileName] via `printing`, ignoring
/// unsupported platform errors silently in debug mode.
Future<void> sharePayoutPdfBytes({
  required Uint8List bytes,
  required String fileName,
}) async {
  try {
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  } on Object catch (e) {
    if (kDebugMode) {
      debugPrint('[PayoutExport] PDF share skipped: $e');
    }
  }
}

/// إنشاء ملف Excel (.xlsx) لتقرير المستحقات الشهري وإرجاع البايتات.
///
/// Builds an Excel workbook containing all [report] entries and totals and
/// returns the serialized `.xlsx` bytes.
List<int> generatePayoutExcelBytes(PayoutReport report) {
  final workbook = xlsio.Workbook();
  final sheet = workbook.worksheets[0]..name = 'تقرير المستحقات';

  const headers = [
    'التاريخ',
    'المريض',
    'الحالة',
    'الرسوم',
    'العمولة',
    'المبلغ الصافي',
  ];
  for (var i = 0; i < headers.length; i++) {
    sheet.getRangeByIndex(1, i + 1).setText(headers[i]);
    sheet.getRangeByIndex(1, i + 1).cellStyle.bold = true;
  }

  for (var i = 0; i < report.entries.length; i++) {
    final entry = report.entries[i];
    final row = i + 2;
    sheet
        .getRangeByIndex(row, 1)
        .setText(DateFormat('yyyy-MM-dd').format(entry.appointmentDate));
    sheet.getRangeByIndex(row, 2).setText(entry.patientName);
    sheet.getRangeByIndex(row, 3).setText(entry.status);
    sheet.getRangeByIndex(row, 4).setNumber(entry.fee);
    sheet.getRangeByIndex(row, 5).setNumber(entry.commission);
    sheet.getRangeByIndex(row, 6).setNumber(entry.netAmount);
  }

  final summaryRow = report.entries.length + 3;
  sheet.getRangeByIndex(summaryRow, 1).setText('الإجمالي');
  sheet.getRangeByIndex(summaryRow, 1).cellStyle.bold = true;
  sheet.getRangeByIndex(summaryRow, 4).setNumber(report.totalRevenue);
  sheet.getRangeByIndex(summaryRow, 5).setNumber(report.totalCommission);
  sheet.getRangeByIndex(summaryRow, 6).setNumber(report.totalNetPayout);

  final bytes = workbook.saveAsStream();
  workbook.dispose();
  return bytes;
}

pw.Widget _buildPdfHeader() => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
  children: [
    pw.Text(
      'تقرير المستحقات الشهري',
      style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
      textDirection: pw.TextDirection.rtl,
    ),
    pw.Text(
      'AndroCare360',
      style: const pw.TextStyle(fontSize: 14),
    ),
  ],
);

pw.Widget _buildPdfDoctorInfo(PayoutReport report) => pw.Container(
  padding: const pw.EdgeInsets.all(8),
  decoration: pw.BoxDecoration(
    border: pw.Border.all(color: PdfColors.grey400),
    borderRadius: pw.BorderRadius.circular(4),
  ),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.end,
    children: [
      pw.Text(
        'الطبيب: ${report.doctorName}',
        textDirection: pw.TextDirection.rtl,
      ),
      pw.Text(
        'التخصص: ${report.specialty}',
        textDirection: pw.TextDirection.rtl,
      ),
      pw.Text(
        'الفترة: ${DateFormat('yyyy-MM-dd').format(report.period.start)} – ${DateFormat('yyyy-MM-dd').format(report.period.end)}',
        textDirection: pw.TextDirection.rtl,
      ),
    ],
  ),
);

pw.Widget _buildPdfTable(PayoutReport report, NumberFormat currencyFmt) {
  const headers = [
    'المبلغ الصافي',
    'العمولة',
    'الرسوم',
    'الحالة',
    'المريض',
    'التاريخ',
  ];
  final rows = report.entries
      .map(
        (e) => [
          currencyFmt.format(e.netAmount),
          currencyFmt.format(e.commission),
          currencyFmt.format(e.fee),
          e.status,
          e.patientName,
          DateFormat('yyyy-MM-dd').format(e.appointmentDate),
        ],
      )
      .toList();

  return pw.TableHelper.fromTextArray(
    headers: headers,
    data: rows,
    headerStyle: pw.TextStyle(
      fontWeight: pw.FontWeight.bold,
      fontSize: 10,
    ),
    cellStyle: const pw.TextStyle(fontSize: 9),
    cellAlignment: pw.Alignment.center,
  );
}

pw.Widget _buildPdfFooter(PayoutReport report, NumberFormat currencyFmt) =>
    pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            'إجمالي الإيرادات: ${currencyFmt.format(report.totalRevenue)}',
            textDirection: pw.TextDirection.rtl,
          ),
          pw.Text(
            'إجمالي العمولات: ${currencyFmt.format(report.totalCommission)}',
            textDirection: pw.TextDirection.rtl,
          ),
          pw.Text(
            'إجمالي المستحق الصافي: ${currencyFmt.format(report.totalNetPayout)}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            textDirection: pw.TextDirection.rtl,
          ),
        ],
      ),
    );
