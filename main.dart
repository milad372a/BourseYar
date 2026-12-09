import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const BourseYarApp());

class BourseYarApp extends StatelessWidget {
  const BourseYarApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'بورس‌یار هوشمند',
    theme: ThemeData(colorSchemeSeed: const Color(0xff176b55), useMaterial3: true, fontFamily: 'Roboto'),
    home: const HomePage(),
  );
}

class Stock {
  final String symbol, code;
  double? last, close, volume;
  DateTime? updated;
  String? error;
  Stock({required this.symbol, required this.code});
}

class TsetmcApi {
  static const base = 'https://cdn.tsetmc.com/api';
  static Future<List<Stock>> search(String query) async {
    final uri = Uri.parse('$base/Instrument/GetInstrumentSearch/${Uri.encodeComponent(query)}');
    final response = await http.get(uri, headers: {'User-Agent':'Mozilla/5.0','Accept':'application/json'});
    if (response.statusCode != 200) throw Exception('پاسخ جست‌وجو: ${response.statusCode}');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final found = <Stock>[];
    void walk(dynamic value) {
      if (value is Map) {
        final map = Map<String, dynamic>.from(value);
        final code = map['insCode'] ?? map['InsCode'] ?? map['inscode'];
        final name = map['lVal18AFC'] ?? map['LVal18AFC'] ?? map['symbol'] ?? map['Symbol'] ?? map['lVal30'];
        if (code != null && name != null) {
          found.add(Stock(symbol: name.toString(), code: code.toString()));
        }
        for (final v in map.values) { if (v is Map || v is List) walk(v); }
      } else if (value is List) {
        for (final v in value) { if (v is Map || v is List) walk(v); }
      }
    }
    walk(decoded);
    final unique = <String, Stock>{};
    for (final s in found) { unique[s.code] = s; }
    return unique.values.take(20).toList();
  }

  static Future<void> quote(Stock stock) async {
    final uri = Uri.parse('$base/ClosingPrice/GetClosingPriceInfo/${stock.code}');
    final response = await http.get(uri, headers: {'User-Agent':'Mozilla/5.0','Accept':'application/json'});
    if (response.statusCode != 200) throw Exception('کد پاسخ ${response.statusCode}');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    Map<String,dynamic>? data;
    void walk(dynamic value) {
      if (data != null) return;
      if (value is Map) {
        final m = Map<String,dynamic>.from(value);
        if (m.containsKey('pDrCotVal') || m.containsKey('pl') || m.containsKey('pClosing') || m.containsKey('pc')) {
          data = m; return;
        }
        for (final v in m.values) { if (v is Map || v is List) walk(v); }
      } else if (value is List) { for (final v in value) { if (v is Map || v is List) walk(v); } }
    }
    walk(decoded);
    if (data == null) throw Exception('ساختار قیمت قابل شناسایی نیست');
    double? numVal(dynamic v) => v == null ? null : double.tryParse(v.toString());
    stock.last = numVal(data!['pDrCotVal'] ?? data!['pl']);
    stock.close = numVal(data!['pClosing'] ?? data!['pc']);
    stock.volume = numVal(data!['qTotTran5J'] ?? data!['qt']);
    stock.updated = DateTime.now();
    stock.error = null;
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  int index = 0;
  final stocks = <Stock>[];
  final searchController = TextEditingController();
  Timer? timer;
  bool searching = false;
  String status = 'هنوز نمادی اضافه نشده است';
  final pages = const ['فیلتر و غربالگری سهام','تحلیل تکنیکال','تابلوخوانی','سبد مجازی','هشدارهای بازار','آزمون‌های استراتژی'];

  @override void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 60), (_) => refreshAll());
  }
  @override void dispose() { timer?.cancel(); searchController.dispose(); super.dispose(); }

  Future<void> addSearch() async {
    final q = searchController.text.trim();
    if (q.isEmpty) return;
    setState(() { searching = true; status = 'در حال جست‌وجوی نماد...'; });
    try {
      final results = await TsetmcApi.search(q);
      if (!mounted) return;
      if (results.isEmpty) { setState(() => status = 'نمادی پیدا نشد؛ املای نماد را بررسی کن.'); }
      else {
        final s = results.first;
        if (!stocks.any((x) => x.code == s.code)) stocks.add(s);
        searchController.clear();
        await refreshOne(s);
        setState(() => status = 'جست‌وجو انجام شد. زمان به‌روزرسانی خودکار: هر ۶۰ ثانیه');
      }
    } catch (e) { setState(() => status = 'اتصال برقرار نشد: $e'); }
    finally { if (mounted) setState(() => searching = false); }
  }
  Future<void> refreshOne(Stock s) async {
    try { await TsetmcApi.quote(s); }
    catch (e) { s.error = e.toString(); }
  }
  Future<void> refreshAll() async {
    if (stocks.isEmpty) return;
    for (final s in stocks) { await refreshOne(s); }
    if (mounted) setState(() => status = 'آخرین بررسی: ${TimeOfDay.now().format(context)}');
  }
  String fmt(double? v) => v == null ? '—' : v.toStringAsFixed(0);

  Widget dashboard() => ListView(padding: const EdgeInsets.all(16), children: [
    Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('بورس‌یار هوشمند', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('نسخه آموزشی؛ بدون اتصال به سامانه کارگزاری و بدون امکان ثبت سفارش واقعی.'),
      const SizedBox(height: 14),
      TextField(controller: searchController, textDirection: TextDirection.rtl, decoration: InputDecoration(
        labelText: 'جست‌وجوی نماد (مثلاً فولاد)', border: const OutlineInputBorder(),
        suffixIcon: IconButton(onPressed: searching ? null : addSearch, icon: searching ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.search)),
      ), onSubmitted: (_) => addSearch()),
      const SizedBox(height: 8),
      Text(status, style: const TextStyle(fontSize: 12, color: Colors.black54)),
    ]))),
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      const Text('نمادهای پیگیری', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      TextButton.icon(onPressed: refreshAll, icon: const Icon(Icons.refresh), label: const Text('به‌روزرسانی')),
    ]),
    if (stocks.isEmpty) const Padding(padding: EdgeInsets.all(22), child: Center(child: Text('برای شروع، نام یک نماد را جست‌وجو کن.'))),
    ...stocks.map((s) => Card(child: ListTile(
      title: Text(s.symbol, textDirection: TextDirection.rtl),
      subtitle: Text(s.error ?? 'آخرین به‌روزرسانی: ${s.updated == null ? 'دریافت نشده' : TimeOfDay.fromDateTime(s.updated!).format(context)}'),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(fmt(s.last), style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('پایانی: ${fmt(s.close)}', style: const TextStyle(fontSize: 11)),
      ]),
      onLongPress: () => setState(() => stocks.remove(s)),
    ))),
    const SizedBox(height: 8),
    const Text('برای حذف نماد، انگشت را روی ردیف آن نگه دار.', style: TextStyle(fontSize: 12, color: Colors.black54)),
  ]);

  Widget featurePage() {
    final title = pages[index - 1];
    final descriptions = {
      1: 'غربالگری آموزشی: می‌توان معیارهایی مانند حجم، تغییر قیمت و میانگین‌ها را بررسی کرد. فعلاً فهرست بازار به‌صورت آزمایشی در حال تکمیل است.',
      2: 'شاخص‌های آموزشی شامل میانگین متحرک، RSI و MACD هستند. برای محاسبه معتبر، تاریخچه روزانه نماد باید دریافت و اعتبارسنجی شود.',
      3: 'تابلوخوانی شامل حجم معاملات، ارزش معاملات، سفارش‌های برتر و قدرت خریدار/فروشنده است. اطلاعات این بخش هنوز از منبع زنده تأیید نشده است.',
      4: 'سبد مجازی فقط برای تمرین با پول فرضی است. هیچ سفارش واقعی ثبت نمی‌شود و این بخش توصیه خرید یا فروش ارائه نمی‌کند.',
      5: 'هشدارهای آموزشی برای تغییرات قیمت یا حجم پس از اتصال پایدار داده فعال می‌شوند.',
      6: 'آزمون استراتژی با داده تاریخی و سرمایه فرضی طراحی می‌شود؛ نتایج گذشته تضمین‌کننده نتیجه آینده نیست.',
    };
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(descriptions[index]!, textDirection: TextDirection.rtl))),
      const SizedBox(height: 12),
      const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('وضعیت: نسخه پایه؛ این ابزار آموزشی است و ممکن است داده‌های منبع عمومی موقتاً قطع یا تغییر کنند.', textDirection: TextDirection.rtl))),
      if (index == 4) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('نمادهای پیگیری‌شده در صفحه خانه نگهداری می‌شوند. هشدار واقعی هنوز فعال نیست.', textDirection: TextDirection.rtl))),
    ]);
  }

  @override Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: AppBar(title: Text(index == 0 ? 'بورس‌یار هوشمند' : pages[index - 1]), centerTitle: true),
    body: index == 0 ? dashboard() : featurePage(),
    bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (v) => setState(() => index = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'خانه'),
        NavigationDestination(icon: Icon(Icons.filter_alt_outlined), label: 'فیلتر'),
        NavigationDestination(icon: Icon(Icons.show_chart), label: 'تکنیکال'),
        NavigationDestination(icon: Icon(Icons.table_chart_outlined), label: 'تابلو'),
        NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'سبد مجازی'),
        NavigationDestination(icon: Icon(Icons.notifications_none), label: 'هشدار'),
        NavigationDestination(icon: Icon(Icons.science_outlined), label: 'آزمون'),
      ]),
  ));
}
