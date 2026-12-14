import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../core/l10n.dart';
import '../data/reports.dart';

class ExportService {
  static String _stamp() {
    final n = DateTime.now();
    String t(int v) => v.toString().padLeft(2, '0');
    return '${n.year}${t(n.month)}${t(n.day)}_${t(n.hour)}${t(n.minute)}';
  }

  static Future<File> _write(String name, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  static Future<void> _share(File f, String mime, String subject) async {
    await Share.shareXFiles([XFile(f.path, mimeType: mime)], subject: subject);
  }

  static String _csvCell(String s) {
    final needs = s.contains(',') || s.contains('"') || s.contains('\n');
    final e = s.replaceAll('"', '""');
    return needs ? '"$e"' : e;
  }

  static Future<void> shareBackup(Map<String, dynamic> json) async {
    final bytes = utf8.encode(const JsonEncoder.withIndent(' ').convert(json));
    final f = await _write('daftar_backup_${_stamp()}.json', bytes);
    await _share(f, 'application/json', L10n.tr('exp_backup_subject'));
  }

  static Future<void> shareCsv(ReportData r) async {
    final sb = StringBuffer();
    sb.writeln(_csvCell(r.title));
    sb.writeln(_csvCell(r.period));
    sb.writeln();
    for (final s in r.summary) {
      sb.writeln('${_csvCell(s[0])},${_csvCell(s[1])}');
    }
    sb.writeln();
    sb.writeln(r.headers.map(_csvCell).join(','));
    for (final row in r.rows) {
      sb.writeln(row.map(_csvCell).join(','));
    }
    // BOM ليظهر النص العربي صحيحاً في Excel
    final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(sb.toString())];
    final f = await _write('daftar_report_${_stamp()}.csv', bytes);
    await _share(f, 'text/csv', r.title);
  }

  static Future<void> sharePdf(ReportData r) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    final headStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10);
    const cellStyle = pw.TextStyle(fontSize: 9);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: L10n.isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        margin: const pw.EdgeInsets.all(28),
        maxPages: 500,
        build: (ctx) => [
          pw.Text(r.title, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF1B2F55))),
          pw.SizedBox(height: 4),
          pw.Text(r.period, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 14),
          if (r.summary.isNotEmpty)
            pw.TableHelper.fromTextArray(
              data: r.summary,
              cellStyle: const pw.TextStyle(fontSize: 10),
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              cellPadding: const pw.EdgeInsets.all(5),
              cellAlignment: pw.Alignment.centerRight,
            ),
          pw.SizedBox(height: 14),
          if (r.rows.isEmpty)
            pw.Text(L10n.tr('rep_empty'), style: const pw.TextStyle(fontSize: 11))
          else
            pw.TableHelper.fromTextArray(
              headers: [for (final h in r.headers) L10n.trv(h)],
              data: [for (final row in r.rows) [for (final c in row) L10n.trv(c)]],
              headerStyle: headStyle,
              cellStyle: cellStyle,
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF1B2F55)),
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              cellPadding: const pw.EdgeInsets.all(4),
              cellAlignment: pw.Alignment.centerRight,
              headerAlignment: pw.Alignment.centerRight,
            ),
        ],
      ),
    );
    final bytes = await doc.save();
    final f = await _write('daftar_report_${_stamp()}.pdf', bytes);
    await _share(f, 'application/pdf', r.title);
  }
}
