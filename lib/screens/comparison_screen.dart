import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/procurement_models.dart';
import '../services/excel_service.dart';

class ComparisonScreen extends StatefulWidget {
  final List<RfqItem> items;
  final List<Supplier> suppliers;
  final CurrencyCode currency;

  const ComparisonScreen({
    super.key,
    required this.items,
    required this.suppliers,
    required this.currency,
  });

  @override
  State<ComparisonScreen> createState() => _ComparisonScreenState();
}

class _ComparisonScreenState extends State<ComparisonScreen> {
  final List<SupplierQuote> _quotes = [];
  String? _awardedSupplierName;

  Future<void> _uploadSupplierExcel() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
    );
    if (result == null || result.files.single.path == null) return;

    final file = File(result.files.single.path!);
    String supplierName = result.files.single.name.replaceAll('.xlsx', '');

    if (mounted) {
      final ctrl = TextEditingController(text: supplierName);
      final confirmed = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('اسم المورد صاحب العرض'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'اسم المورد'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('تأكيد'),
            ),
          ],
        ),
      );
      if (confirmed == null || confirmed.isEmpty) return;
      supplierName = confirmed;
    }

    try {
      final quote = await ExcelService.parseSupplierQuoteExcel(
        file: file,
        items: widget.items,
        supplierName: supplierName,
        currency: widget.currency,
      );
      setState(() => _quotes.add(quote));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر قراءة ملف الإكسيل: $e')),
        );
      }
    }
  }

  void _addManualQuote() {
    if (widget.items.isEmpty) return;
    final supCtrl = TextEditingController(
      text: widget.suppliers.isNotEmpty ? widget.suppliers.first.name : 'مورد جديد',
    );
    final Map<String, TextEditingController> priceCtrls = {
      for (final item in widget.items) item.id: TextEditingController(text: '100'),
    };

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إدخال عرض سعر يدوياً'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: supCtrl,
                  decoration: const InputDecoration(labelText: 'اسم المورد'),
                ),
                const SizedBox(height: 12),
                ...widget.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: priceCtrls[item.id],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: '${item.name} (${widget.currency.symbol})',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final prices = <String, double>{};
              for (final item in widget.items) {
                prices[item.id] = double.tryParse(priceCtrls[item.id]!.text) ?? 0;
              }
              setState(() {
                _quotes.add(
                  SupplierQuote(
                    supplierId: 'man_${DateTime.now().millisecondsSinceEpoch}',
                    supplierName: supCtrl.text.trim(),
                    currency: widget.currency,
                    unitPrices: prices,
                  ),
                );
              });
              Navigator.pop(ctx);
            },
            child: const Text('إضافة للمقارنة'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    SupplierQuote? bestQuote;
    double bestTotal = double.infinity;
    for (final q in _quotes) {
      final t = q.totalForItems(widget.items);
      if (t > 0 && t < bestTotal) {
        bestTotal = t;
        bestQuote = q;
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Upload / Add Actions
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _uploadSupplierExcel,
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F2942)),
                icon: const Icon(Icons.upload_file),
                label: const Text('رفع رد مورد (Excel)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addManualQuote,
                icon: const Icon(Icons.edit_note),
                label: const Text('إدخال يدوي'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (_quotes.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  Icon(Icons.compare_arrows, size: 52, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  const Text(
                    'ارفع ردود الموردين (ملفات Excel) لعمل مقارنة الأسعار تلقائياً',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: Colors.blueGrey),
                  ),
                ],
              ),
            ),
          )
        else ...[
          // Summary Card
          if (bestQuote != null)
            Card(
              color: const Color(0xFFECFDF5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFF0D9488)),
              ),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF0D9488),
                  child: Icon(Icons.emoji_events, color: Colors.white),
                ),
                title: Text(
                  'أفضل عرض إجمالي: ${bestQuote.supplierName}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'الإجمالي: ${bestTotal.toStringAsFixed(2)} ${widget.currency.symbol}',
                ),
                trailing: FilledButton(
                  onPressed: () {
                    setState(() => _awardedSupplierName = bestQuote!.supplierName);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('تم اعتماد الترسية على: ${bestQuote!.supplierName}'),
                        backgroundColor: const Color(0xFF0D9488),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
                  child: const Text('اعتماد الترسية'),
                ),
              ),
            ),
          if (_awardedSupplierName != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Chip(
                avatar: const Icon(Icons.check_circle, color: Colors.green),
                label: Text('المورد المعتمد: $_awardedSupplierName'),
              ),
            ),
          const SizedBox(height: 12),

          // Comparison Table
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFF0F2942)),
              headingTextStyle: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
              columns: [
                const DataColumn(label: Text('الصنف')),
                const DataColumn(label: Text('الكمية')),
                ..._quotes.map((q) => DataColumn(label: Text(q.supplierName))),
              ],
              rows: [
                ...widget.items.map((item) {
                  double minPrice = double.infinity;
                  for (final q in _quotes) {
                    final p = q.unitPrices[item.id] ?? 0;
                    if (p > 0 && p < minPrice) minPrice = p;
                  }
                  return DataRow(
                    cells: [
                      DataCell(Text(item.name)),
                      DataCell(Text('${item.quantity} ${item.unit}')),
                      ..._quotes.map((q) {
                        final p = q.unitPrices[item.id] ?? 0;
                        final isLowest = p > 0 && p == minPrice;
                        return DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: isLowest
                                ? BoxDecoration(
                                    color: Colors.green.shade100,
                                    borderRadius: BorderRadius.circular(6),
                                  )
                                : null,
                            child: Text(
                              '${p.toStringAsFixed(2)} ${widget.currency.symbol}',
                              style: TextStyle(
                                fontWeight: isLowest ? FontWeight.bold : FontWeight.normal,
                                color: isLowest ? Colors.green.shade900 : null,
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                }),
                // Total Row
                DataRow(
                  color: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                  cells: [
                    const DataCell(
                      Text('الإجمالي الكلي', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const DataCell(Text('-')),
                    ..._quotes.map((q) {
                      final total = q.totalForItems(widget.items);
                      final isBest = q == bestQuote;
                      return DataCell(
                        Text(
                          '${total.toStringAsFixed(2)} ${widget.currency.symbol}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isBest ? const Color(0xFF0D9488) : null,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
