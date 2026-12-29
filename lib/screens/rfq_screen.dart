import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../models/procurement_models.dart';
import '../services/excel_service.dart';
import '../services/file_parser_service.dart';

class RfqScreen extends StatefulWidget {
  final List<RfqItem> items;
  final List<Supplier> suppliers;
  final CurrencyCode currency;
  final ValueChanged<CurrencyCode> onCurrencyChanged;
  final ValueChanged<List<RfqItem>> onItemsChanged;

  const RfqScreen({
    super.key,
    required this.items,
    required this.suppliers,
    required this.currency,
    required this.onCurrencyChanged,
    required this.onItemsChanged,
  });

  @override
  State<RfqScreen> createState() => _RfqScreenState();
}

class _RfqScreenState extends State<RfqScreen> {
  String? _uploadedFileName;
  bool _isExporting = false;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() => _uploadedFileName = picked.name);
    try {
      final extracted = await FileParserService.parseImageOcr(File(picked.path));
      if (extracted.isNotEmpty) {
        widget.onItemsChanged(extracted);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              extracted.isNotEmpty
                  ? 'تم استخراج ${extracted.length} بند من الصورة بنجاح!'
                  : 'تم استلام الصورة: ${picked.name} (لم يتم التعرف على نص، يمكنك الإضافة يدوياً)',
            ),
            backgroundColor: const Color(0xFF0D9488),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر قراءة الصورة: $e')),
        );
      }
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls', 'csv', 'jpg', 'png', 'pdf'],
    );
    if (result.isEmpty || result.first.path == null) return;

    final picked = result.first;
    final file = File(picked.path!);
    final ext = picked.extension?.toLowerCase() ?? '';
    setState(() => _uploadedFileName = picked.name);

    try {
      List<RfqItem> extracted = [];
      if (ext == 'xlsx' || ext == 'xls') {
        extracted = await FileParserService.parseExcelFile(file);
      } else if (ext == 'csv') {
        extracted = await FileParserService.parseCsvFile(file);
      } else if (ext == 'pdf') {
        extracted = await FileParserService.parsePdfFile(file);
      } else if (ext == 'jpg' || ext == 'jpeg' || ext == 'png') {
        extracted = await FileParserService.parseImageOcr(file);
      }

      if (extracted.isNotEmpty) {
        widget.onItemsChanged(extracted);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              extracted.isNotEmpty
                  ? 'تم استخراج ${extracted.length} بند من الملف بنجاح!'
                  : 'تم استلام الملف: ${picked.name} — يمكنك إضافة البنود يدوياً',
            ),
            backgroundColor: const Color(0xFF0D9488),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر قراءة الملف: $e')),
        );
      }
    }
  }

  void _addOrEditItem({RfqItem? existing, int? index}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final specsCtrl = TextEditingController(text: existing?.specs ?? '');
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'قطعة');
    final qtyCtrl = TextEditingController(
      text: existing != null ? existing.quantity.toString() : '1',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة بند جديد' : 'تعديل البند'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم الصنف *'),
              ),
              TextField(
                controller: specsCtrl,
                decoration: const InputDecoration(labelText: 'المواصفات الفنية'),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: unitCtrl,
                      decoration: const InputDecoration(labelText: 'الوحدة'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: qtyCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'الكمية'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              final updated = List<RfqItem>.from(widget.items);
              final newItem = RfqItem(
                id: existing?.id ?? 'item_${DateTime.now().millisecondsSinceEpoch}',
                name: nameCtrl.text.trim(),
                specs: specsCtrl.text.trim(),
                unit: unitCtrl.text.trim().isEmpty ? 'قطعة' : unitCtrl.text.trim(),
                quantity: double.tryParse(qtyCtrl.text) ?? 1,
              );
              if (index != null) {
                updated[index] = newItem;
              } else {
                updated.add(newItem);
              }
              widget.onItemsChanged(updated);
              Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportAndShareExcel({Supplier? supplier}) async {
    if (widget.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف بنداً واحداً على الأقل قبل التصدير')),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      final File file = await ExcelService.generateRfqExcel(
        items: widget.items,
        currency: widget.currency,
        supplier: supplier,
      );
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'طلب عرض أسعار (RFQ) - منتجع ساتايا مرسى علم${supplier != null ? ' - ${supplier.name}' : ''}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ أثناء التصدير: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showSendToSupplierDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'اختر المورد لإرسال ملف الإكسيل له',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF0F2942),
                child: Icon(Icons.file_download, color: Colors.white),
              ),
              title: const Text('تصدير عام (بدون تحديد مورد)'),
              subtitle: const Text('مشاركة ملف الإكسيل مباشرة'),
              onTap: () {
                Navigator.pop(ctx);
                _exportAndShareExcel();
              },
            ),
            const Divider(),
            if (widget.suppliers.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا يوجد موردون مسجلون بعد. أضف موردين من تبويب "الموردين".'),
              )
            else
              SizedBox(
                height: 260,
                child: ListView.builder(
                  itemCount: widget.suppliers.length,
                  itemBuilder: (_, i) {
                    final s = widget.suppliers[i];
                    return ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFF0D9488),
                        child: Icon(Icons.store, color: Colors.white),
                      ),
                      title: Text(s.name),
                      subtitle: Text('${s.category} • ${s.phone}'),
                      trailing: const Icon(Icons.send, color: Color(0xFF0D9488)),
                      onTap: () {
                        Navigator.pop(ctx);
                        _exportAndShareExcel(supplier: s);
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Upload Card
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.teal.shade200, width: 1.5),
          ),
          color: const Color(0xFFF0FDFA),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const Icon(Icons.cloud_upload_outlined, size: 42, color: Color(0xFF0D9488)),
                const SizedBox(height: 8),
                const Text(
                  'رفع طلب الشراء (صورة أو ملف)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                if (_uploadedFileName != null) ...[
                  const SizedBox(height: 6),
                  Chip(
                    label: Text(_uploadedFileName!),
                    backgroundColor: Colors.teal.shade100,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickImage,
                        icon: const Icon(Icons.image),
                        label: const Text('اختيار صورة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickFile,
                        icon: const Icon(Icons.attach_file),
                        label: const Text('اختيار ملف'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Currency Selector
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.currency_exchange, color: Color(0xFF0F2942)),
                const SizedBox(width: 10),
                const Text(
                  'العملة:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SegmentedButton<CurrencyCode>(
                    segments: CurrencyCode.values
                        .map(
                          (c) => ButtonSegment<CurrencyCode>(
                            value: c,
                            label: Text('${c.symbol} ${c.code}'),
                          ),
                        )
                        .toList(),
                    selected: {widget.currency},
                    onSelectionChanged: (s) => widget.onCurrencyChanged(s.first),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Items Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'البنود المطلوبة (${widget.items.length})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            TextButton.icon(
              onPressed: () => _addOrEditItem(),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('إضافة بند'),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Items List
        ...List.generate(widget.items.length, (i) {
          final item = widget.items[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: const Color(0xFF0F2942),
                foregroundColor: Colors.white,
                child: Text('${i + 1}'),
              ),
              title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                '${item.specs.isNotEmpty ? '${item.specs} • ' : ''}الكمية: ${item.quantity} ${item.unit}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, color: Colors.blueGrey),
                    onPressed: () => _addOrEditItem(existing: item, index: i),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () {
                      final updated = List<RfqItem>.from(widget.items)..removeAt(i);
                      widget.onItemsChanged(updated);
                    },
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 16),

        // Export & Send Buttons
        FilledButton.icon(
          onPressed: _isExporting ? null : _showSendToSupplierDialog,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF0D9488),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: _isExporting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.table_chart),
          label: const Text(
            'تحويل إلى إكسيل وإرسال للموردين',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
