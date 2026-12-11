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

  // اطلاعات حقیقی و حقوقی
  double realBuyVolume = 0;
  double realSellVolume = 0;
  int realBuyCount = 0;
  int realSellCount = 0;

  // قدرت خریدار حقیقی
  double buyerPower = 0;

  // خالص ورود و خروج پول حقیقی
  double netRealMoney = 0;

  // وضعیت اعتبار اطلاعات حقیقی
  bool clientDataAvailable = false;

  // مشخص می‌کند ارزش پول دقیق است یا تخمینی
  bool netRealMoneyEstimated = true;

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
    'Accept': 'application/json, text/plain, */*',
    'Referer': 'https://www.tsetmc.com/',
  };

  static double num(dynamic value) {
    if (value == null) return 0;

    return double.tryParse(
          value.toString().replaceAll(',', '').trim(),
        ) ??
        0;
  }

  static dynamic pick(Map item, List<String> keys) {
    for (final key in keys) {
      if (item[key] != null) return item[key];
    }
    return null;
  }

  static void calculateChange(Stock stock) {
    if (stock.yesterday > 0) {
      stock.change =
          ((stock.closing - stock.yesterday) / stock.yesterday) * 100;
    } else {
      stock.change = 0;
    }
  }

  static Stock? parseNewMarketRow(dynamic item) {
    if (item is! Map) return null;

    final code = (pick(
      item,
      ['insCode', 'InsCode', 'instrumentCode'],
    ) ?? '').toString();

    final symbol = (pick(
      item,
      ['lVal18AFC', 'symbol', 'Symbol'],
    ) ?? '').toString();

    if (code.isEmpty || symbol.isEmpty) return null;

    final stock = Stock(
      symbol: symbol,
      name: (pick(
        item,
        ['lVal30', 'name', 'Name'],
      ) ?? '').toString(),
      code: code,
    );

    stock.last = num(pick(
      item,
      ['pDrCotVal', 'pl', 'lastPrice'],
    ));

    stock.closing = num(pick(
      item,
      ['pClosing', 'pc', 'closingPrice'],
    ));

    stock.yesterday = num(pick(
      item,
      ['priceYesterday', 'py', 'yesterdayPrice'],
    ));

    stock.volume = num(pick(
      item,
      ['qTotTran5J', 'volume'],
    ));

    stock.value = num(pick(
      item,
      ['qTotCap', 'value'],
    ));

    stock.trades = num(pick(
      item,
      ['zTotTran', 'trades'],
    )).toInt();

    calculateChange(stock);
    return stock;
  }

  // دریافت بازار از API جدید
  static Future<List<Stock>> getNewMarketWatch() async {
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
      'withBestLimits': 'true',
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
    ).timeout(const Duration(seconds: 35));

    if (response.statusCode != 200) {
      throw Exception('API جدید: خطای ${response.statusCode}');
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    dynamic rows;

    if (decoded is List) {
      rows = decoded;
    } else if (decoded is Map) {
      rows = decoded['marketwatch'] ??
          decoded['marketWatch'] ??
          decoded['marketWatchData'] ??
          decoded['data'];
    }

    if (rows is! List) {
      throw Exception('ساختار پاسخ API جدید معتبر نیست');
    }

    final result = <Stock>[];
    final seen = <String>{};

    for (final item in rows) {
      final stock = parseNewMarketRow(item);

      if (stock == null || !seen.add(stock.code)) {
        continue;
      }

      result.add(stock);
    }

    if (result.isEmpty) {
      throw Exception('API جدید نمادی برنگرداند');
    }

    return result;
  }

  // دریافت بازار از API قدیمی
  static Future<List<Stock>> getLegacyMarketWatch() async {
    final url = Uri.https(
      'old.tsetmc.com',
      '/tsev2/data/MarketWatchInit.aspx',
      {
        'h': '0',
        'r': '0',
      },
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 50));

    if (response.statusCode != 200) {
      throw Exception(
        'منبع جایگزین: خطای ${response.statusCode}',
      );
    }

    var raw = utf8.decode(
      response.bodyBytes,
      allowMalformed: true,
    ).trim();

    final firstAt = raw.indexOf('@');
    final percent = raw.indexOf('%');

    if (percent >= 0 &&
        firstAt >= 0 &&
        percent < firstAt) {
      raw = raw.substring(percent + 1);
    }

    final parts = raw.split('@');

    if (parts.length < 5) {
      throw Exception('ساختار پاسخ منبع جایگزین معتبر نیست');
    }

    final priceRows = parts[2];

    if (priceRows.trim().isEmpty) {
      throw Exception('منبع جایگزین ردیف قیمت ندارد');
    }

    final result = <Stock>[];
    final seen = <String>{};

    for (final row in priceRows.split(';')) {
      if (row.trim().isEmpty) continue;

      final fields = row.split(',');

      if (fields.length < 14) continue;

      final code = fields[0].trim();
      final symbol = fields[2].trim();
      final name = fields[3].trim();

      if (code.isEmpty ||
          symbol.isEmpty ||
          !RegExp(r'^\d+$').hasMatch(code) ||
          !seen.add(code)) {
        continue;
      }

      final stock = Stock(
        symbol: symbol,
        name: name,
        code: code,
      );

      stock.closing = num(fields[6]);
      stock.last = num(fields[7]);
      stock.trades = num(fields[8]).toInt();
      stock.volume = num(fields[9]);
      stock.value = num(fields[10]);
      stock.yesterday = num(fields[13]);

      calculateChange(stock);
      result.add(stock);
    }

    if (result.isEmpty) {
      throw Exception('منبع جایگزین نماد قابل شناسایی ندارد');
    }

    return result;
  }

  // دریافت کل بازار
  static Future<List<Stock>> getMarketWatch() async {
    try {
      return await getNewMarketWatch();
    } catch (newError) {
      try {
        return await getLegacyMarketWatch();
      } catch (legacyError) {
        throw Exception(
          'دریافت بازار از هر دو منبع ناموفق بود.\n'
          'منبع جدید: $newError\n'
          'منبع جایگزین: $legacyError',
        );
      }
    }
  }

  // دریافت یک‌جای اطلاعات حقیقی و حقوقی کل بازار
  // به جای ارسال درخواست جداگانه برای هر نماد
  static Future<int> updateClientTypeAll(
    List<Stock> stocks,
  ) async {
    final url = Uri.parse(
      '$base/ClientType/GetClientTypeAll',
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 40));

    if (response.statusCode != 200) {
      throw Exception(
        'خطای دریافت اطلاعات حقیقی و حقوقی: ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    dynamic rows;

    if (decoded is List) {
      rows = decoded;
    } else if (decoded is Map) {
      rows = decoded['clientTypeAllDto'] ??
          decoded['clientTypeAll'] ??
          decoded['data'];
    }

    if (rows is! List) {
      throw Exception(
        'ساختار اطلاعات حقیقی و حقوقی معتبر نیست',
      );
    }

    final byCode = <String, Stock>{
      for (final stock in stocks) stock.code: stock,
    };

    int updated = 0;

    for (final item in rows) {
      if (item is! Map) continue;

      final code = (pick(
        item,
        ['insCode', 'ins_code', 'InsCode'],
      ) ?? '').toString();

      final stock = byCode[code];

      if (stock == null) continue;

      final buyVolume = num(pick(
        item,
        ['buy_I_Volume', 'buyIVolume'],
      ));

      final sellVolume = num(pick(
        item,
        ['sell_I_Volume', 'sellIVolume'],
      ));

      final buyCount = num(pick(
        item,
        ['buy_CountI', 'buy_I_Count', 'buyCountI'],
      )).toInt();

      final sellCount = num(pick(
        item,
        ['sell_CountI', 'sell_I_Count', 'sellCountI'],
      )).toInt();

      final buyValueRaw = pick(
        item,
        ['buy_I_Value', 'buyIValue'],
      );

      final sellValueRaw = pick(
        item,
        ['sell_I_Value', 'sellIValue'],
      );

      final hasExactValues =
          buyValueRaw != null && sellValueRaw != null;

      final buyValue = num(buyValueRaw);
      final sellValue = num(sellValueRaw);

      stock.realBuyVolume = buyVolume;
      stock.realSellVolume = sellVolume;
      stock.realBuyCount = buyCount;
      stock.realSellCount = sellCount;

      if (buyCount > 0 &&
          sellCount > 0 &&
          buyVolume > 0 &&
          sellVolume > 0) {
        final averageBuy = buyVolume / buyCount;
        final averageSell = sellVolume / sellCount;

        if (averageSell > 0) {
          stock.buyerPower = averageBuy / averageSell;
        } else {
          stock.buyerPower = 0;
        }
      } else {
        stock.buyerPower = 0;
      }

      if (hasExactValues) {
        stock.netRealMoney = buyValue - sellValue;
        stock.netRealMoneyEstimated = false;
      } else {
        final price = stock.closing > 0
            ? stock.closing
            : stock.last;

        stock.netRealMoney =
            (buyVolume - sellVolume) * price;

        stock.netRealMoneyEstimated = true;
      }

      stock.clientDataAvailable = true;
      updated++;
    }

    return updated;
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

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    if (decoded is! Map ||
        decoded['instrumentSearch'] is! List) {
      throw Exception('ساختار پاسخ جست‌وجو معتبر نیست');
    }

    final rows = decoded['instrumentSearch'] as List;

    return rows.whereType<Map>().map((item) {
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

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    if (decoded is! Map) {
      throw Exception('ساختار اطلاعات قیمت معتبر نیست');
    }

    final data = decoded['closingPriceInfo'] ?? decoded;

    if (data is! Map) {
      throw Exception('اطلاعات قیمت نماد پیدا نشد');
    }

    stock.last = num(data['pDrCotVal']);
    stock.closing = num(data['pClosing']);
    stock.yesterday = num(data['priceYesterday']);
    stock.volume = num(data['qTotTran5J']);
    stock.value = num(data['qTotCap']);
    stock.trades = num(data['zTotTran']).toInt();

    calculateChange(stock);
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
  final marketSearchController = TextEditingController();

  // کنترل‌های فیلترنویسی
  final minChangeController =
      TextEditingController(text: '-100');

  final minVolumeController =
      TextEditingController(text: '0');

  final minValueController =
      TextEditingController(text: '0');

  final minBuyerPowerController =
      TextEditingController(text: '1.5');

  final List<Stock> watchlist = [];
  List<Stock> marketStocks = [];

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

  int selectedPage = 0;

  double virtualCash = 100000000;

  bool loading = false;
  bool firstLoad = true;

  bool onlyPositiveMoney = false;
  bool onlyPositiveChange = false;
  bool requireClientData = false;
  bool useBuyerPowerFilter = false;

  String filterSort = 'buyerPower';

  String status = 'آماده دریافت اطلاعات بازار';
  String clientStatus = 'اطلاعات حقیقی و حقوقی هنوز دریافت نشده است';

  DateTime? lastUpdate;
  Timer? timer;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      refreshMarket();
    });

    timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => refreshMarket(),
    );
  }

  @override
  void dispose() {
    timer?.cancel();

    searchController.dispose();
    marketSearchController.dispose();

    minChangeController.dispose();
    minVolumeController.dispose();
    minValueController.dispose();
    minBuyerPowerController.dispose();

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

  Color moneyFlowColor(double value) {
    if (value > 0) return Colors.greenAccent;
    if (value < 0) return Colors.redAccent;
    return Colors.grey;
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // انتقال اطلاعات جدید حقیقی و حقوقی به دیده‌بان شخصی
  void copyClientData(Stock source, Stock destination) {
    destination.realBuyVolume = source.realBuyVolume;
    destination.realSellVolume = source.realSellVolume;
    destination.realBuyCount = source.realBuyCount;
    destination.realSellCount = source.realSellCount;
    destination.buyerPower = source.buyerPower;
    destination.netRealMoney = source.netRealMoney;
    destination.clientDataAvailable =
        source.clientDataAvailable;
    destination.netRealMoneyEstimated =
        source.netRealMoneyEstimated;
  }

  Future<void> refreshMarket() async {
    if (loading) return;

    setState(() {
      loading = true;
      status = 'در حال دریافت اطلاعات کل بازار...';
    });

    try {
      final freshMarket = await MarketApi.getMarketWatch();

      String newClientStatus =
          'اطلاعات حقیقی و حقوقی در دسترس نیست';

      int clientCount = 0;

      try {
        clientCount =
            await MarketApi.updateClientTypeAll(freshMarket);

        newClientStatus =
            'اطلاعات حقیقی و حقوقی برای $clientCount نماد دریافت شد';
      } catch (e) {
        newClientStatus =
            'دریافت اطلاعات حقیقی و حقوقی ناموفق بود';
      }

      final marketByCode = {
        for (final stock in freshMarket) stock.code: stock,
      };

      for (final stock in watchlist) {
        final fresh = marketByCode[stock.code];

        if (fresh != null) {
          stock.last = fresh.last;
          stock.closing = fresh.closing;
          stock.yesterday = fresh.yesterday;
          stock.change = fresh.change;
          stock.volume = fresh.volume;
          stock.value = fresh.value;
          stock.trades = fresh.trades;
          stock.error = null;

          copyClientData(fresh, stock);
        } else {
          try {
            await MarketApi.update(stock);
          } catch (_) {
            stock.error = 'دریافت اطلاعات ناموفق';
          }
        }
      }

      if (!mounted) return;

      setState(() {
        marketStocks = freshMarket;
        firstLoad = false;
        lastUpdate = DateTime.now();
        clientStatus = newClientStatus;

        status =
            'دریافت ${marketStocks.length} نماد انجام شد'
            ' | داده حقیقی: $clientCount نماد';
      });

      checkAlerts();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        status = 'خطا در دریافت بازار: $e';
      });
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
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
        showMessage('نمادی پیدا نشد');
        return;
      }

      final stock = results.first;

      if (watchlist.any((s) => s.code == stock.code)) {
        showMessage(
          'این نماد قبلاً به دیده‌بان شخصی اضافه شده است',
        );
        return;
      }

      Stock? marketStock;

      for (final item in marketStocks) {
        if (item.code == stock.code) {
          marketStock = item;
          break;
        }
      }

      if (marketStock != null) {
        watchlist.add(marketStock);
      } else {
        await MarketApi.update(stock);
        watchlist.add(stock);
      }

      if (!mounted) return;

      setState(() {
        searchController.clear();
        status = 'نماد به دیده‌بان شخصی اضافه شد';
      });
    } catch (e) {
      showMessage('خطا در جست‌وجو: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void addToWatchlist(Stock stock) {
    if (watchlist.any((s) => s.code == stock.code)) {
      showMessage('این نماد قبلاً اضافه شده است');
      return;
    }

    setState(() {
      watchlist.add(stock);
    });

    showMessage('${stock.symbol} به دیده‌بان شخصی اضافه شد');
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

      final existing =
          holdings.where((h) => h.stock.code == stock.code);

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

      if (holding.quantity == 0) {
        holdings.remove(holding);
      }
    });

    showMessage('فروش مجازی ثبت شد');
  }

  void showQuantityDialog(
    Stock stock, {
    required bool isBuy,
    VirtualHolding? holding,
  }) {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isBuy
              ? 'خرید مجازی ${stock.symbol}'
              : 'فروش مجازی ${stock.symbol}',
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'تعداد سهم',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final quantity =
                  int.tryParse(controller.text) ?? 0;

              if (isBuy) {
                buyVirtual(stock, quantity);
              } else if (holding != null) {
                sellVirtual(holding, quantity);
              }

              Navigator.pop(dialogContext);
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
                title: Text(
                  above
                      ? 'هشدار در رسیدن به بالاتر'
                      : 'هشدار در رسیدن به پایین‌تر',
                ),
                onChanged: (v) =>
                    setDialogState(() => above = v),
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
                final target =
                    double.tryParse(controller.text);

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

  Widget stockCard(
    Stock stock, {
    bool fromMarket = false,
  }) {
    return Card(
      child: ListTile(
        title: Text('${stock.symbol}  ${stock.name}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'آخرین معامله: ${money(stock.last)} ریال',
            ),
            Text(
              'قیمت پایانی: ${money(stock.closing)} ریال',
            ),
            Text('حجم: ${money(stock.volume)}'),
            Text(
              'ارزش معاملات: ${money(stock.value)} ریال',
            ),
            Text('تعداد معاملات: ${stock.trades}'),
            if (stock.clientDataAvailable) ...[
              Text(
                'قدرت خریدار حقیقی: '
                '${stock.buyerPower.toStringAsFixed(2)}',
              ),
              Text(
                '${stock.netRealMoney >= 0 ? 'ورود پول حقیقی' : 'خروج پول حقیقی'}: '
                '${money(stock.netRealMoney.abs())} ریال'
                '${stock.netRealMoneyEstimated ? ' (تخمینی)' : ''}',
                style: TextStyle(
                  color: moneyFlowColor(stock.netRealMoney),
                ),
              ),
            ],
            if (stock.error != null)
              Text(
                stock.error!,
                style: const TextStyle(color: Colors.red),
              ),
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
                  } else if (value == 'add') {
                    addToWatchlist(stock);
                  } else if (value == 'remove') {
                    setState(() => watchlist.remove(stock));
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'buy',
                    child: Text('خرید مجازی'),
                  ),
                  const PopupMenuItem(
                    value: 'alert',
                    child: Text('ساخت هشدار'),
                  ),
                  if (fromMarket)
                    const PopupMenuItem(
                      value: 'add',
                      child: Text('افزودن به دیده‌بان شخصی'),
                    ),
                  if (!fromMarket)
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('حذف از دیده‌بان شخصی'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget marketPage() {
    final query =
        marketSearchController.text.trim().toLowerCase();

    final visibleStocks = marketStocks.where((stock) {
      return query.isEmpty ||
          stock.symbol.toLowerCase().contains(query) ||
          stock.name.toLowerCase().contains(query);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: TextField(
            controller: marketSearchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'جست‌وجو در کل بازار',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: () {
                  marketSearchController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.clear),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'کل بازار: ${marketStocks.length} نماد | '
                  'نتیجه: ${visibleStocks.length}',
                ),
              ),
              IconButton(
                onPressed: loading ? null : refreshMarket,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(status),
              Text(
                clientStatus,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            controller: searchController,
            onSubmitted: (_) => addStock(),
            decoration: InputDecoration(
              hintText: 'افزودن نماد به دیده‌بان شخصی',
              prefixIcon: const Icon(Icons.add),
              suffixIcon: IconButton(
                onPressed: loading ? null : addStock,
                icon: const Icon(Icons.search),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: visibleStocks.isEmpty
              ? Center(
                  child: Text(
                    firstLoad
                        ? 'در انتظار دریافت اطلاعات بازار...'
                        : 'نمادی برای نمایش وجود ندارد. دریافت بازار را دوباره امتحان کن.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.builder(
                  itemCount: visibleStocks.length,
                  itemBuilder: (context, index) {
                    return stockCard(
                      visibleStocks[index],
                      fromMarket: true,
                    );
                  },
                ),
        ),
      ],
    );
  }

  // فیلتر واقعی روی کل نمادهای بازار
  Widget filterPage() {
    final minChange =
        double.tryParse(minChangeController.text) ?? -100;

    final minVolume =
        double.tryParse(minVolumeController.text) ?? 0;

    final minValue =
        double.tryParse(minValueController.text) ?? 0;

    final minBuyerPower =
        double.tryParse(minBuyerPowerController.text) ?? 1.5;

    final filtered = marketStocks.where((stock) {
      if (stock.change < minChange) return false;

      if (stock.volume < minVolume) return false;

      if (stock.value < minValue) return false;

      if (onlyPositiveChange && stock.change <= 0) {
        return false;
      }

      if (requireClientData &&
          !stock.clientDataAvailable) {
        return false;
      }

      if (useBuyerPowerFilter) {
        if (!stock.clientDataAvailable) return false;

        if (stock.buyerPower < minBuyerPower) {
          return false;
        }
      }

      if (onlyPositiveMoney) {
        if (!stock.clientDataAvailable) return false;

        if (stock.netRealMoney <= 0) return false;
      }

      return true;
    }).toList();

    if (filterSort == 'buyerPower') {
      filtered.sort(
        (a, b) => b.buyerPower.compareTo(a.buyerPower),
      );
    } else if (filterSort == 'money') {
      filtered.sort(
        (a, b) => b.netRealMoney.compareTo(a.netRealMoney),
      );
    } else if (filterSort == 'value') {
      filtered.sort(
        (a, b) => b.value.compareTo(a.value),
      );
    } else if (filterSort == 'volume') {
      filtered.sort(
        (a, b) => b.volume.compareTo(a.volume),
      );
    } else if (filterSort == 'change') {
      filtered.sort(
        (a, b) => b.change.compareTo(a.change),
      );
    }

    final clientCount = marketStocks
        .where((s) => s.clientDataAvailable)
        .length;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'غربالگری هوشمند کل بازار',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text('تعداد کل نمادها: ${marketStocks.length}'),
        Text('نمادهای دارای اطلاعات حقیقی: $clientCount'),
        Text('تعداد نتایج فیلتر: ${filtered.length}'),
        Text(status),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('به‌روزرسانی اطلاعات بازار'),
        ),
        const Divider(),

        const Text(
          'شرایط فیلتر',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 8),

        TextField(
          controller: minChangeController,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'حداقل تغییر قیمت به درصد',
            helperText: 'برای مثال ۲ یعنی نمادهای با رشد حداقل ۲ درصد',
            border: OutlineInputBorder(),
          ),
        ),

        const SizedBox(height: 10),

        TextField(
          controller: minVolumeController,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'حداقل حجم معاملات',
            border: OutlineInputBorder(),
          ),
        ),

        const SizedBox(height: 10),

        TextField(
          controller: minValueController,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'حداقل ارزش معاملات به ریال',
            border: OutlineInputBorder(),
          ),
        ),

        const SizedBox(height: 10),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('فقط نمادهای مثبت'),
          value: onlyPositiveChange,
          onChanged: (value) {
            setState(() => onlyPositiveChange = value);
          },
        ),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('فقط نمادهای دارای ورود پول حقیقی'),
          subtitle: const Text(
            'نمادهایی که خالص خرید حقیقی آن‌ها مثبت است',
          ),
          value: onlyPositiveMoney,
          onChanged: (value) {
            setState(() => onlyPositiveMoney = value);
          },
        ),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('فقط نمادهای دارای داده حقیقی'),
          value: requireClientData,
          onChanged: (value) {
            setState(() => requireClientData = value);
          },
        ),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('اعمال حداقل قدرت خریدار'),
          value: useBuyerPowerFilter,
          onChanged: (value) {
            setState(() => useBuyerPowerFilter = value);
          },
        ),

        if (useBuyerPowerFilter)
          TextField(
            controller: minBuyerPowerController,
            keyboardType:
                const TextInputType.numberWithOptions(
              decimal: true,
            ),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'حداقل قدرت خریدار',
              helperText:
                  'برای مثال ۱٫۵ یعنی سرانه خرید حقیقی حداقل ۱٫۵ برابر سرانه فروش باشد',
              border: OutlineInputBorder(),
            ),
          ),

        const SizedBox(height: 10),

        DropdownButtonFormField<String>(
          value: filterSort,
          decoration: const InputDecoration(
            labelText: 'مرتب‌سازی نتایج',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: 'buyerPower',
              child: Text('بیشترین قدرت خریدار'),
            ),
            DropdownMenuItem(
              value: 'money',
              child: Text('بیشترین خالص ورود پول حقیقی'),
            ),
            DropdownMenuItem(
              value: 'value',
              child: Text('بیشترین ارزش معاملات'),
            ),
            DropdownMenuItem(
              value: 'volume',
              child: Text('بیشترین حجم معاملات'),
            ),
            DropdownMenuItem(
              value: 'change',
              child: Text('بیشترین درصد تغییر'),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => filterSort = value);
            }
          },
        ),

        const SizedBox(height: 12),

        FilledButton.icon(
          onPressed: () => setState(() {}),
          icon: const Icon(Icons.filter_alt),
          label: const Text('اجرای فیلتر'),
        ),

        const Divider(),

        Text(
          'نتایج غربالگری: ${filtered.length} نماد',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),

        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'با شرایط انتخاب‌شده نمادی پیدا نشد. '
              'شرایط فیلتر را تغییر بده یا اطلاعات بازار را به‌روزرسانی کن.',
            ),
          )
        else
          ...filtered.take(100).map((stock) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            stock.symbol,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                        ),
                        Text(
                          '${stock.change.toStringAsFixed(2)}٪',
                          style: TextStyle(
                            color: changeColor(stock.change),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'قیمت پایانی: ${money(stock.closing)} ریال',
                    ),
                    Text(
                      'حجم: ${money(stock.volume)} | '
                      'ارزش: ${money(stock.value)} ریال',
                    ),
                    if (stock.clientDataAvailable) ...[
                      Text(
                        'قدرت خریدار حقیقی: '
                        '${stock.buyerPower.toStringAsFixed(2)}',
                      ),
                      Text(
                        '${stock.netRealMoney >= 0 ? 'ورود پول حقیقی' : 'خروج پول حقیقی'}: '
                        '${money(stock.netRealMoney.abs())} ریال'
                        '${stock.netRealMoneyEstimated ? ' (تخمینی)' : ''}',
                        style: TextStyle(
                          color: moneyFlowColor(
                            stock.netRealMoney,
                          ),
                        ),
                      ),
                    ] else
                      const Text(
                        'اطلاعات حقیقی و حقوقی موجود نیست',
                        style: TextStyle(color: Colors.orange),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => addToWatchlist(stock),
                        icon: const Icon(Icons.add),
                        label: const Text('افزودن به دیده‌بان'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

        if (filtered.length > 100)
          Text(
            'برای جلوگیری از کندشدن برنامه، ۱۰۰ نتیجه اول نمایش داده شده است. '
            'تعداد کل نتایج: ${filtered.length}',
          ),

        const SizedBox(height: 12),

        const Text(
          'توجه: قدرت خریدار از نسبت سرانه خرید حقیقی به سرانه فروش حقیقی محاسبه می‌شود. '
          'اگر ارزش خرید و فروش حقیقی در پاسخ منبع موجود نباشد، ورود و خروج پول '
          'با ضرب اختلاف حجم خرید و فروش حقیقی در قیمت پایانی برآورد می‌شود '
          'و به‌عنوان مقدار تخمینی نمایش داده می‌شود.',
        ),
      ],
    );
  }

  Widget technicalPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'تحلیل تکنیکال',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const Text(
          'برای محاسبه دقیق RSI، MACD و میانگین‌های متحرک، '
          'تاریخچه قیمت روزانه یا لحظه‌ای لازم است. '
          'در حال حاضر داده تاریخی به این برنامه متصل نیست؛ '
          'بنابراین سیگنال ساختگی تولید نمی‌شود.',
        ),
        const Divider(),
        ...watchlist.map((s) => Card(
              child: ListTile(
                title: Text(s.symbol),
                subtitle: Text(
                  'قیمت پایانی: ${money(s.closing)} ریال',
                ),
                trailing: Text(
                  '${s.change.toStringAsFixed(2)}٪',
                  style: TextStyle(
                    color: changeColor(s.change),
                  ),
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
        'EPS و نسبت‌های ارزش‌گذاری است. این اطلاعات باید از صورت‌های مالی '
        'و گزارش‌های رسمی دریافت شوند. منبع بنیادی هنوز متصل نیست.',
      ),
    );
  }

  // تابلوخوانی بر اساس اطلاعات حقیقی و حقوقی دریافت‌شده
  Widget boardPage() {
    final available = marketStocks
        .where((s) => s.clientDataAvailable)
        .toList();

    final byPower = [...available]
      ..sort(
        (a, b) => b.buyerPower.compareTo(a.buyerPower),
      );

    final byMoney = [...available]
      ..sort(
        (a, b) => b.netRealMoney.compareTo(a.netRealMoney),
      );

    final positiveMoney =
        available.where((s) => s.netRealMoney > 0).length;

    final negativeMoney =
        available.where((s) => s.netRealMoney < 0).length;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'تابلوخوانی حقیقی و حقوقی',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),

        Text('تعداد کل نمادهای بازار: ${marketStocks.length}'),

        Text(
          'نمادهای دارای اطلاعات حقیقی: ${available.length}',
        ),

        Text('نمادهای دارای ورود پول حقیقی: $positiveMoney'),

        Text('نمادهای دارای خروج پول حقیقی: $negativeMoney'),

        const SizedBox(height: 8),

        Text(clientStatus),

        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('به‌روزرسانی اطلاعات تابلو'),
        ),

        const Divider(),

        const Text(
          'بیشترین قدرت خریدار حقیقی',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),

        if (byPower.isEmpty)
          const Text(
            'اطلاعات حقیقی و حقوقی هنوز دریافت نشده است.',
          )
        else
          ...byPower.take(30).map((s) => Card(
                child: ListTile(
                  title: Text(s.symbol),
                  subtitle: Text(
                    'سرانه خرید: ${money(s.realBuyCount > 0 ? s.realBuyVolume / s.realBuyCount : 0)} سهم\n'
                    'سرانه فروش: ${money(s.realSellCount > 0 ? s.realSellVolume / s.realSellCount : 0)} سهم',
                  ),
                  isThreeLine: true,
                  trailing: Text(
                    s.buyerPower.toStringAsFixed(2),
                    style: TextStyle(
                      color: s.buyerPower >= 1
                          ? Colors.greenAccent
                          : Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              )),

        const Divider(),

        const Text(
          'بیشترین خالص ورود پول حقیقی',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),

        if (byMoney.isEmpty)
          const Text('اطلاعاتی برای نمایش وجود ندارد.')
        else
          ...byMoney.take(30).map((s) => Card(
                child: ListTile(
                  title: Text(s.symbol),
                  subtitle: Text(
                    '${s.netRealMoneyEstimated ? 'مقدار تخمینی' : 'مقدار محاسبه‌شده از ارزش معاملات'}',
                  ),
                  trailing: Text(
                    '${money(s.netRealMoney)} ریال',
                    style: TextStyle(
                      color: moneyFlowColor(s.netRealMoney),
                    ),
                  ),
                ),
              )),

        const Divider(),

        const Text(
          'راهنمای تابلوخوانی:\n'
          'قدرت خریدار بالاتر از ۱ یعنی سرانه خرید حقیقی از سرانه فروش حقیقی بیشتر است.\n'
          'قدرت کمتر از ۱ یعنی سرانه فروش حقیقی بیشتر است.\n'
          'ورود پول مثبت به معنی بیشتر بودن خرید حقیقی نسبت به فروش حقیقی است.\n'
          'این اعداد به‌تنهایی معیار قطعی تصمیم‌گیری نیستند.',
        ),
      ],
    );
  }

  Widget forecastPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'بخش پیش‌بینی بازار می‌تواند روند شاخص‌ها، ارزش معاملات، '
        'عرضه و تقاضا و رفتار نمادها را بررسی کند. '
        'فعلاً پیش‌بینی عددی یا سیگنال خرید و فروش تولید نمی‌شود.',
      ),
    );
  }

  double get portfolioValue => holdings.fold(
        0,
        (sum, h) => sum + h.quantity * h.stock.last,
      );

  Widget portfolioPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'سبد مجازی',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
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
            trailing: Text(
              '${money(virtualCash + portfolioValue)} ریال',
            ),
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
        const Text(
          'تمام معاملات این بخش فرضی هستند و سفارشی به بازار واقعی ارسال نمی‌کنند.',
        ),
      ],
    );
  }

  Widget robotPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'ربات معامله‌گر مجازی',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const Text(
          'این بخش برای تمرین و شبیه‌سازی طراحی شده است. '
          'اجرای استراتژی‌ها باید فقط روی داده‌های بازار و معاملات فرضی باشد.',
        ),
        const Divider(),
        Text('تعداد نمادهای کل بازار: ${marketStocks.length}'),
        Text('تعداد نمادهای دیده‌بان شخصی: ${watchlist.length}'),
        const Text('وضعیت: آماده‌سازی موتور شبیه‌سازی'),
      ],
    );
  }

  Widget backtestPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'آزمون و بک‌تست به داده تاریخی معتبر نیاز دارد. '
        'پس از اتصال تاریخچه قیمت، بازده، افت سرمایه، تعداد معاملات '
        'و درصد موفقیت استراتژی محاسبه خواهد شد.',
      ),
    );
  }

  Widget alertsPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'هشدارهای بازار',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const Text(
          'هشدارها هنگام دریافت اطلاعات جدید بررسی می‌شوند. '
          'برای اعلان در زمان بسته بودن برنامه، سرویس اعلان پس‌زمینه لازم است.',
        ),
        const Divider(),
        if (alerts.isEmpty)
          const Text('هنوز هشداری ثبت نشده است.')
        else
          ...alerts.map((a) => Card(
                child: ListTile(
                  title: Text(a.stock.symbol),
                  subtitle: Text(
                    '${a.above ? 'بالاتر از' : 'پایین‌تر از'} '
                    '${money(a.target)} ریال',
                  ),
                  trailing: Text(
                    a.triggered ? 'فعال شد' : 'در انتظار',
                    style: TextStyle(
                      color: a.triggered
                          ? Colors.greenAccent
                          : Colors.orange,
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
      child: Text(
        'بخش عرضه اولیه برای نمایش اطلاعیه‌های رسمی، تاریخ، دامنه قیمت، '
        'تعداد قابل تخصیص و یادآوری طراحی شده است. '
        'منبع رسمی عرضه اولیه هنوز متصل نیست.',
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
          Text(
            'ربات بازار واقعی',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 12),
          Text(
            'این بخش غیرفعال است. برنامه سفارش واقعی ارسال نمی‌کند '
            'و به حساب کارگزاری متصل نمی‌شود. '
            'معاملات این پروژه در محیط آموزشی و شبیه‌سازی باقی می‌مانند.',
          ),
        ],
      ),
    );
  }

  Widget settingsPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'تنظیمات و مدیریت داده‌ها',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.timer),
          title: const Text('فاصله به‌روزرسانی'),
          subtitle: const Text('۶۰ ثانیه'),
        ),
        ListTile(
          leading: const Icon(Icons.cloud_sync),
          title: const Text('منبع قیمت'),
          subtitle: const Text(
            'API عمومی TSETMC با منبع جایگزین',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.people),
          title: const Text('منبع اطلاعات حقیقی و حقوقی'),
          subtitle: const Text(
            'TSETMC - ClientType/GetClientTypeAll',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.storage),
          title: const Text('تعداد نمادهای دریافت‌شده'),
          subtitle: Text('${marketStocks.length}'),
        ),
        ListTile(
          leading: const Icon(Icons.people_alt),
          title: const Text('نمادهای دارای داده حقیقی'),
          subtitle: Text(
            '${marketStocks.where((s) => s.clientDataAvailable).length}',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.access_time),
          title: const Text('آخرین به‌روزرسانی'),
          subtitle: Text(
            lastUpdate == null
                ? 'هنوز به‌روزرسانی نشده'
                : lastUpdate.toString(),
          ),
        ),
        const Divider(),
        const Text(
          'اطلاعات بازار از منابع عمومی دریافت می‌شود. '
          'در صورت قطع ارتباط، اطلاعات قبلی نباید زنده تلقی شوند.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('دریافت مجدد کل بازار'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              watchlist.clear();
              holdings.clear();
              alerts.clear();
              virtualCash = 100000000;
              status = 'اطلاعات موقت پاک شد';
            });
          },
          icon: const Icon(Icons.delete_outline),
          label: const Text(
            'پاک‌کردن دیده‌بان شخصی و سبد مجازی',
          ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(pages[selectedPage]),
        actions: [
          IconButton(
            onPressed: loading ? null : refreshMarket,
            icon: const Icon(Icons.refresh),
            tooltip: 'به‌روزرسانی کل بازار',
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
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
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
