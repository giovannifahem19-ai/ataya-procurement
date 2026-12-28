import 'package:flutter/material.dart';
import 'models/procurement_models.dart';
import 'screens/comparison_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/rfq_screen.dart';
import 'screens/suppliers_screen.dart';
import 'services/storage_service.dart';

void main() {
  runApp(const SatayaProcurementApp());
}

class SatayaProcurementApp extends StatelessWidget {
  const SatayaProcurementApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مشتريات ساتايا',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0D9488),
          primary: const Color(0xFF0F2942),
          secondary: const Color(0xFF0D9488),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF0F2942),
          elevation: 0.5,
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final StorageService _storage = StorageService();
  int _currentIndex = 0;

  List<Supplier> _suppliers = [];
  List<String> _categories = List<String>.from(DefaultSupplierCategories.all);
  List<RfqItem> _rfqItems = [];
  CurrencyCode _currency = CurrencyCode.egp;
  bool _loading = true;
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    final suppliers = await _storage.loadSuppliers();
    final categories = await _storage.loadCategories();
    final currency = await _storage.loadCurrency();
    final items = await _storage.loadRfqItems();
    if (mounted) {
      setState(() {
        _suppliers = suppliers;
        _categories = categories;
        _currency = currency;
        _rfqItems = items;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) {
      return LockScreen(
        onUnlocked: () => setState(() => _unlocked = true),
      );
    }
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final screens = [
      RfqScreen(
        items: _rfqItems,
        suppliers: _suppliers,
        currency: _currency,
        onCurrencyChanged: (c) {
          setState(() => _currency = c);
          _storage.saveCurrency(c);
        },
        onItemsChanged: (items) {
          setState(() => _rfqItems = items);
          _storage.saveRfqItems(items);
        },
      ),
      SuppliersScreen(
        suppliers: _suppliers,
        categories: _categories,
        onSuppliersChanged: (list) {
          setState(() => _suppliers = list);
          _storage.saveSuppliers(list);
        },
        onCategoriesChanged: (cats) {
          setState(() => _categories = cats);
          _storage.saveCategories(cats);
        },
      ),
      ComparisonScreen(
        items: _rfqItems,
        suppliers: _suppliers,
        currency: _currency,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/hotel_logo.jpg',
                height: 38,
                width: 38,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مشتريات ساتايا',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Sataya Resort Marsa Alam',
                  style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Chip(
              label: Text(
                '${_currency.symbol} ${_currency.code}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              backgroundColor: const Color(0xFFF0FDFA),
            ),
          ),
        ],
      ),
      body: screens[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.table_view_outlined),
            selectedIcon: Icon(Icons.table_view),
            label: 'تحويل وإرسال',
          ),
          NavigationDestination(
            icon: Icon(Icons.store_outlined),
            selectedIcon: Icon(Icons.store),
            label: 'الموردين',
          ),
          NavigationDestination(
            icon: Icon(Icons.compare_arrows_outlined),
            selectedIcon: Icon(Icons.compare_arrows),
            label: 'مقارنة الأسعار',
          ),
        ],
      ),
    );
  }
}
