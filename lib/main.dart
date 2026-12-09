import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const BourseYarApp());

class BourseYarApp extends StatelessWidget {
  const BourseYarApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'بورس‌یار هوشمند',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B55)),
          useMaterial3: true,
        ),
        home: const MainPage(),
      );
}

class Stock {
  final String symbol;
  final String name;
  final String instrumentCode;
  double? lastPrice;
  double? closingPrice;
  double? yesterdayPrice;
  double? changePercent;
  double? volume;
  double? value;
  String? error;
  List<double> history = [];

  Stock({
    required this.symbol,
    required this.name,
    required this.instrumentCode,
  });
}

class TsetmcApi {
  static const headers = {
    'User-Agent': 'Mozilla/5.0',
    'Accept': 'application/json, text/plain, */*',
  };

  static Future<dynamic> getJson(String url) async {
    final response = await http.get(Uri.parse(url), headers: headers)
        .timeout(const Duration(seconds: 18));
    if (response.statusCode != 200) {
      throw Exception('پاسخ سرویس بورس: ${response.statusCode}');
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  static Future<List<Stock>> search(String query) async {
    final data = await getJson(
      'https://cdn.tsetmc.com/api/Instrument/GetInstrumentSearch/${Uri.encodeComponent(query)}',
    );
    final rows = findMaps(data, const ['insCode', 'instrumentCode', 'InsCode']);
    final unique = <String, Stock>{};
    for (final row in rows) {
      final code = first(row, const ['insCode', 'instrumentCode', 'InsCode']);
      final symbol = first(row, const ['lVal18AFC', 'symbol', 'Symbol', 'instrumentName']);
      if (code.isEmpty || symbol.isEmpty) continue;
      unique[code] = Stock(
        symbol: symbol,
        name: first(row, const ['lVal30', 'name', 'InstrumentTitle']),
        instrumentCode: code,
      );
    }
    return unique.values.take(30).toList();
  }

  static Future<void> update(Stock stock) async {
    final data = await getJson(
      'https://cdn.tsetmc.com/api/ClosingPrice/GetClosingPriceInfo/${stock.instrumentCode}',
    );
    final map = findBestMap(data);
    if (map == null) throw Exception('اطلاعات قیمت قابل شناسایی نیست');

    stock.lastPrice = number(map, const ['pDrCotVal', 'lastPrice', 'LastPrice']);
    stock.closingPrice = number(map, const ['pClosing', 'closingPrice', 'ClosingPrice']);
    stock.yesterdayPrice = number(map, const ['priceYesterday', 'priceYesterdayValue']);
    stock.volume = number(map, const ['zTotTran', 'volume', 'Volume', 'qTotTran5J']);
    stock.value = number(map, const ['qTotCap', 'value', 'Value']);

    // درصد تغییر آخرین قیمت نسبت به قیمت پایانی همین روز است؛
    // این مقدار، بازده روزانه نسبت به روز قبل محسوب نمی‌شود.
    if (stock.lastPrice != null && stock.closingPrice != null &&
        stock.closingPrice != 0) {
      stock.changePercent =
          ((stock.lastPrice! - stock.closingPrice!) / stock.closingPrice!) * 100;
    }
    stock.error = null;
  }

  static Future<List<double>> history(String code) async {
    // سرویس تاریخچه روزانه TSETMC؛ در صورت تغییر ساختار API ممکن است پاسخ ندهد.
    final data = await getJson(
      'https://cdn.tsetmc.com/api/ClosingPrice/GetClosingPriceDaily/$code/14000101/14100101/0',
    );
    final rows = findMaps(data, const [
      'pClosing', 'closingPrice', 'priceYesterday', 'dEven'
    ]);
    final values = <double>[];
    for (final row in rows) {
      final v = number(row, const ['pClosing', 'closingPrice', 'ClosingPrice']);
      if (v != null && v > 0) values.add(v);
    }
    return values;
  }

  static List<Map<String, dynamic>> findMaps(dynamic value, List<String> keys) {
    final found = <Map<String, dynamic>>[];
    void walk(dynamic item) {
      if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        if (map.keys.any(keys.contains)) found.add(map);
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

  static Map<String, dynamic>? findBestMap(dynamic value) {
    Map<String, dynamic>? best;
    void walk(dynamic item) {
      if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        if (map.keys.any((k) =>
            const ['pClosing', 'pDrCotVal', 'closingPrice'].contains(k))) {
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

  static String first(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final v = map[key];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString();
    }
    return '';
  }

  static double? number(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final v = map[key];
      if (v is num) return v.toDouble();
      if (v != null) {
        final parsed = double.tryParse(v.toString().replaceAll(',', ''));
        if (parsed != null) return parsed;
      }
    }
    return null;
  }
}

class VirtualHolding {
  final Stock stock;
  double quantity;
  double averagePrice;
  VirtualHolding(this.stock, this.quantity, this.averagePrice);
}

class VirtualTrade {
  final String symbol;
  final String side;
  final double quantity;
  final double price;
  final DateTime time;
  VirtualTrade(this.symbol, this.side, this.quantity, this.price)
      : time = DateTime.now();
}

class PriceAlert {
  final String symbol;
  final double target;
  final bool above;
  PriceAlert(this.symbol, this.target, this.above);
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});
  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int selected = 0;
  final List<Stock> watchlist = [];
  final searchController = TextEditingController();
  Timer? timer;
  bool searching = false;
  bool refreshing = false;
  String status = 'برای شروع، نماد موردنظر را جست‌وجو کنید.';
  String sortBy = 'تغییر قیمت';
  String filter = 'همه';
  double minVolume = 0;
  double minValue = 0;
  double minChange = -100;
  double virtualCash = 100000000;
  final List<VirtualHolding> holdings = [];
  final List<VirtualTrade> trades = [];
  final List<PriceAlert> alerts = [];
  final Set<String> firedAlerts = {};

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
    final q = searchController.text.trim();
    if (q.isEmpty) {
      setState(() => status = 'ابتدا نام یا نماد را وارد کنید.');
      return;
    }
    setState(() {
      searching = true;
      status = 'در حال جست‌وجوی نمادها...';
    });
    try {
      final found = await TsetmcApi.search(q);
      if (!mounted) return;
      final existing = watchlist.map((s) => s.instrumentCode).toSet();
      final fresh = found.where((s) => !existing.contains(s.instrumentCode)).take(10).toList();
      setState(() {
        watchlist.addAll(fresh);
        status = fresh.isEmpty ? 'نماد جدیدی پیدا نشد یا قبلاً اضافه شده است.' : '${fresh.length} نماد اضافه شد.';
      });
      if (fresh.isNotEmpty) await refreshAll();
    } catch (e) {
      if (mounted) setState(() => status = 'جست‌وجو ناموفق بود: $e');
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
        checkAlerts(stock);
      } catch (e) {
        stock.error = e.toString();
      }
    }
    if (mounted) {
      setState(() {
        status = 'به‌روزرسانی: $success از ${watchlist.length} نماد';
        refreshing = false;
      });
    }
  }

  void checkAlerts(Stock stock) {
    for (var i = 0; i < alerts.length; i++) {
      final a = alerts[i];
      if (a.symbol != stock.symbol || stock.lastPrice == null) continue;
      final hit = a.above ? stock.lastPrice! >= a.target : stock.lastPrice! <= a.target;
      final key = '${a.symbol}_${a.target}_${a.above}';
      if (hit && !firedAlerts.contains(key)) {
        firedAlerts.add(key);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('هشدار ${a.symbol}: قیمت به ${fmt(a.target)} رسید')),
          );
        }
      }
    }
  }

  List<Stock> get filteredStocks {
    final list = watchlist.where((s) {
      final change = s.changePercent ?? 0;
      if (filter == 'مثبت' && change <= 0) return false;
      if (filter == 'منفی' && change >= 0) return false;
      if (filter == 'حجم‌دار' && (s.volume ?? 0) < minVolume) return false;
      if (change < minChange) return false;
      if ((s.value ?? 0) < minValue) return false;
      return true;
    }).toList();
    list.sort((a, b) {
      if (sortBy == 'حجم معاملات') return (b.volume ?? -1).compareTo(a.volume ?? -1);
      if (sortBy == 'ارزش معاملات') return (b.value ?? -1).compareTo(a.value ?? -1);
      return (b.changePercent ?? -999).compareTo(a.changePercent ?? -999);
    });
    return list;
  }

  String fmt(double? v) => v == null ? '—' : v.toStringAsFixed(0);
  Stock? findStock(String symbol) {
    for (final s in watchlist) {
      if (s.symbol == symbol) return s;
    }
    return null;
  }

  Future<void> loadHistory(Stock stock) async {
    try {
      final data = await TsetmcApi.history(stock.instrumentCode);
      if (!mounted) return;
      setState(() => stock.history = data);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('دریافت تاریخچه ${stock.symbol} ناموفق بود: $e')),
        );
      }
    }
  }

  double? sma(List<double> data, int period) {
    if (data.length < period) return null;
    final slice = data.sublist(data.length - period);
    return slice.reduce((a, b) => a + b) / period;
  }

  double? rsi(List<double> data, int period) {
    if (data.length <= period) return null;
    double gains = 0, losses = 0;
    for (int i = data.length - period; i < data.length; i++) {
      final diff = data[i] - data[i - 1];
      if (diff >= 0) {
        gains += diff;
      } else {
        losses -= diff;
      }
    }
    if (losses == 0) return 100;
    final rs = (gains / period) / (losses / period);
    return 100 - (100 / (1 + rs));
  }

  List<double> emaSeries(List<double> data, int period) {
    if (data.isEmpty) return [];
    final alpha = 2 / (period + 1);
    final out = <double>[data.first];
    for (int i = 1; i < data.length; i++) {
      out.add(data[i] * alpha + out.last * (1 - alpha));
    }
    return out;
  }

  double? macd(List<double> data) {
    if (data.length < 26) return null;
    final fast = emaSeries(data, 12);
    final slow = emaSeries(data, 26);
    return fast.last - slow.last;
  }

  Future<void> virtualTradeDialog(Stock stock, bool buy) async {
    if (stock.lastPrice == null || stock.lastPrice! <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ابتدا قیمت نماد را به‌روزرسانی کنید.')),
      );
      return;
    }
    final controller = TextEditingController(text: '100');
    final quantity = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${buy ? 'خرید' : 'فروش'} مجازی ${stock.symbol}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'تعداد سهم'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text)),
            child: const Text('ثبت تمرینی'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (quantity == null || quantity <= 0) return;
    final cost = quantity * stock.lastPrice!;
    setState(() {
      final index = holdings.indexWhere((h) => h.stock.instrumentCode == stock.instrumentCode);
      if (buy) {
        if (cost > virtualCash) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('موجودی مجازی کافی نیست.')),
          );
          return;
        }
        virtualCash -= cost;
        if (index >= 0) {
          final h = holdings[index];
          h.averagePrice = ((h.averagePrice * h.quantity) + cost) / (h.quantity + quantity);
          h.quantity += quantity;
        } else {
          holdings.add(VirtualHolding(stock, quantity, stock.lastPrice!));
        }
      } else {
        if (index < 0 || holdings[index].quantity < quantity) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعداد قابل فروش در سبد مجازی کافی نیست.')),
          );
          return;
        }
        holdings[index].quantity -= quantity;
        virtualCash += cost;
        if (holdings[index].quantity == 0) holdings.removeAt(index);
      }
      trades.insert(0, VirtualTrade(stock.symbol, buy ? 'خرید' : 'فروش', quantity, stock.lastPrice!));
    });
  }

  Future<void> addAlertDialog(Stock stock) async {
    final controller = TextEditingController(
      text: stock.lastPrice?.toStringAsFixed(0) ?? '',
    );
    bool above = true;
    final result = await showDialog<(double, bool)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('هشدار ${stock.symbol}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'قیمت هدف (ریال)'),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(above ? 'وقتی قیمت به بالای هدف رسید' : 'وقتی قیمت به پایین هدف رسید'),
                value: above,
                onChanged: (v) => setLocal(() => above = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
            FilledButton(
              onPressed: () {
                final v = double.tryParse(controller.text);
                if (v != null && v > 0) Navigator.pop(ctx, (v, above));
              },
              child: const Text('ذخیره هشدار'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null) {
      setState(() {
        alerts.add(PriceAlert(stock.symbol, result.$1, result.$2));
        firedAlerts.remove('${stock.symbol}_${result.$1}_${result.$2}');
      });
    }
  }

  Widget stockCard(Stock s) => Card(
        child: ListTile(
          title: Text(s.symbol, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(
            s.error ??
                'آخرین: ${fmt(s.lastPrice)} | پایانی: ${fmt(s.closingPrice)}\n'
                'حجم: ${fmt(s.volume)} | ارزش: ${fmt(s.value)}',
          ),
          isThreeLine: true,
          trailing: SizedBox(
            width: 82,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  s.changePercent == null ? '—' : '${s.changePercent!.toStringAsFixed(2)}٪',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: (s.changePercent ?? 0) >= 0 ? Colors.green : Colors.red,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => watchlist.remove(s)),
                  icon: const Icon(Icons.delete_outline, size: 19),
                ),
              ],
            ),
          ),
        ),
      );

  Widget homeView() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('دیده‌بان و فیلتر پیشرفته', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('نمادها را جست‌وجو کنید؛ فیلترها روی نمادهای اضافه‌شده به دیده‌بان اجرا می‌شوند.'),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                controller: searchController,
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
              child: searching
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('جست‌وجو'),
            ),
          ]),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              title: Text(status),
              trailing: IconButton(
                onPressed: refreshing ? null : () => refreshAll(),
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text('فیلتر تغییر قیمت', style: TextStyle(fontWeight: FontWeight.bold)),
          Wrap(spacing: 8, children: [
            for (final f in ['همه', 'مثبت', 'منفی', 'حجم‌دار'])
              ChoiceChip(
                label: Text(f),
                selected: filter == f,
                onSelected: (_) => setState(() => filter = f),
              ),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: sortBy,
            decoration: const InputDecoration(labelText: 'مرتب‌سازی', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'تغییر قیمت', child: Text('بیشترین تغییر قیمت')),
              DropdownMenuItem(value: 'حجم معاملات', child: Text('بیشترین حجم معاملات')),
              DropdownMenuItem(value: 'ارزش معاملات', child: Text('بیشترین ارزش معاملات')),
            ],
            onChanged: (v) => setState(() => sortBy = v ?? 'تغییر قیمت'),
          ),
          const SizedBox(height: 10),
          Text('حداقل حجم: ${fmt(minVolume)}'),
          Slider(
            value: minVolume.clamp(0, 100000000).toDouble(),
            min: 0, max: 100000000, divisions: 100,
            onChanged: (v) => setState(() => minVolume = v),
          ),
          Text('حداقل ارزش معاملات: ${fmt(minValue)}'),
          Slider(
            value: minValue.clamp(0, 1000000000000).toDouble(),
            min: 0, max: 1000000000000, divisions: 100,
            onChanged: (v) => setState(() => minValue = v),
          ),
          Text('حداقل درصد تغییر آخرین قیمت نسبت به پایانی: ${minChange.toStringAsFixed(1)}٪'),
          Slider(
            value: minChange.clamp(-10, 10).toDouble(),
            min: -10, max: 10, divisions: 40,
            onChanged: (v) => setState(() => minChange = v),
          ),
          const SizedBox(height: 8),
          Row(children: [
            const Expanded(child: Text('نتایج دیده‌بان', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            Text('${filteredStocks.length} نماد'),
          ]),
          if (filteredStocks.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('هنوز نمادی در فهرست نیست؛ ابتدا جست‌وجو کنید.'))),
          ...filteredStocks.map(stockCard),
        ],
      );

  Widget technicalView() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('تحلیل تکنیکال', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('نماد را از دیده‌بان انتخاب کنید و تاریخچه روزانه را دریافت کنید. شاخص‌ها آموزشی‌اند و سیگنال قطعی خرید یا فروش نیستند.'),
          const SizedBox(height: 12),
          if (watchlist.isEmpty) const Text('ابتدا از بخش خانه یک نماد اضافه کنید.'),
          ...watchlist.map((s) => Card(
                child: ExpansionTile(
                  title: Text(s.symbol),
                  subtitle: Text('قیمت آخرین: ${fmt(s.lastPrice)} | داده تاریخی: ${s.history.length} روز'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => loadHistory(s),
                            icon: const Icon(Icons.download),
                            label: const Text('دریافت تاریخچه روزانه'),
                          ),
                          const SizedBox(height: 8),
                          _metric('میانگین متحرک ۲۰ روزه', sma(s.history, 20)),
                          _metric('میانگین متحرک ۵۰ روزه', sma(s.history, 50)),
                          _metric('RSI ۱۴ روزه', rsi(s.history, 14)),
                          _metric('MACD (خط مکدی)', macd(s.history)),
                          if (s.history.isEmpty)
                            const Text('برای محاسبه شاخص‌ها باید تاریخچه معتبر دریافت شود.'),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
        ],
      );

  Widget _metric(String label, double? value) => ListTile(
        dense: true,
        title: Text(label),
        trailing: Text(value == null ? 'داده کافی نیست' : value.toStringAsFixed(2)),
      );

  Widget tabloView() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('تابلوخوانی', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('این صفحه فقط داده‌هایی را نمایش می‌دهد که از سرویس قیمت دریافت شده‌اند. اطلاعات حقیقی/حقوقی و قدرت خریدار/فروشنده در پاسخ فعلی API تضمین نشده و در صورت نبود داده نمایش داده نمی‌شود.'),
          const SizedBox(height: 12),
          ...watchlist.map((s) => Card(
                child: ListTile(
                  title: Text(s.symbol),
                  subtitle: Text('آخرین قیمت: ${fmt(s.lastPrice)}\nحجم معاملات: ${fmt(s.volume)}\nارزش معاملات: ${fmt(s.value)}'),
                  isThreeLine: true,
                  trailing: Text(s.changePercent == null ? '—' : '${s.changePercent!.toStringAsFixed(2)}٪'),
                ),
              )),
        ],
      );

  Widget portfolioView() {
    double marketValue = 0;
    double costValue = 0;
    for (final h in holdings) {
      marketValue += h.quantity * (h.stock.lastPrice ?? h.averagePrice);
      costValue += h.quantity * h.averagePrice;
    }
    final pnl = marketValue - costValue;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('سبد مجازی', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('سرمایه اولیه فرضی: ۱۰۰ میلیون ریال. این بخش فقط شبیه‌سازی آموزشی است و هیچ سفارش واقعی ارسال نمی‌کند.'),
        const SizedBox(height: 12),
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('وجه نقد مجازی: ${fmt(virtualCash)} ریال'),
            Text('ارزش روز دارایی‌ها: ${fmt(marketValue)} ریال'),
            Text('سود/زیان تحقق‌نیافته: ${fmt(pnl)} ریال',
                style: TextStyle(color: pnl >= 0 ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
          ]),
        )),
        const SizedBox(height: 10),
        const Text('ثبت معامله تمرینی', style: TextStyle(fontWeight: FontWeight.bold)),
        ...watchlist.map((s) => Card(
              child: ListTile(
                title: Text(s.symbol),
                subtitle: Text('قیمت فعلی: ${fmt(s.lastPrice)} ریال'),
                trailing: Wrap(spacing: 4, children: [
                  IconButton(
                    tooltip: 'خرید مجازی',
                    onPressed: () => virtualTradeDialog(s, true),
                    icon: const Icon(Icons.add_circle, color: Colors.green),
                  ),
                  IconButton(
                    tooltip: 'فروش مجازی',
                    onPressed: () => virtualTradeDialog(s, false),
                    icon: const Icon(Icons.remove_circle, color: Colors.red),
                  ),
                ]),
              ),
            )),
        const SizedBox(height: 8),
        const Text('دارایی‌های مجازی', style: TextStyle(fontWeight: FontWeight.bold)),
        if (holdings.isEmpty) const Text('هنوز معامله تمرینی ثبت نشده است.'),
        ...holdings.map((h) => ListTile(
              title: Text(h.stock.symbol),
              subtitle: Text('تعداد: ${fmt(h.quantity)} | میانگین بهای فرضی: ${fmt(h.averagePrice)}'),
              trailing: Text(fmt(h.quantity * (h.stock.lastPrice ?? h.averagePrice))),
            )),
        const SizedBox(height: 8),
        const Text('سوابق معاملات', style: TextStyle(fontWeight: FontWeight.bold)),
        ...trades.take(20).map((t) => ListTile(
              dense: true,
              title: Text('${t.side} ${t.symbol}'),
              subtitle: Text('${fmt(t.quantity)} سهم × ${fmt(t.price)} ریال'),
              trailing: Text('${t.time.hour.toString().padLeft(2, '0')}:${t.time.minute.toString().padLeft(2, '0')}'),
            )),
      ],
    );
  }

  Widget alertsView() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('هشدارهای بازار', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('هشدارها هنگام باز بودن برنامه و پس از به‌روزرسانی دوره‌ای قیمت بررسی می‌شوند؛ اعلان پس‌زمینه در این نسخه فعال نیست.'),
          const SizedBox(height: 12),
          ...watchlist.map((s) => Card(
                child: ListTile(
                  title: Text(s.symbol),
                  subtitle: Text('قیمت فعلی: ${fmt(s.lastPrice)} ریال'),
                  trailing: IconButton(
                    onPressed: () => addAlertDialog(s),
                    icon: const Icon(Icons.add_alert),
                  ),
                ),
              )),
          const SizedBox(height: 8),
          const Text('هشدارهای تعریف‌شده', style: TextStyle(fontWeight: FontWeight.bold)),
          if (alerts.isEmpty) const Text('هنوز هشداری تعریف نشده است.'),
          ...alerts.asMap().entries.map((entry) {
            final i = entry.key;
            final a = entry.value;
            return Card(
              child: ListTile(
                title: Text(a.symbol),
                subtitle: Text('${a.above ? 'بالاتر از' : 'پایین‌تر از'} ${fmt(a.target)} ریال'),
                trailing: IconButton(
                  onPressed: () => setState(() => alerts.removeAt(i)),
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
            );
          }),
        ],
      );

  Widget backtestView() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('آزمون استراتژی', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('آزمون آموزشی تقاطع میانگین متحرک ۱۰ و ۲۰ روزه. در صورت نبود تاریخچه کافی، نتیجه محاسبه نمی‌شود. کارمزد، دامنه نوسان و محدودیت نقدشوندگی در این نسخه لحاظ نشده‌اند.'),
          const SizedBox(height: 12),
          ...watchlist.map((s) {
            final result = runBacktest(s.history);
            return Card(
              child: ListTile(
                title: Text(s.symbol),
                subtitle: Text(result == null
                    ? 'برای آزمون، ابتدا حداقل ۲۱ داده روزانه دریافت کنید.'
                    : 'بازده فرضی استراتژی: ${result.toStringAsFixed(2)}٪ | داده: ${s.history.length} روز'),
                trailing: IconButton(
                  onPressed: () => loadHistory(s),
                  icon: const Icon(Icons.download),
                ),
              ),
            );
          }),
        ],
      );

  double? runBacktest(List<double> prices) {
    if (prices.length < 21) return null;
    double? entry;
    double equity = 1;
    for (int i = 20; i < prices.length; i++) {
      final shortAvg = prices.sublist(i - 9, i + 1).reduce((a, b) => a + b) / 10;
      final longAvg = prices.sublist(i - 19, i + 1).reduce((a, b) => a + b) / 20;
      if (entry == null && shortAvg > longAvg) {
        entry = prices[i];
      } else if (entry != null && shortAvg < longAvg) {
        equity *= prices[i] / entry;
        entry = null;
      }
    }
    if (entry != null) equity *= prices.last / entry;
    return (equity - 1) * 100;
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      homeView(),
      technicalView(),
      tabloView(),
      portfolioView(),
      alertsView(),
      backtestView(),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('بورس‌یار هوشمند'), centerTitle: true),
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
