import 'dart:io';
import 'package:excel/excel.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../models/procurement_models.dart';

class FileParserService {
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
          joined.contains('الصنف') && joined.contains('الكمية') ||
          joined.contains('item') && joined.contains('qty')) {
        continue;
      }

      // Try to detect columns: [index?, name, specs?, unit?, qty?]
      String name = '';
      String specs = '';
      String unit = 'قطعة';
      double qty = 1;

      int startCol = 0;
      if (cells.isNotEmpty && int.tryParse(cells[0]) != null && cells.length > 1) {
        startCol = 1; // first column is row number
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
          (parts[0].contains('الصنف') || parts[0].toLowerCase().contains('item'))) {
        continue;
      }

      final name = parts[0];
      final specs = parts.length > 1 ? parts[1] : '';
      final unit = parts.length > 2 && parts[2].isNotEmpty ? parts[2] : 'قطعة';
      final qty = parts.length > 3 ? (double.tryParse(parts[3]) ?? 1) : 1.0;

      items.add(
        RfqItem(
          id: 'csv_${DateTime.now().millisecondsSinceEpoch}_$i',
          name: name,
          specs: specs,
          unit: unit,
          quantity: qty,
        ),
      );
    }
    return items;
  }

  /// Extracts RFQ items from an image using on-device ML Kit OCR
  static Future<List<RfqItem>> parseImageOcr(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognizedText = await textRecognizer.processImage(inputImage);
      final List<RfqItem> items = [];
      int idx = 0;

      for (final block in recognizedText.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.length < 2) continue;

          // Extract trailing/embedded quantity if present (e.g. "Towels 50" or "50 pcs Towels")
          double qty = 1;
          String cleanName = text;
          final numMatch = RegExp(r'\b(\d+(?:\.\d+)?)\b').firstMatch(text);
          if (numMatch != null) {
            final parsed = double.tryParse(numMatch.group(1)!);
            if (parsed != null && parsed > 0 && parsed < 100000) {
              qty = parsed;
              cleanName = text.replaceFirst(numMatch.group(0)!, '').trim();
              if (cleanName.isEmpty) cleanName = text;
            }
          }

          items.add(
            RfqItem(
              id: 'ocr_${DateTime.now().millisecondsSinceEpoch}_${idx++}',
              name: cleanName,
              unit: 'قطعة',
              quantity: qty,
            ),
          );
        }
      }
      return items;
    } finally {
      await textRecognizer.close();
    }
  }
}
