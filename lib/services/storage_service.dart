import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/procurement_models.dart';

class StorageService {
  static const String _suppliersKey = 'sataya_suppliers_v1';
  static const String _categoriesKey = 'sataya_categories_v1';
  static const String _currencyKey = 'sataya_currency_v1';
  static const String _rfqItemsKey = 'sataya_rfq_items_v1';

  Future<List<Supplier>> loadSuppliers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_suppliersKey);
    if (raw == null || raw.isEmpty) {
      // Sample initial suppliers for quick start
      final initial = [
        Supplier(
          id: 'sup_1',
          name: 'شركة النور للتوريدات الفندقية',
          phone: '01001234567',
          email: 'sales@alnour-hotel.com',
          category: 'مستلزمات غرف وبياضات',
        ),
        Supplier(
          id: 'sup_2',
          name: 'مؤسسة البحر الأحمر للأغذية',
          phone: '01119876543',
          email: 'orders@redseafoods.com',
          category: 'أغذية ومشروبات',
        ),
        Supplier(
          id: 'sup_3',
          name: 'المتحدة للصيانة والهندسة',
          phone: '01225554433',
          email: 'eng@united-maint.com',
          category: 'صيانة وهندسة',
        ),
      ];
      await saveSuppliers(initial);
      return initial;
    }
    return Supplier.decodeList(raw);
  }

  Future<void> saveSuppliers(List<Supplier> suppliers) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_suppliersKey, Supplier.encodeList(suppliers));
  }

  Future<List<String>> loadCategories() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_categoriesKey);
    if (raw == null || raw.isEmpty) {
      return List<String>.from(DefaultSupplierCategories.all);
    }
    return raw;
  }

  Future<void> saveCategories(List<String> categories) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_categoriesKey, categories);
  }

  Future<CurrencyCode> loadCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return CurrencyCode.fromCode(prefs.getString(_currencyKey));
  }

  Future<void> saveCurrency(CurrencyCode currency) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currencyKey, currency.code);
  }

  Future<List<RfqItem>> loadRfqItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_rfqItemsKey);
    if (raw == null || raw.isEmpty) {
      return [
        RfqItem(
          id: 'item_1',
          name: 'ملاءات سرير قطن مصري 100%',
          specs: 'مقاس كينج - أبيض سادة - 300 فتلة',
          unit: 'طقم',
          quantity: 50,
        ),
        RfqItem(
          id: 'item_2',
          name: 'مناشف حمام فاخرة',
          specs: 'قطن 600 جم/م² - مطرزة باللوجو',
          unit: 'قطعة',
          quantity: 120,
        ),
        RfqItem(
          id: 'item_3',
          name: 'شامبو وبلسم غرف فندقية',
          specs: 'عبوة 35 مل - تصميم خاص بالمنتجع',
          unit: 'عبوة',
          quantity: 1000,
        ),
      ];
    }
    final List<dynamic> decoded = jsonDecode(raw);
    return decoded.map((e) => RfqItem.fromJson(e)).toList();
  }

  Future<void> saveRfqItems(List<RfqItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _rfqItemsKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}
