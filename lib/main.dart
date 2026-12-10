
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const BourseYarApp());
}

class BourseYarApp extends StatelessWidget {
  const BourseYarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'بورس‌یار هوشمند',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: const MainPage(),
    );
  }
}

class Stock {
  final String symbol;
  final String name;
  final String code;
  double last = 0;
  double closing = 0;
  double yesterday = 0;
  double change = 0;
  double volume = 0;
  double value = 0;
  int trades = 0;
  String? error;

  Stock({
    required this.symbol,
    required this.name,
    required this.code,
  });
}


class MarketApi {
  static const base = 'https://cdn.tsetmc.com/api';

  static const headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120.0 Mobile Safari/537.36',
    'Accept': 'application/json',
  };

  static double num(dynamic v) =>
      double.tryParse(v?.toString() ?? '') ?? 0;

  static Future<List<Stock>> getMarketWatch() async {
    final params = <String, String>{
      'market': '0',
      'industrialGroup': '',
      'paperTypes[0]': '1',
      'paperTypes[1]': '2',
      'paperTypes[2]': '3',
      'paperTypes[3]': '4',
      'paperTypes[4]': '5',
      'paperTypes[5]': '6',
      'paperTypes[6]': '7',
      'paperTypes[7]': '8',
      'paperTypes[8]': '9',
      'showTraded': 'false',
      'withBestLimits': 'false',
      'hEven': '0',
      'RefID': '0',
    };

    final url = Uri.https(
      'cdn.tsetmc.com',
      '/api/ClosingPrice/GetMarketWatch',
      params,
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception('خطای دریافت دیده‌بان کل بازار: ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));

    if (decoded is! Map || decoded['marketwatch'] is! List) {
      throw Exception('ساختار اطلاعات بازار معتبر نیست');
    }

    final rows = decoded['marketwatch'] as List;

    final result = <Stock>[];

    for (final item in rows) {
      if (item is! Map) continue;

      final code = (item['insCode'] ?? '').toString();
      final symbol = (item['lVal18AFC'] ?? '').toString();

      if (code.isEmpty || symbol.isEmpty) continue;

      final stock = Stock(
        symbol: symbol,
        name: (item['lVal30'] ?? '').toString(),
        code: code,
      );

      stock.last = num(item['pDrCotVal'] ?? item['pl']);
      stock.closing = num(item['pClosing'] ?? item['pc']);
      stock.yesterday =
          num(item['priceYesterday'] ?? item['py']);
      stock.volume = num(item['qTotTran5J']);
      stock.value = num(item['qTotCap']);
      stock.trades = num(item['zTotTran']).toInt();

      if (stock.yesterday > 0) {
        stock.change =
            ((stock.closing - stock.yesterday) /
                    stock.yesterday) *
                100;
      }

      result.add(stock);
    }

    return result;
  }

  static Future<List<Stock>> search(String query) async {
    final url = Uri.parse(
      '$base/Instrument/GetInstrumentSearch/${Uri.encodeComponent(query)}',
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('خطا در جست‌وجوی نماد');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final rows = decoded['instrumentSearch'] ?? [];

    return (rows as List).map((item) {
      return Stock(
        symbol: (item['lVal18AFC'] ?? '').toString(),
        name: (item['lVal30'] ?? '').toString(),
        code: (item['insCode'] ?? '').toString(),
      );
    }).where((s) => s.code.isNotEmpty).toList();
  }

  static Future<void> update(Stock stock) async {
    final url = Uri.parse(
      '$base/ClosingPrice/GetClosingPriceInfo/${stock.code}',
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('دریافت قیمت ناموفق بود');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final data = decoded['closingPriceInfo'] ?? decoded;

    stock.last = num(data['pDrCotVal']);
    stock.closing = num(data['pClosing']);
    stock.yesterday = num(data['priceYesterday']);
    stock.volume = num(data['qTotTran5J']);
    stock.value = num(data['qTotCap']);
    stock.trades = num(data['zTotTran']).toInt();

    if (stock.yesterday > 0) {
      stock.change =
          ((stock.closing - stock.yesterday) /
                  stock.yesterday) *
              100;
    }

    stock.error = null;
  }
}

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    dynamic rows = decoded;

    if (decoded is Map) {
      rows = decoded['instrumentSearch'] ??
          decoded['instrument'] ??
          decoded['data'] ??
          [];
    }

    if (rows is! List) return [];

    return rows.map((item) {
      return Stock(
        symbol: (item['lVal18AFC'] ??
                item['symbol'] ??
                item['instrumentName'] ??
                '')
            .toString(),
        name: (item['lVal30'] ?? item['name'] ?? '').toString(),
        code: (item['insCode'] ?? item['instrumentCode'] ?? '').toString(),
      );
    }).where((s) => s.code.isNotEmpty).toList();
  }

  static Future<void> update(Stock stock) async {
    final url = Uri.parse(
      '$base/ClosingPrice/GetClosingPriceInfo/${stock.code}',
    );

    final response = await http.get(url).timeout(
      const Duration(seconds: 20),
    );

    if (response.statusCode != 200) {
      throw Exception('دریافت قیمت ناموفق بود');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final data = decoded['closingPriceInfo'] ?? decoded;

    stock.last = num(data['pDrCotVal']);
    stock.closing = num(data['pClosing']);
    stock.yesterday = num(data['priceYesterday']);
    stock.volume = num(data['qTotTran5J']);
    stock.value = num(data['qTotCap']);
    stock.trades = num(data['zTotTran']).toInt();

    if (stock.yesterday > 0) {
      stock.change =
          ((stock.closing - stock.yesterday) / stock.yesterday) * 100;
    }
    stock.error = null;
  }
}

class VirtualHolding {
  final Stock stock;
  int quantity;
  double averagePrice;

  VirtualHolding({
    required this.stock,
    required this.quantity,
    required this.averagePrice,
  });
}

class PriceAlert {
  final Stock stock;
  final double target;
  final bool above;
  bool triggered = false;

  PriceAlert({
    required this.stock,
    required this.target,
    required this.above,
  });
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final searchController = TextEditingController();

  final List<Stock> watchlist = [];
  final List<VirtualHolding> holdings = [];
  final List<PriceAlert> alerts = [];

  final List<String> pages = [
    'دیده‌بان بازار',
    'فیلتر و غربالگری',
    'تحلیل تکنیکال',
    'تحلیل بنیادی',
    'تابلوخوانی',
    'پیش‌بینی بازار',
    'سبد مجازی',
    'ربات معامله‌گر مجازی',
    'آزمون و بک‌تست',
    'هشدارهای بازار',
    'عرضه اولیه',
    'ربات بازار واقعی',
    'تنظیمات و مدیریت داده‌ها',
  ];

  int selectedPage = 0;
  double virtualCash = 100000000;
  bool loading = false;
  String status = 'آماده دریافت اطلاعات بازار';
  DateTime? lastUpdate;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => refreshMarket(),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    searchController.dispose();
    super.dispose();
  }

  String money(double value) =>
      value.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (m) => ',',
      );

  Color changeColor(double value) {
    if (value > 0) return Colors.greenAccent;
    if (value < 0) return Colors.redAccent;
    return Colors.grey;
  }

  Future<void> addStock() async {
    final query = searchController.text.trim();
    if (query.isEmpty || loading) return;

    setState(() {
      loading = true;
      status = 'در حال جست‌وجوی نماد...';
    });

    try {
      final results = await MarketApi.search(query);

      if (results.isEmpty) {
        setState(() {
          status = 'نمادی پیدا نشد';
          loading = false;
        });
        return;
      }

      final stock = results.first;

      if (watchlist.any((s) => s.code == stock.code)) {
        setState(() {
          status = 'این نماد قبلاً اضافه شده است';
          loading = false;
        });
        return;
      }

      await MarketApi.update(stock);
      if (!mounted) return;

      setState(() {
        watchlist.add(stock);
        status = 'نماد به دیده‌بان اضافه شد';
        searchController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        status = 'خطا در دریافت اطلاعات: $e';
      });
    }

    if (mounted) setState(() => loading = false);
  }

  Future<void> refreshMarket() async {
    if (loading || watchlist.isEmpty) return;

    setState(() {
      loading = true;
      status = 'در حال به‌روزرسانی بازار...';
    });

    for (final stock in watchlist) {
      try {
        await MarketApi.update(stock);
      } catch (_) {
        stock.error = 'دریافت اطلاعات ناموفق';
      }
    }

    if (!mounted) return;

    setState(() {
      loading = false;
      lastUpdate = DateTime.now();
      status = 'آخرین بررسی: ${TimeOfDay.now().format(context)}';
    });

    checkAlerts();
  }

  void checkAlerts() {
    for (final alert in alerts) {
      if (alert.triggered) continue;
      final price = alert.stock.last;
      if (price <= 0) continue;

      if ((alert.above && price >= alert.target) ||
          (!alert.above && price <= alert.target)) {
        alert.triggered = true;
      }
    }
    if (mounted) setState(() {});
  }

  void buyVirtual(Stock stock, int quantity) {
    if (quantity <= 0 || stock.last <= 0) return;

    final cost = stock.last * quantity;
    if (cost > virtualCash) {
      showMessage('موجودی مجازی کافی نیست');
      return;
    }

    setState(() {
      virtualCash -= cost;
      final existing = holdings.where((h) => h.stock.code == stock.code);

      if (existing.isEmpty) {
        holdings.add(VirtualHolding(
          stock: stock,
          quantity: quantity,
          averagePrice: stock.last,
        ));
      } else {
        final h = existing.first;
        final total = h.quantity + quantity;
        h.averagePrice =
            ((h.averagePrice * h.quantity) + cost) / total;
        h.quantity = total;
      }
    });
    showMessage('خرید مجازی ثبت شد');
  }

  void sellVirtual(VirtualHolding holding, int quantity) {
    if (quantity <= 0 || quantity > holding.quantity) return;

    final proceeds = holding.stock.last * quantity;
    if (proceeds <= 0) {
      showMessage('قیمت معتبر در دسترس نیست');
      return;
    }

    setState(() {
      virtualCash += proceeds;
      holding.quantity -= quantity;
      if (holding.quantity == 0) holdings.remove(holding);
    });
    showMessage('فروش مجازی ثبت شد');
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void showQuantityDialog(
    Stock stock, {
    required bool isBuy,
    VirtualHolding? holding,
  }) {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isBuy ? 'خرید مجازی ${stock.symbol}' : 'فروش مجازی ${stock.symbol}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'تعداد سهم',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final quantity = int.tryParse(controller.text) ?? 0;
              if (isBuy) {
                buyVirtual(stock, quantity);
              } else if (holding != null) {
                sellVirtual(holding, quantity);
              }
              Navigator.pop(context);
            },
            child: const Text('ثبت'),
          ),
        ],
      ),
    );
  }

  void showAlertDialog(Stock stock) {
    final controller = TextEditingController();
    bool above = true;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('هشدار قیمت ${stock.symbol}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'قیمت هدف به ریال',
                ),
              ),
              SwitchListTile(
                value: above,
                title: Text(above ? 'هشدار در رسیدن به بالاتر' : 'هشدار در رسیدن به پایین‌تر'),
                onChanged: (v) => setDialogState(() => above = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                final target = double.tryParse(controller.text);
                if (target != null && target > 0) {
                  setState(() {
                    alerts.add(PriceAlert(
                      stock: stock,
                      target: target,
                      above: above,
                    ));
                  });
                }
                Navigator.pop(dialogContext);
              },
              child: const Text('ثبت هشدار'),
            ),
          ],
        ),
      ),
    );
  }

  Widget stockCard(Stock stock) {
    return Card(
      child: ListTile(
        title: Text('${stock.symbol}  ${stock.name}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('آخرین معامله: ${money(stock.last)} ریال'),
            Text('قیمت پایانی: ${money(stock.closing)} ریال'),
            Text('حجم: ${money(stock.volume)}'),
            Text('ارزش معاملات: ${money(stock.value)} ریال'),
            Text('تعداد معاملات: ${stock.trades}'),
            if (stock.error != null)
              Text(stock.error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
        trailing: SizedBox(
          width: 90,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${stock.change.toStringAsFixed(2)}٪',
                style: TextStyle(
                  color: changeColor(stock.change),
                  fontWeight: FontWeight.bold,
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'buy') {
                    showQuantityDialog(stock, isBuy: true);
                  } else if (value == 'alert') {
                    showAlertDialog(stock);
                  } else if (value == 'remove') {
                    setState(() => watchlist.remove(stock));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'buy', child: Text('خرید مجازی')),
                  PopupMenuItem(value: 'alert', child: Text('ساخت هشدار')),
                  PopupMenuItem(value: 'remove', child: Text('حذف از دیده‌بان')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget marketPage() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: searchController,
                  onSubmitted: (_) => addStock(),
                  decoration: const InputDecoration(
                    hintText: 'جست‌وجوی نماد؛ مثل فولاد یا فملی',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: loading ? null : addStock,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              if (loading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              const SizedBox(width: 8),
              Expanded(child: Text(status)),
              IconButton(
                onPressed: refreshMarket,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(
          child: watchlist.isEmpty
              ? const Center(
                  child: Text('برای شروع، یک نماد جست‌وجو و اضافه کن.'),
                )
              : ListView(
                  children: watchlist.map(stockCard).toList(),
                ),
        ),
      ],
    );
  }

  Widget filterPage() {
    final positive = watchlist.where((s) => s.change > 0).toList();
    final negative = watchlist.where((s) => s.change < 0).toList();
    final highVolume = [...watchlist]
      ..sort((a, b) => b.volume.compareTo(a.volume));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('غربالگری نمادهای اضافه‌شده به دیده‌بان',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Text('نمادهای مثبت: ${positive.length}'),
        ...positive.map((s) => ListTile(
              title: Text(s.symbol),
              trailing: Text('${s.change.toStringAsFixed(2)}٪'),
            )),
        const Divider(),
        Text('نمادهای منفی: ${negative.length}'),
        ...negative.map((s) => ListTile(
              title: Text(s.symbol),
              trailing: Text('${s.change.toStringAsFixed(2)}٪'),
            )),
        const Divider(),
        const Text('بیشترین حجم در دیده‌بان'),
        ...highVolume.take(10).map((s) => ListTile(
              title: Text(s.symbol),
              trailing: Text(money(s.volume)),
            )),
        const SizedBox(height: 12),
        const Text(
          'این فیلترها فقط نمادهای اضافه‌شده به دیده‌بان را بررسی می‌کنند؛ '
          'غربالگری کل بازار به دریافت فهرست کامل نمادها و داده معتبر نیاز دارد.',
        ),
      ],
    );
  }

  Widget technicalPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('تحلیل تکنیکال',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text(
          'در این نسخه اطلاعات قیمت و تغییر روزانه نمایش داده می‌شود. '
          'محاسبه RSI، MACD، میانگین‌های متحرک و رسم نمودار به تاریخچه معتبر '
          'قیمت نیاز دارد؛ تا زمان دریافت تاریخچه، عدد یا سیگنال ساختگی نمایش داده نمی‌شود.',
        ),
        const Divider(),
        ...watchlist.map((s) => Card(
              child: ListTile(
                title: Text(s.symbol),
                subtitle: Text('تغییر روزانه: ${s.change.toStringAsFixed(2)}٪'),
                trailing: Text(
                  s.change > 0 ? 'مثبت' : s.change < 0 ? 'منفی' : 'خنثی',
                  style: TextStyle(color: changeColor(s.change)),
                ),
              ),
            )),
      ],
    );
  }

  Widget fundamentalPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'تحلیل بنیادی شامل درآمد، سود خالص، حاشیه سود، بدهی، جریان نقدی، '
        'EPS و نسبت‌های ارزش‌گذاری خواهد بود. این اطلاعات باید از صورت‌های '
        'مالی معتبر و گزارش‌های رسمی دریافت شوند. در حال حاضر منبع بنیادی '
        'متصل نیست و از نمایش اعداد تخمینی به‌عنوان داده واقعی خودداری می‌شود.',
      ),
    );
  }

  Widget boardPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('تابلوخوانی',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const Text(
          'اطلاعات قابل نمایش از منبع فعلی شامل قیمت، حجم، ارزش و تعداد معاملات است. '
          'اطلاعات حقیقی و حقوقی، سرانه خرید و فروش و قدرت خریدار فقط پس از اتصال '
          'به منبع معتبر در دسترس خواهد بود.',
        ),
        const Divider(),
        ...watchlist.map((s) => Card(
              child: ListTile(
                title: Text(s.symbol),
                subtitle: Text(
                  'حجم: ${money(s.volume)} | ارزش: ${money(s.value)} ریال',
                ),
                trailing: Text('${s.trades} معامله'),
              ),
            )),
      ],
    );
  }

  Widget forecastPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'بخش پیش‌بینی بازار در نسخه کامل باید روند شاخص‌ها، ارزش معاملات، '
        'عرضه و تقاضا و رفتار نمادها را بررسی کند. فعلاً پیش‌بینی عددی یا '
        'سیگنال خرید و فروش تولید نمی‌شود؛ پیش‌بینی معتبر به داده تاریخی '
        'و آزمون دقت مدل نیاز دارد.',
      ),
    );
  }

  double get portfolioValue {
    return holdings.fold(
      0,
      (sum, h) => sum + h.quantity * h.stock.last,
    );
  }

  Widget portfolioPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('سبد مجازی',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        Card(
          child: ListTile(
            title: const Text('موجودی نقد مجازی'),
            trailing: Text('${money(virtualCash)} ریال'),
          ),
        ),
        Card(
          child: ListTile(
            title: const Text('ارزش روز دارایی مجازی'),
            trailing: Text('${money(portfolioValue)} ریال'),
          ),
        ),
        Card(
          child: ListTile(
            title: const Text('ارزش کل سبد مجازی'),
            trailing: Text('${money(virtualCash + portfolioValue)} ریال'),
          ),
        ),
        const Divider(),
        if (holdings.isEmpty)
          const Text('هنوز دارایی مجازی نداری.')
        else
          ...holdings.map((h) {
            final profit =
                (h.stock.last - h.averagePrice) * h.quantity;
            return Card(
              child: ListTile(
                title: Text(h.stock.symbol),
                subtitle: Text(
                  'تعداد: ${h.quantity}\n'
                  'میانگین خرید مجازی: ${money(h.averagePrice)} ریال\n'
                  'ارزش روز: ${money(h.stock.last * h.quantity)} ریال\n'
                  'سود/زیان مجازی: ${money(profit)} ریال',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  icon: const Icon(Icons.sell_outlined),
                  onPressed: () => showQuantityDialog(
                    h.stock,
                    isBuy: false,
                    holding: h,
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 12),
        const Text(
          'تمام معاملات این بخش فرضی هستند و به حساب کارگزاری یا بازار واقعی سفارش ارسال نمی‌کنند.',
        ),
      ],
    );
  }

  Widget robotPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('ربات معامله‌گر مجازی',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const Text(
          'این بخش برای تمرین و شبیه‌سازی طراحی شده است. '
          'ربات می‌تواند در نسخه‌های بعدی با قواعد انتخابی، روی داده‌های واقعی '
          'بازار معامله فرضی انجام دهد.',
        ),
        const Divider(),
        const Text('وضعیت فعلی: آماده‌سازی زیرساخت'),
        const Text('تعداد نمادهای دیده‌بان:'),
        Text('${watchlist.length}'),
        const Text(
          'اجرای خودکار استراتژی و ثبت معاملات فرضی نیازمند تکمیل موتور '
          'استراتژی و داده تاریخی است.',
        ),
      ],
    );
  }

  Widget backtestPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'آزمون و بک‌تست باید استراتژی را روی داده‌های تاریخی اجرا کند و '
        'بازده، افت سرمایه، تعداد معاملات و درصد موفقیت را گزارش دهد. '
        'تا زمانی که تاریخچه معتبر قیمت دریافت نشود، نتیجه ساختگی نمایش داده نمی‌شود.',
      ),
    );
  }

  Widget alertsPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('هشدارهای بازار',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const Text(
          'هشدارهای قیمتی هنگام به‌روزرسانی داده‌های بازار بررسی می‌شوند. '
          'برای دریافت اعلان حتی هنگام بسته بودن برنامه، سرویس اعلان پس‌زمینه لازم است.',
        ),
        const Divider(),
        if (alerts.isEmpty)
          const Text('هنوز هشداری ثبت نشده است.')
        else
          ...alerts.map((a) => Card(
                child: ListTile(
                  title: Text(a.stock.symbol),
                  subtitle: Text(
                    '${a.above ? 'بالاتر از' : 'پایین‌تر از'} ${money(a.target)} ریال',
                  ),
                  trailing: Text(
                    a.triggered ? 'فعال شد' : 'در انتظار',
                    style: TextStyle(
                      color: a.triggered ? Colors.greenAccent : Colors.orange,
                    ),
                  ),
                ),
              )),
      ],
    );
  }

  Widget ipoPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('عرضه اولیه',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          SizedBox(height: 12),
          Text(
            'این بخش برای نمایش عرضه‌های اولیه، تاریخ و زمان، دامنه قیمت، '
            'تعداد قابل تخصیص، وضعیت و یادآوری طراحی شده است.',
          ),
          Divider(),
          Text('در حال حاضر منبع رسمی عرضه اولیه متصل نیست.'),
          SizedBox(height: 8),
          Text(
            'تا زمان دریافت اطلاعیه رسمی، هیچ تاریخ یا قیمت فرضی به‌عنوان '
            'عرضه اولیه قطعی نمایش داده نمی‌شود.',
          ),
        ],
      ),
    );
  }

  Widget realRobotPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, size: 40),
          SizedBox(height: 12),
          Text('ربات بازار واقعی',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          SizedBox(height: 12),
          Text(
            'این بخش غیرفعال است. برنامه سفارش واقعی ارسال نمی‌کند و '
            'به حساب کارگزاری متصل نمی‌شود. امکانات معاملاتی این پروژه '
            'در محیط شبیه‌سازی و آموزشی باقی می‌مانند.',
          ),
        ],
      ),
    );
  }

  Widget settingsPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('تنظیمات و مدیریت داده‌ها',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ListTile(
          leading: const Icon(Icons.timer),
          title: const Text('فاصله به‌روزرسانی'),
          subtitle: const Text('۶۰ ثانیه'),
        ),
        ListTile(
          leading: const Icon(Icons.cloud_sync),
          title: const Text('منبع قیمت'),
          subtitle: const Text('API عمومی TSETMC'),
        ),
        ListTile(
          leading: const Icon(Icons.access_time),
          title: const Text('آخرین بررسی'),
          subtitle: Text(
            lastUpdate == null
                ? 'هنوز به‌روزرسانی نشده'
                : lastUpdate.toString(),
          ),
        ),
        const Divider(),
        const Text(
          'اتصال فعلی به API عمومی است و ممکن است موقتاً قطع شود. '
          'داده قدیمی یا ناموفق نباید داده زنده تلقی شود.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              watchlist.clear();
              holdings.clear();
              alerts.clear();
              virtualCash = 100000000;
              status = 'اطلاعات موقت برنامه پاک شد';
            });
          },
          icon: const Icon(Icons.delete_outline),
          label: const Text('پاک‌کردن اطلاعات موقت و سبد مجازی'),
        ),
      ],
    );
  }

  Widget currentPage() {
    switch (selectedPage) {
      case 0:
        return marketPage();
      case 1:
        return filterPage();
      case 2:
        return technicalPage();
      case 3:
        return fundamentalPage();
      case 4:
        return boardPage();
      case 5:
        return forecastPage();
      case 6:
        return portfolioPage();
      case 7:
        return robotPage();
      case 8:
        return backtestPage();
      case 9:
        return alertsPage();
      case 10:
        return ipoPage();
      case 11:
        return realRobotPage();
      case 12:
        return settingsPage();
      default:
        return marketPage();
    }
  }

  final List<IconData> icons = const [
    Icons.visibility,
    Icons.filter_alt,
    Icons.show_chart,
    Icons.analytics,
    Icons.table_chart,
    Icons.auto_graph,
    Icons.account_balance_wallet,
    Icons.smart_toy,
    Icons.science,
    Icons.notifications,
    Icons.new_releases,
    Icons.lock_outline,
    Icons.settings,
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(pages[selectedPage]),
        actions: [
          IconButton(
            onPressed: refreshMarket,
            icon: const Icon(Icons.refresh),
            tooltip: 'به‌روزرسانی بازار',
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          children: [
            const DrawerHeader(
              child: Center(
                child: Text(
                  'بورس‌یار هوشمند',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            for (int i = 0; i < pages.length; i++)
              ListTile(
                selected: selectedPage == i,
                leading: Icon(icons[i]),
                title: Text(pages[i]),
                onTap: () {
                  setState(() => selectedPage = i);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
      body: currentPage(),
    );
  }
}
