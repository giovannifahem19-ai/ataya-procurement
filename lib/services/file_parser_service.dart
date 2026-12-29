import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/procurement_models.dart';

class FileParserService {
  static bool _looksLikeItemCode(String value) {
    final v = value.trim();
    if (v.isEmpty || v.length > 24) return false;
    // Alphanumeric with optional dashes/underscores (e.g. ITM-001, A102, 10045)
    return RegExp(r'^[A-Za-z0-9][A-Za-z0-9\-_/]{1,23}$').hasMatch(v) &&
        RegExp(r'\d').hasMatch(v);
  }

  /// Extracts RFQ items from an Excel (.xlsx / .xls) file
  static Future<List<RfqItem>> parseExcelFile(File file) async {
    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) return [];

    final sheet = excel.tables.values.first;
    final List<RfqItem> items = [];

    for (int r = 0; r < sheet.maxRows; r++) {
      final row = sheet.row(r);
      if (row.isEmpty) continue;

      final cells = row.map((c) => c?.value?.toString().trim() ?? '').toList();
      if (cells.every((c) => c.isEmpty)) continue;

      // Skip likely header rows
      final joined = cells.join(' ').toLowerCase();
      if (joined.contains('اسم الصنف') ||
          joined.contains('كود الصنف') ||
          (joined.contains('الصنف') && joined.contains('الكمية')) ||
          (joined.contains('item') && joined.contains('qty'))) {
        continue;
      }

      String itemCode = '';
      String name = '';
      String specs = '';
      String unit = 'قطعة';
      double qty = 1;

      int startCol = 0;
      if (cells.isNotEmpty &&
          int.tryParse(cells[0]) != null &&
          cells[0].length <= 3 &&
          cells.length > 1) {
        startCol = 1; // first column is row number
      }

      if (startCol < cells.length &&
          _looksLikeItemCode(cells[startCol]) &&
          startCol + 1 < cells.length &&
          cells[startCol + 1].isNotEmpty) {
        itemCode = cells[startCol];
        startCol++;
      }

      if (startCol < cells.length) name = cells[startCol];
      if (name.isEmpty) continue;

      if (startCol + 1 < cells.length) {
        final col1 = cells[startCol + 1];
        final num1 = double.tryParse(col1);
        if (num1 != null) {
          qty = num1;
        } else {
          specs = col1;
        }
      }
      if (startCol + 2 < cells.length) {
        final col2 = cells[startCol + 2];
        final num2 = double.tryParse(col2);
        if (num2 != null) {
          qty = num2;
        } else if (col2.isNotEmpty) {
          unit = col2;
        }
      }
      if (startCol + 3 < cells.length) {
        final num3 = double.tryParse(cells[startCol + 3]);
        if (num3 != null) qty = num3;
      }

      items.add(
        RfqItem(
          id: 'imp_${DateTime.now().millisecondsSinceEpoch}_$r',
          itemCode: itemCode,
          name: name,
          specs: specs,
          unit: unit,
          quantity: qty,
        ),
      );
    }

    return items;
  }

  /// Extracts RFQ items from a CSV file
  static Future<List<RfqItem>> parseCsvFile(File file) async {
    final lines = await file.readAsLines();
    final List<RfqItem> items = [];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(RegExp(r'[,;\t]')).map((e) => e.trim()).toList();
      if (parts.isEmpty || parts[0].isEmpty) continue;

      if (i == 0 &&
          (parts[0].contains('الصنف') ||
              parts[0].contains('كود') ||
              parts[0].toLowerCase().contains('item'))) {
        continue;
      }

      int idx = 0;
      String itemCode = '';
      if (_looksLikeItemCode(parts[0]) && parts.length > 1 && parts[1].isNotEmpty) {
        itemCode = parts[0];
        idx = 1;
      }

      final name = parts.length > idx ? parts[idx] : '';
      if (name.isEmpty) continue;
      final specs = parts.length > idx + 1 ? parts[idx + 1] : '';
      final unit =
          parts.length > idx + 2 && parts[idx + 2].isNotEmpty ? parts[idx + 2] : 'قطعة';
      final qty =
          parts.length > idx + 3 ? (double.tryParse(parts[idx + 3]) ?? 1) : 1.0;

      items.add(
        RfqItem(
          id: 'csv_${DateTime.now().millisecondsSinceEpoch}_$i',
          itemCode: itemCode,
          name: name,
          specs: specs,
          unit: unit,
          quantity: qty,
        ),
      );
    }
    return items;
  }

  /// Extracts RFQ items from a PDF file (supports Arabic & English text, and scanned PDFs via Gemini)
  static Future<List<RfqItem>> parsePdfFile(File pdfFile) async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = prefs.getString('gemini_api_key')?.trim() ?? '';
    if (apiKey.isNotEmpty) {
      final aiItems = await parseWithGemini(pdfFile, 'application/pdf', apiKey);
      if (aiItems.isNotEmpty) return aiItems;
    }

    final bytes = await pdfFile.readAsBytes();
    final document = PdfDocument(inputBytes: bytes);
    List<RfqItem> textItems = [];
    try {
      final extractor = PdfTextExtractor(document);
      final text = extractor.extractText();
      if (text.trim().isNotEmpty) {
        textItems = _parseTextLines(text.split(RegExp(r'\r?\n')), 'pdf');
      }
    } finally {
      document.dispose();
    }
    if (textItems.isNotEmpty) return textItems;

    // Scanned PDF fallback: rasterize pages to PNG and run offline Tesseract OCR
    final List<RfqItem> ocrItems = [];
    int pageIdx = 0;
    await for (final page in Printing.raster(bytes, dpi: 200)) {
      final pngBytes = await page.toPng();
      final tempFile = File(
        '${Directory.systemTemp.path}/pdf_page_${DateTime.now().millisecondsSinceEpoch}_${pageIdx++}.png',
      );
      await tempFile.writeAsBytes(pngBytes);
      try {
        final pageItems = await parseImageOcr(tempFile);
        ocrItems.addAll(pageItems);
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    }
    return ocrItems;
  }

  /// Extracts RFQ items from an image using Gemini Vision (if key set) or ML Kit OCR
  static Future<List<RfqItem>> parseImageOcr(File imageFile) async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = prefs.getString('gemini_api_key')?.trim() ?? '';
    if (apiKey.isNotEmpty) {
      final ext = imageFile.path.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      final aiItems = await parseWithGemini(imageFile, ext, apiKey);
      if (aiItems.isNotEmpty) return aiItems;
    }

    try {
      final tessText = await FlutterTesseractOcr.extractText(
        imageFile.path,
        language: 'ara+eng',
      );
      if (tessText.trim().isNotEmpty) {
        final tessItems =
            _parseTextLines(tessText.split(RegExp(r'\r?\n')), 'tess');
        if (tessItems.isNotEmpty) return tessItems;
      }
    } catch (_) {
      // Fall back to ML Kit if Tesseract fails
    }

    final inputImage = InputImage.fromFile(imageFile);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognizedText = await textRecognizer.processImage(inputImage);
      final lines = <String>[];
      for (final block in recognizedText.blocks) {
        for (final line in block.lines) {
          lines.add(line.text);
        }
      }
      return _parseTextLines(lines, 'ocr');
    } finally {
      await textRecognizer.close();
    }
  }

  /// Uses Gemini 2.5 Flash to extract Arabic + English items, item codes (Art. No.), and quantities
  static Future<List<RfqItem>> parseWithGemini(
    File file,
    String mimeType,
    String apiKey,
  ) async {
    final bytes = await file.readAsBytes();
    final base64Data = base64Encode(bytes);
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
    );

    const prompt =
        'Extract all purchase order / RFQ line items from this document or image. '
        'Return a JSON array of objects, each with: '
        '"itemCode" (string, e.g. Art. No. or item code, empty if none), '
        '"name" (string, full item description keeping both English and Arabic text), '
        '"unit" (string, e.g. قطعة or unit, default "قطعة"), '
        '"quantity" (number, default 1).';

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt},
              {
                'inline_data': {'mime_type': mimeType, 'data': base64Data},
              },
            ],
          },
        ],
        'generationConfig': {'responseMimeType': 'application/json'},
      }),
    );

    if (response.statusCode != 200) return [];
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final text = decoded['candidates']?[0]?['content']?['parts']?[0]?['text']
        as String?;
    if (text == null || text.trim().isEmpty) return [];

    final List<dynamic> list = jsonDecode(text) as List<dynamic>;
    final items = <RfqItem>[];
    for (int i = 0; i < list.length; i++) {
      final row = list[i] as Map<String, dynamic>;
      final name = (row['name'] ?? '').toString().trim();
      final code = (row['itemCode'] ?? '').toString().trim();
      if (name.isEmpty && code.isEmpty) continue;
      items.add(
        RfqItem(
          id: 'ai_${DateTime.now().millisecondsSinceEpoch}_$i',
          itemCode: code,
          name: name.isNotEmpty ? name : code,
          unit: (row['unit'] ?? 'قطعة').toString().trim().isNotEmpty
              ? row['unit'].toString().trim()
              : 'قطعة',
          quantity: (row['quantity'] is num)
              ? (row['quantity'] as num).toDouble()
              : (double.tryParse('${row['quantity']}') ?? 1),
        ),
      );
    }
    return items;
  }

  static List<RfqItem> _parseTextLines(List<String> rawLines, String prefix) {
    final List<RfqItem> items = [];
    int idx = 0;

    for (final raw in rawLines) {
      final text = raw.trim();
      if (text.length < 2) continue;

      final lower = text.toLowerCase();
      if (lower.contains('اسم الصنف') ||
          lower.contains('كود الصنف') ||
          lower.contains('رقم الصنف') ||
          (lower.contains('item') && lower.contains('code')) ||
          (lower.contains('description') && lower.contains('qty'))) {
        continue;
      }

      String itemCode = '';
      String working = text;

      // Detect item code like ITM-001, SKU_12, A-105, or 4+ digit code
      final codeMatch = RegExp(
        r'(?:^|\s)([A-Za-z]{1,6}[-_/]?\d{2,10}|\d{4,12})(?=\s|$)',
      ).firstMatch(working);
      if (codeMatch != null) {
        itemCode = codeMatch.group(1)!.trim();
        working = working.replaceFirst(codeMatch.group(0)!, ' ').trim();
      }

      // Extract quantity if present
      double qty = 1;
      final numMatch = RegExp(r'\b(\d+(?:\.\d+)?)\b').firstMatch(working);
      if (numMatch != null) {
        final parsed = double.tryParse(numMatch.group(1)!);
        if (parsed != null && parsed > 0 && parsed < 100000) {
          qty = parsed;
          working = working.replaceFirst(numMatch.group(0)!, ' ').trim();
        }
      }

      final cleanName = working.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleanName.isEmpty && itemCode.isEmpty) continue;

      items.add(
        RfqItem(
          id: '${prefix}_${DateTime.now().millisecondsSinceEpoch}_${idx++}',
          itemCode: itemCode,
          name: cleanName.isNotEmpty ? cleanName : itemCode,
          unit: 'قطعة',
          quantity: qty,
        ),
      );
    }
    return items;
  }
}
