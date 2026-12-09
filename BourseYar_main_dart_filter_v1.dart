import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const BourseYarApp());

class BourseYarApp extends StatelessWidget {
  const BourseYarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'بورس‌یار هوشمند',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B55)),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const MainPage(),
    );
  }
}

class Stock {
  final String symbol;
  final String name;
  final String instrumentCode;
  double? lastPrice;
  double? closingPrice;
  double? changePercent;
  double? volume;
  double? value;
  String? error;

  Stock({
    required this.symbol,
    required this.name,
    required this.instrumentCode,
    this.lastPrice,
    this.closingPrice,
    this.changePercent,
    this.volume,
    this.value,
    this.error,
  });
}

class TsetmcApi {
  static const _headers = {
    'User-Agent': 'Mozilla/5.0',
    'Accept': 'application/json, text/plain, */*',
  };

  static Future<List<Stock>> search(String query) async {
    final uri = Uri.parse(
      'https://cdn.tsetmc.com/api/Instrument/GetInstrumentSearch/${Uri.encodeComponent(query)}',
    );
    final response = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('خطای دریافت فهرست نمادها (${response.statusCode})');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final rows = _findMaps(decoded);
    final results = <Stock>[];
    for (final row in rows) {
      final code = _first(row, ['insCode', 'instrumentCode', 'InsCode']);
      final symbol = _first(row, ['lVal18AFC', 'symbol', 'Symbol', 'instrumentName']);
      if (code.isEmpty || symbol.isEmpty) continue;
      results.add(Stock(
        symbol: symbol,
        name: _first(row, ['lVal30', 'name', 'InstrumentTitle']).isEmpty
            ? symbol
            : _first(row, ['lVal30', 'name', 'InstrumentTitle']),
        instrumentCode: code,
      ));
    }
    final unique = <String, Stock>{};
    for (final stock in results) {
      unique[stock.instrumentCode] = stock;
    }
    return unique.values.take(30).toList();
  }

  static Future<void> update(Stock stock) async {
    final uri = Uri.parse(
      'https://cdn.tsetmc.com/api/ClosingPrice/GetClosingPriceInfo/${stock.instrumentCode}',
    );
    final response = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('خطای دریافت قیمت (${response.statusCode})');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final map = _findBestMap(decoded);
    if (map == null) throw Exception('ساختار اطلاعات قیمت قابل شناسایی نیست');

    final last = _number(map, ['pDrCotVal', 'lastPrice', 'LastPrice']);
    final close = _number(map, ['pClosing', 'closingPrice', 'ClosingPrice']);
    final volume = _number(map, ['zTotTran', 'volume', 'Volume', 'qTotTran5J']);
    final value = _number(map, ['qTotCap', 'value', 'Value']);
    stock.lastPrice = last;
    stock.closingPrice = close;
    stock.volume = volume;
    stock.value = value;
    if (last != null && close != null && close != 0) {
      stock.changePercent = ((last - close) / close) * 100;
    }
    stock.error = null;
  }

  static List<Map<String, dynamic>> _findMaps(dynamic value) {
    final found = <Map<String, dynamic>>[];
    void walk(dynamic item) {
      if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        if (map.keys.any((k) => ['insCode', 'instrumentCode', 'InsCode'].contains(k))) {
          found.add(map);
        }
        for (final v in item.values) {
          walk(v);
        }
      } else if (item is List) {
        for (final v in item) {
          walk(v);
        }
      }
    }
    walk(value);
    return found;
  }

  static Map<String, dynamic>? _findBestMap(dynamic value) {
    Map<String, dynamic>? best;
    void walk(dynamic item) {
      if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        if (map.keys.any((k) => ['pClosing', 'pDrCotVal', 'closingPrice'].contains(k))) {
          best = map;
        }
        for (final v in item.values) {
          walk(v);
        }
      } else if (item is List) {
        for (final v in item) {
          walk(v);
        }
      }
    }
    walk(value);
    return best;
  }

  static String _first(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value != null && value.toString().trim().isNotEmpty) return value.toString();
    }
    return '';
  }

  static double? _number(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is num) return value.toDouble();
      if (value != null) {
        final parsed = double.tryParse(value.toString().replaceAll(',', ''));
        if (parsed != null) return parsed;
      }
    }
    return null;
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});
  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int selected = 0;
  final List<Stock> watchlist = [];
  final TextEditingController searchController = TextEditingController();
  Timer? timer;
  bool searching = false;
  bool refreshing = false;
  String status = 'برای شروع، نماد موردنظر را جست‌وجو و به فهرست اضافه کنید.';
  String sortBy = 'تغییر قیمت';
  String filter = 'همه';
  double minVolume = 0;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 60), (_) => refreshAll(silent: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> searchStock() async {
    final query = searchController.text.trim();
    if (query.isEmpty) {
      setState(() => status = 'ابتدا نام یا نماد را وارد کنید.');
      return;
    }
    setState(() {
      searching = true;
      status = 'در حال جست‌وجوی نمادها...';
    });
    try {
      final found = await TsetmcApi.search(query);
      if (!mounted) return;
      if (found.isEmpty) {
        setState(() => status = 'نمادی پیدا نشد. املای نماد را بررسی کنید.');
      } else {
        final already = watchlist.map((s) => s.instrumentCode).toSet();
        final fresh = found.where((s) => !already.contains(s.instrumentCode)).take(10).toList();
        setState(() {
          watchlist.addAll(fresh);
          status = fresh.isEmpty
              ? 'این نمادها قبلاً به فهرست اضافه شده‌اند.'
              : '${fresh.length} نماد به فهرست آموزشی اضافه شد.';
        });
        await refreshAll();
      }
    } catch (e) {
      if (mounted) setState(() => status = 'دریافت اطلاعات ناموفق بود: $e');
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> refreshAll({bool silent = false}) async {
    if (refreshing || watchlist.isEmpty) return;
    setState(() {
      refreshing = true;
      if (!silent) status = 'در حال به‌روزرسانی قیمت‌ها...';
    });
    int success = 0;
    for (final stock in watchlist) {
      try {
        await TsetmcApi.update(stock);
        success++;
      } catch (e) {
        stock.error = e.toString().replaceFirst('Exception: ', '');
      }
    }
    if (mounted) {
      setState(() {
        status = 'به‌روزرسانی انجام شد: $success از ${watchlist.length} نماد. زمان‌بندی خودکار: هر ۶۰ ثانیه.';
        refreshing = false;
      });
    }
  }

  List<Stock> get filteredStocks {
    final list = watchlist.where((s) {
      if (filter == 'مثبت') return (s.changePercent ?? 0) > 0;
      if (filter == 'منفی') return (s.changePercent ?? 0) < 0;
      if (filter == 'حجم‌دار') return (s.volume ?? 0) >= minVolume;
      return true;
    }).toList();
    list.sort((a, b) {
      if (sortBy == 'حجم معاملات') return (b.volume ?? -1).compareTo(a.volume ?? -1);
      if (sortBy == 'ارزش معاملات') return (b.value ?? -1).compareTo(a.value ?? -1);
      return (b.changePercent ?? -999).compareTo(a.changePercent ?? -999);
    });
    return list;
  }

  String fmt(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(0);
  }

  Widget homeView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('دیده‌بان و فیلتر آموزشی', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('نمادها را جست‌وجو و به فهرست اضافه کنید؛ سپس بر اساس داده‌های دریافتی مرتب و فیلتر کنید.'),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: TextField(
              controller: searchController,
              textDirection: TextDirection.rtl,
              decoration: const InputDecoration(
                hintText: 'مثلاً فولاد یا فملی',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (_) => searchStock(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: searching ? null : searchStock,
            child: searching ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('جست‌وجو'),
          ),
        ]),
        const SizedBox(height: 10),
        Card(child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: Text(status, textDirection: TextDirection.rtl)),
            IconButton(onPressed: refreshing ? null : () => refreshAll(), icon: const Icon(Icons.refresh), tooltip: 'به‌روزرسانی'),
          ]),
        )),
        const SizedBox(height: 12),
        const Text('فیلترها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: const Text('همه'), selected: filter == 'همه', onSelected: (_) => setState(() => filter = 'همه')),
          ChoiceChip(label: const Text('مثبت'), selected: filter == 'مثبت', onSelected: (_) => setState(() => filter = 'مثبت')),
          ChoiceChip(label: const Text('منفی'), selected: filter == 'منفی', onSelected: (_) => setState(() => filter = 'منفی')),
          ChoiceChip(label: const Text('حجم‌دار'), selected: filter == 'حجم‌دار', onSelected: (_) => setState(() => filter = 'حجم‌دار')),
        ]),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: sortBy,
          decoration: const InputDecoration(labelText: 'مرتب‌سازی بر اساس', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'تغییر قیمت', child: Text('بیشترین تغییر قیمت')),
            DropdownMenuItem(value: 'حجم معاملات', child: Text('بیشترین حجم معاملات')),
            DropdownMenuItem(value: 'ارزش معاملات', child: Text('بیشترین ارزش معاملات')),
          ],
          onChanged: (v) => setState(() => sortBy = v ?? 'تغییر قیمت'),
        ),
        if (filter == 'حجم‌دار') ...[
          const SizedBox(height: 8),
          Text('حداقل حجم: ${minVolume.toStringAsFixed(0)}'),
          Slider(
            value: minVolume.clamp(0, 10000000).toDouble(),
            min: 0,
            max: 10000000,
            divisions: 100,
            onChanged: (v) => setState(() => minVolume = v),
          ),
        ],
        const SizedBox(height: 12),
        Row(children: [
          const Expanded(child: Text('نتایج دیده‌بان', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          Text('${filteredStocks.length} نماد'),
        ]),
        const SizedBox(height: 6),
        if (filteredStocks.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('هنوز نمادی در فهرست نیست؛ ابتدا جست‌وجو کنید.'))),
        ...filteredStocks.map((s) => Card(
          child: ListTile(
            title: Text(s.symbol, textDirection: TextDirection.rtl, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              s.error ?? 'آخرین: ${fmt(s.lastPrice)} | پایانی: ${fmt(s.closingPrice)}\nحجم: ${fmt(s.volume)} | ارزش: ${fmt(s.value)}',
              textDirection: TextDirection.rtl,
            ),
            trailing: SizedBox(
              width: 82,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(s.changePercent == null ? '—' : '${s.changePercent!.toStringAsFixed(2)}٪',
                    style: TextStyle(fontWeight: FontWeight.bold, color: (s.changePercent ?? 0) >= 0 ? Colors.green : Colors.red)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => watchlist.remove(s)),
                  icon: const Icon(Icons.delete_outline, size: 19),
                  tooltip: 'حذف از فهرست',
                ),
              ]),
            ),
          ),
        )),
        const SizedBox(height: 16),
        const Text(
          'محدودیت نسخه: فیلترها روی نمادهایی اجرا می‌شوند که خودتان به دیده‌بان اضافه کرده‌اید؛ این نسخه هنوز اسکن خودکار تمام نمادهای بازار یا محاسبه قدرت خریدار/فروشنده را انجام نمی‌دهد.',
          textDirection: TextDirection.rtl,
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  Widget infoPage(String title, String description, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(description, textAlign: TextAlign.center, textDirection: TextDirection.rtl),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      homeView(),
      infoPage('تحلیل تکنیکال', 'محل توسعه نمودار، میانگین متحرک، RSI و MACD.', Icons.show_chart),
      infoPage('تابلوخوانی', 'نمایش و تحلیل اطلاعات خریدار و فروشنده، در صورت دسترسی به داده معتبر.', Icons.view_list),
      infoPage('سبد مجازی', 'ثبت معاملات تمرینی با پول مجازی؛ بدون ارسال سفارش واقعی.', Icons.account_balance_wallet),
      infoPage('هشدارهای بازار', 'تعریف هشدار آموزشی برای تغییر قیمت و حجم نمادهای دیده‌بان.', Icons.notifications_active),
      infoPage('آزمون استراتژی', 'ارزیابی آموزشی قواعد فیلتر روی داده‌های در دسترس.', Icons.science),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بورس‌یار هوشمند'),
          centerTitle: true,
        ),
        body: IndexedStack(index: selected, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: (i) => setState(() => selected = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'خانه'),
            NavigationDestination(icon: Icon(Icons.show_chart), label: 'تکنیکال'),
            NavigationDestination(icon: Icon(Icons.view_list), label: 'تابلوخوانی'),
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'سبد مجازی'),
            NavigationDestination(icon: Icon(Icons.notifications_none), label: 'هشدارها'),
            NavigationDestination(icon: Icon(Icons.science_outlined), label: 'آزمون'),
          ],
        ),
      ),
    );
  }
}
