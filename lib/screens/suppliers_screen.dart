import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import '../models/procurement_models.dart';

class SuppliersScreen extends StatefulWidget {
  final List<Supplier> suppliers;
  final List<String> categories;
  final ValueChanged<List<Supplier>> onSuppliersChanged;
  final ValueChanged<List<String>> onCategoriesChanged;

  const SuppliersScreen({
    super.key,
    required this.suppliers,
    required this.categories,
    required this.onSuppliersChanged,
    required this.onCategoriesChanged,
  });

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  String _selectedFilter = 'الكل';

  void _addCategoryDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة طبيعة مورد جديدة'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'مثال: معدات حمامات سباحة'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final val = ctrl.text.trim();
              if (val.isNotEmpty && !widget.categories.contains(val)) {
                widget.onCategoriesChanged([...widget.categories, val]);
              }
              Navigator.pop(ctx);
            },
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
  }

  void _addOrEditSupplier({Supplier? existing, int? index}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String selectedCat = existing?.category ?? widget.categories.first;
    if (!widget.categories.contains(selectedCat)) {
      selectedCat = widget.categories.first;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة مورد جديد' : 'تعديل بيانات المورد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final status = await FlutterContacts.permissions.request(
                      PermissionType.read,
                    );
                    if (status != PermissionStatus.granted &&
                        status != PermissionStatus.limited) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('يرجى السماح بصلاحية جهات الاتصال أولاً'),
                          ),
                        );
                      }
                      return;
                    }
                    final contacts = await FlutterContacts.getAll(
                      properties: {ContactProperty.phone},
                    );
                    if (!ctx.mounted) return;
                    final picked = await showDialog<Contact>(
                      context: ctx,
                      builder: (cCtx) => AlertDialog(
                        title: const Text('اختر من جهات الاتصال'),
                        content: SizedBox(
                          width: double.maxFinite,
                          height: 320,
                          child: ListView.builder(
                            itemCount: contacts.length,
                            itemBuilder: (_, i) {
                              final c = contacts[i];
                              final phone = c.phones.isNotEmpty
                                  ? c.phones.first.number
                                  : '';
                              return ListTile(
                                leading: const Icon(Icons.person),
                                title: Text(c.displayName ?? ''),
                                subtitle: Text(phone),
                                onTap: () => Navigator.pop(cCtx, c),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                    if (picked != null) {
                      nameCtrl.text = picked.displayName ?? '';
                      if (picked.phones.isNotEmpty) {
                        phoneCtrl.text = picked.phones.first.number;
                      }
                    }
                  },
                  icon: const Icon(Icons.contacts),
                  label: const Text('اختيار من جهات الاتصال'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم المورد / الشركة *'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedCat,
                  decoration: const InputDecoration(
                    labelText: 'طبيعة المورد *',
                    border: OutlineInputBorder(),
                  ),
                  items: widget.categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedCat = val);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم الهاتف / واتساب'),
                ),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
                ),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                final updated = List<Supplier>.from(widget.suppliers);
                final s = Supplier(
                  id: existing?.id ?? 'sup_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  email: emailCtrl.text.trim(),
                  category: selectedCat,
                  notes: notesCtrl.text.trim(),
                );
                if (index != null) {
                  updated[index] = s;
                } else {
                  updated.add(s);
                }
                widget.onSuppliersChanged(updated);
                Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedFilter == 'الكل'
        ? widget.suppliers
        : widget.suppliers.where((s) => s.category == _selectedFilter).toList();

    return Scaffold(
      body: Column(
        children: [
          // Filter by Supplier Nature (طبيعة المورد)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: const Color(0xFFF8FAFC),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['الكل', ...widget.categories].map((cat) {
                        final selected = _selectedFilter == cat;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text(cat),
                            selected: selected,
                            onSelected: (_) => setState(() => _selectedFilter = cat),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إضافة طبيعة مورد جديدة',
                  icon: const Icon(Icons.add_box_outlined, color: Color(0xFF0D9488)),
                  onPressed: _addCategoryDialog,
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('لا يوجد موردون في هذا التصنيف'))
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final s = filtered[i];
                      final realIndex = widget.suppliers.indexOf(s);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFF0F2942),
                            child: Icon(Icons.business, color: Colors.white),
                          ),
                          title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.teal.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  s.category,
                                  style: TextStyle(fontSize: 12, color: Colors.teal.shade800),
                                ),
                              ),
                              if (s.phone.isNotEmpty || s.email.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('${s.phone}  ${s.email}'),
                                ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => _addOrEditSupplier(existing: s, index: realIndex),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                onPressed: () {
                                  final updated = List<Supplier>.from(widget.suppliers)
                                    ..removeAt(realIndex);
                                  widget.onSuppliersChanged(updated);
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditSupplier(),
        backgroundColor: const Color(0xFF0D9488),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة مورد'),
      ),
    );
  }
}
