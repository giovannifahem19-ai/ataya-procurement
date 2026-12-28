import 'dart:io';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import '../models/procurement_models.dart';

class ExcelService {
  static final ExcelColor _navyHeader = ExcelColor.fromHexString('#0F2942');
  static final ExcelColor _emeraldHeader = ExcelColor.fromHexString('#0D9488');
  static final ExcelColor _softYellowInput = ExcelColor.fromHexString('#FEF9C3');
  static final ExcelColor _softGreenTotal = ExcelColor.fromHexString('#DCFCE7');
  static final ExcelColor _whiteText = ExcelColor.fromHexString('#FFFFFF');
  static final ExcelColor _darkText = ExcelColor.fromHexString('#0F172A');

  /// Generates a professional Arabic RTL Excel RFQ file ready to send to suppliers
  static Future<File> generateRfqExcel({
    required List<RfqItem> items,
    required CurrencyCode currency,
    Supplier? supplier,
    String rfqNumber = 'RFQ-2026-001',
  }) async {
    final excel = Excel.createExcel();
    final sheetName = 'طلب_عرض_أسعار';
    excel.rename('Sheet1', sheetName);
    final sheet = excel[sheetName];
    sheet.isRTL = true;

    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // Title Banner (Row 0)
    sheet.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('H1'));
    final titleCell = sheet.cell(CellIndex.indexByString('A1'));
    titleCell.value = TextCellValue(
      'Sataya Resort Marsa Alam | طلب عرض أسعار ($rfqNumber)',
    );
    titleCell.cellStyle = CellStyle(
      backgroundColorHex: _navyHeader,
      fontColorHex: _whiteText,
      bold: true,
      fontSize: 14,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    sheet.setRowHeight(0, 32);

    // Metadata Rows (Rows 1-2)
    _setMetaCell(sheet, 'A2', 'اسم المورد:');
    _setMetaValue(sheet, 'B2', supplier?.name ?? '[اسم المورد / الشركة]');
    _setMetaCell(sheet, 'C2', 'طبيعة المورد:');
    _setMetaValue(sheet, 'D2', supplier?.category ?? '[التصنيف]');
    _setMetaCell(sheet, 'E2', 'التاريخ:');
    _setMetaValue(sheet, 'F2', dateStr);
    _setMetaCell(sheet, 'G2', 'العملة:');
    _setMetaValue(sheet, 'H2', '${currency.arabicName} (${currency.symbol})');

    // Table Headers (Row 4 -> index 3)
    final headers = [
      'م',
      'اسم الصنف',
      'المواصفات الفنية',
      'الوحدة',
      'الكمية',
      'سعر الوحدة (${currency.symbol})',
      'الإجمالي (${currency.symbol})',
      'ملاحظات المورد',
    ];

    for (int col = 0; col < headers.length; col++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3),
      );
      cell.value = TextCellValue(headers[col]);
      cell.cellStyle = CellStyle(
        backgroundColorHex: _emeraldHeader,
        fontColorHex: _whiteText,
        bold: true,
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
    }
    sheet.setRowHeight(3, 26);

    // Item Rows (starting at rowIndex 4 -> Excel row 5)
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final rowIdx = 4 + i;
      final excelRow = rowIdx + 1;

      _setDataCell(sheet, 0, rowIdx, IntCellValue(i + 1), center: true);
      _setDataCell(sheet, 1, rowIdx, TextCellValue(item.name));
      _setDataCell(sheet, 2, rowIdx, TextCellValue(item.specs));
      _setDataCell(sheet, 3, rowIdx, TextCellValue(item.unit), center: true);
      _setDataCell(sheet, 4, rowIdx, DoubleCellValue(item.quantity), center: true);

      // Yellow input cell for Supplier Unit Price (col 5 -> F)
      final priceCell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx),
      );
      priceCell.value = DoubleCellValue(0.0);
      priceCell.cellStyle = CellStyle(
        backgroundColorHex: _softYellowInput,
        fontColorHex: _darkText,
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
      );

      // Formula for Total (col 6 -> G): =F{excelRow}*E{excelRow}
      final totalCell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx),
      );
      totalCell.value = FormulaCellValue('F$excelRow*E$excelRow');
      totalCell.cellStyle = CellStyle(
        fontColorHex: _darkText,
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
      );

      // Yellow input cell for Supplier Notes (col 7 -> H)
      final noteCell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIdx),
      );
      noteCell.value = TextCellValue('');
      noteCell.cellStyle = CellStyle(
        backgroundColorHex: _softYellowInput,
        fontColorHex: _darkText,
      );
    }

    // Summary Rows
    final firstItemRow = 5;
    final lastItemRow = 4 + items.length;
    final sumRowIdx = 4 + items.length;
    final sumExcelRow = sumRowIdx + 1;

    _setTotalRow(
      sheet,
      sumRowIdx,
      'الإجمالي قبل الضريبة (${currency.symbol})',
      'SUM(G$firstItemRow:G$lastItemRow)',
    );
    _setTotalRow(
      sheet,
      sumRowIdx + 1,
      'ضريبة القيمة المضافة 14% (${currency.symbol})',
      'G$sumExcelRow*0.14',
    );
    _setTotalRow(
      sheet,
      sumRowIdx + 2,
      'الإجمالي النهائي شامل الضريبة (${currency.symbol})',
      'G$sumExcelRow+G${sumExcelRow + 1}',
    );

    // Column widths
    sheet.setColumnWidth(0, 6);
    sheet.setColumnWidth(1, 28);
    sheet.setColumnWidth(2, 32);
    sheet.setColumnWidth(3, 12);
    sheet.setColumnWidth(4, 12);
    sheet.setColumnWidth(5, 18);
    sheet.setColumnWidth(6, 18);
    sheet.setColumnWidth(7, 25);

    final dir = await getTemporaryDirectory();
    final safeSup = (supplier?.name ?? 'مورد').replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
    final file = File('${dir.path}/Sataya_${rfqNumber}_$safeSup.xlsx');
    final bytes = excel.save();
    if (bytes != null) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file;
  }

  /// Parses an uploaded supplier Excel quote file and extracts unit prices
  static Future<SupplierQuote> parseSupplierQuoteExcel({
    required File file,
    required List<RfqItem> items,
    required String supplierName,
    required CurrencyCode currency,
  }) async {
    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final sheet = excel.tables.values.first;

    final Map<String, double> prices = {};
    final Map<String, String> notes = {};

    // Match rows by item index or item name starting from row 4
    for (int r = 4; r < sheet.maxRows; r++) {
      final row = sheet.row(r);
      if (row.length < 6) continue;
      final itemIndex = r - 4;
      if (itemIndex >= 0 && itemIndex < items.length) {
        final item = items[itemIndex];
        final priceVal = row[5]?.value;
        double parsedPrice = 0;
        if (priceVal is DoubleCellValue) {
          parsedPrice = priceVal.value;
        } else if (priceVal is IntCellValue) {
          parsedPrice = priceVal.value.toDouble();
        } else if (priceVal != null) {
          parsedPrice = double.tryParse(priceVal.toString()) ?? 0;
        }
        prices[item.id] = parsedPrice;

        if (row.length > 7 && row[7]?.value != null) {
          notes[item.id] = row[7]!.value.toString();
        }
      }
    }

    return SupplierQuote(
      supplierId: 'quote_${DateTime.now().millisecondsSinceEpoch}',
      supplierName: supplierName,
      currency: currency,
      unitPrices: prices,
      itemNotes: notes,
    );
  }

  static void _setMetaCell(Sheet sheet, String ref, String text) {
    final cell = sheet.cell(CellIndex.indexByString(ref));
    cell.value = TextCellValue(text);
    cell.cellStyle = CellStyle(bold: true, fontColorHex: _navyHeader);
  }

  static void _setMetaValue(Sheet sheet, String ref, String text) {
    final cell = sheet.cell(CellIndex.indexByString(ref));
    cell.value = TextCellValue(text);
    cell.cellStyle = CellStyle(fontColorHex: _darkText);
  }

  static void _setDataCell(
    Sheet sheet,
    int col,
    int row,
    CellValue value, {
    bool center = false,
  }) {
    final cell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    cell.value = value;
    cell.cellStyle = CellStyle(
      fontColorHex: _darkText,
      horizontalAlign: center ? HorizontalAlign.Center : HorizontalAlign.Right,
    );
  }

  static void _setTotalRow(Sheet sheet, int rowIdx, String label, String formula) {
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx),
      CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx),
    );
    final labelCell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx),
    );
    labelCell.value = TextCellValue(label);
    labelCell.cellStyle = CellStyle(
      backgroundColorHex: _softGreenTotal,
      fontColorHex: _navyHeader,
      bold: true,
      horizontalAlign: HorizontalAlign.Left,
    );

    final valCell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx),
    );
    valCell.value = FormulaCellValue(formula);
    valCell.cellStyle = CellStyle(
      backgroundColorHex: _softGreenTotal,
      fontColorHex: _navyHeader,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );
  }
}
