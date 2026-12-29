import 'dart:convert';

enum CurrencyCode {
  egp('EGP', 'ج.م', 'جنيه مصري'),
  usd('USD', '\$', 'دولار أمريكي'),
  eur('EUR', '€', 'يورو');

  final String code;
  final String symbol;
  final String arabicName;

  const CurrencyCode(this.code, this.symbol, this.arabicName);

  static CurrencyCode fromCode(String? code) {
    return CurrencyCode.values.firstWhere(
      (c) => c.code == code,
      orElse: () => CurrencyCode.egp,
    );
  }
}

class DefaultSupplierCategories {
  static const List<String> all = [
    'أغذية ومشروبات',
    'مستلزمات غرف وبياضات',
    'صيانة وهندسة',
    'منظفات وكيماويات',
    'أثاث ومفروشات',
    'تقنية معلومات',
    'معدات مطابخ',
    'مقاولات وتشطيبات',
    'أخرى',
  ];
}

class Supplier {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String category; // طبيعة المورد
  final String notes;

  Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    required this.category,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': email,
        'category': category,
        'notes': notes,
      };

  factory Supplier.fromJson(Map<String, dynamic> json) => Supplier(
        id: json['id'] ?? '',
        name: json['name'] ?? '',
        phone: json['phone'] ?? '',
        email: json['email'] ?? '',
        category: json['category'] ?? 'أخرى',
        notes: json['notes'] ?? '',
      );

  static String encodeList(List<Supplier> list) =>
      jsonEncode(list.map((e) => e.toJson()).toList());

  static List<Supplier> decodeList(String source) {
    final List<dynamic> decoded = jsonDecode(source);
    return decoded.map((e) => Supplier.fromJson(e)).toList();
  }
}

class RfqItem {
  final String id;
  String itemCode;
  String name;
  String specs;
  String unit;
  double quantity;

  RfqItem({
    required this.id,
    this.itemCode = '',
    required this.name,
    this.specs = '',
    this.unit = 'قطعة',
    this.quantity = 1,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemCode': itemCode,
        'name': name,
        'specs': specs,
        'unit': unit,
        'quantity': quantity,
      };

  factory RfqItem.fromJson(Map<String, dynamic> json) => RfqItem(
        id: json['id'] ?? '',
        itemCode: json['itemCode'] ?? '',
        name: json['name'] ?? '',
        specs: json['specs'] ?? '',
        unit: json['unit'] ?? 'قطعة',
        quantity: (json['quantity'] ?? 1).toDouble(),
      );
}

class SupplierQuote {
  final String supplierId;
  final String supplierName;
  final CurrencyCode currency;
  final Map<String, double> unitPrices; // itemId -> unitPrice
  final Map<String, String> itemNotes; // itemId -> note
  final DateTime submittedAt;

  SupplierQuote({
    required this.supplierId,
    required this.supplierName,
    required this.currency,
    required this.unitPrices,
    this.itemNotes = const {},
    DateTime? submittedAt,
  }) : submittedAt = submittedAt ?? DateTime.now();

  double totalForItems(List<RfqItem> items) {
    double sum = 0;
    for (final item in items) {
      final price = unitPrices[item.id] ?? 0;
      sum += price * item.quantity;
    }
    return sum;
  }
}
