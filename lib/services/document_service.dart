import 'dart:io';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart' as xml;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:pdf/pdf.dart' as pw_page;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';

/// خدمة مستندات حقيقية: تدعم استخراج النص من PDF وWord (docx) وملفات نصية،
/// بلا حدود مفتعلة على عدد الصفحات (مناسبة لمستندات تمتد لآلاف الصفحات).
class DocumentService {
  static Future<String> extractText(String path) async {
    final ext = path.split('.').last.toLowerCase();
    if (ext == 'txt') {
      return File(path).readAsString();
    } else if (ext == 'pdf') {
      return _extractFromPdf(path);
    } else if (ext == 'docx') {
      return _extractFromDocx(path);
    }
    throw Exception('صيغة الملف غير مدعومة حاليًا: .$ext');
  }

  static String _extractFromPdf(String path) {
    final bytes = File(path).readAsBytesSync();
    final doc = PdfDocument(inputBytes: bytes);
    final text = PdfTextExtractor(doc).extractText();
    doc.dispose();
    return text;
  }

  /// ملف docx هو أرشيف ZIP يحوي word/document.xml؛ نستخرج النص من عقد <w:t>.
  static String _extractFromDocx(String path) {
    final bytes = File(path).readAsBytesSync();
    final archive = ZipDecoder().decodeBytes(bytes);
    final docFile = archive.files.firstWhere(
      (f) => f.name == 'word/document.xml',
      orElse: () => throw Exception('ملف docx غير صالح أو تالف'),
    );
    final content = String.fromCharCodes(docFile.content as List<int>);
    final document = xml.XmlDocument.parse(content);
    final buffer = StringBuffer();
    for (final node in document.findAllElements('w:p')) {
      final texts = node.findAllElements('w:t').map((e) => e.innerText).join();
      buffer.writeln(texts);
    }
    return buffer.toString();
  }

  /// تصدير النص المترجم كملف txt داخل مجلد المستندات الخاص بالتطبيق.
  static Future<File> exportAsTxt(String content, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName.txt');
    return file.writeAsString(content);
  }

  /// تصدير النص المترجم كملف PDF منسّق، مع دعم كامل للنص العربي من اليمين لليسار.
  /// يحمّل خط عربي (Noto Naskh Arabic) عبر حزمة printing عند أول استخدام ويخزّنه مؤقتًا.
  static Future<File> exportAsPdf(String content, String fileName) async {
    final arabicFont = await PdfGoogleFonts.notoNaskhArabicRegular();
    final doc = pw.Document();
    const chunkSize = 2800; // لتفادي صفحة واحدة ضخمة جدًا
    final pages = <String>[];
    for (var i = 0; i < content.length; i += chunkSize) {
      pages.add(content.substring(i, (i + chunkSize).clamp(0, content.length)));
    }
    for (final pageText in pages) {
      doc.addPage(
        pw.Page(
          pageFormat: pw_page.PdfPageFormat.a4,
          build: (ctx) => pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Text(
              pageText,
              style: pw.TextStyle(font: arabicFont, fontSize: 13),
            ),
          ),
        ),
      );
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName.pdf');
    await file.writeAsBytes(await doc.save());
    return file;
  }
}
