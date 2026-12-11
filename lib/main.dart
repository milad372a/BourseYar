
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

// ============================================================
// مدل نماد
// ============================================================

class Stock {
  // نماد و نام باید قابل به‌روزرسانی باشند.
  String symbol;
  String name;
  final String code;

  double last = 0;
  double closing = 0;
  double yesterday = 0;
  double change = 0;
  double volume = 0;
  double value = 0;
  int trades = 0;

  double realBuyVolume = 0;
  double realSellVolume = 0;
  int realBuyCount = 0;
  int realSellCount = 0;

  double buyerPower = 0;
  double netRealMoney = 0;

  bool clientDataAvailable = false;
  bool netRealMoneyEstimated = true;

  String? error;

  Stock({
    required this.symbol,
    required this.name,
    required this.code,
  });

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'name': name,
        'code': code,
        'last': last,
        'closing': closing,
        'yesterday': yesterday,
        'change': change,
        'volume': volume,
        'value': value,
        'trades': trades,
      };

  factory Stock.fromJson(Map<String, dynamic> j) {
    final s = Stock(
      symbol: '${j['symbol'] ?? ''}',
      name: '${j['name'] ?? ''}',
      code: '${j['code'] ?? ''}',
    );

    s.last = (j['last'] as num?)?.toDouble() ?? 0;
    s.closing = (j['closing'] as num?)?.toDouble() ?? 0;
    s.yesterday = (j['yesterday'] as num?)?.toDouble() ?? 0;
    s.change = (j['change'] as num?)?.toDouble() ?? 0;
    s.volume = (j['volume'] as num?)?.toDouble() ?? 0;
    s.value = (j['value'] as num?)?.toDouble() ?? 0;
    s.trades = (j['trades'] as num?)?.toInt() ?? 0;

    return s;
  }
}

// ============================================================
// API بازار
// ============================================================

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

  static void calculateChange(Stock s) {
    s.change = s.yesterday > 0
        ? ((s.closing - s.yesterday) / s.yesterday) * 100
        : 0;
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

    final s = Stock(
      symbol: symbol,
      name: (pick(item, ['lVal30', 'name', 'Name']) ?? '')
          .toString(),
      code: code,
    );

    s.last = num(pick(item, ['pDrCotVal', 'pl', 'lastPrice']));
    s.closing = num(pick(item, ['pClosing', 'pc', 'closingPrice']));
    s.yesterday = num(pick(item, ['priceYesterday', 'py']));
    s.volume = num(pick(item, ['qTotTran5J', 'volume']));
    s.value = num(pick(item, ['qTotCap', 'value']));
    s.trades = num(pick(item, ['zTotTran', 'trades'])).toInt();

    calculateChange(s);
    return s;
  }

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
      throw Exception('خطای API جدید: ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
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
      throw Exception('ساختار پاسخ بازار معتبر نیست');
    }

    final result = <Stock>[];
    final seen = <String>{};

    for (final item in rows) {
      final s = parseNewMarketRow(item);
      if (s == null || !seen.add(s.code)) continue;
      result.add(s);
    }

    if (result.isEmpty) {
      throw Exception('نمادی از API جدید دریافت نشد');
    }

    return result;
  }

  static Future<List<Stock>> getLegacyMarketWatch() async {
    final url = Uri.https(
      'old.tsetmc.com',
      '/tsev2/data/MarketWatchInit.aspx',
      {'h': '0', 'r': '0'},
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 50));

    if (response.statusCode != 200) {
      throw Exception('خطای منبع جایگزین: ${response.statusCode}');
    }

    var raw = utf8.decode(
      response.bodyBytes,
      allowMalformed: true,
    ).trim();

    final firstAt = raw.indexOf('@');
    final percent = raw.indexOf('%');

    if (percent >= 0 && firstAt >= 0 && percent < firstAt) {
      raw = raw.substring(percent + 1);
    }

    final parts = raw.split('@');

    if (parts.length < 5) {
      throw Exception('ساختار منبع جایگزین معتبر نیست');
    }

    final result = <Stock>[];
    final seen = <String>{};

    for (final row in parts[2].split(';')) {
      if (row.trim().isEmpty) continue;

      final f = row.split(',');
      if (f.length < 14) continue;

      final code = f[0].trim();
      final symbol = f[2].trim();

      if (code.isEmpty ||
          symbol.isEmpty ||
          !RegExp(r'^\d+$').hasMatch(code) ||
          !seen.add(code)) {
        continue;
      }

      final s = Stock(
        symbol: symbol,
        name: f[3].trim(),
        code: code,
      );

      s.closing = num(f[6]);
      s.last = num(f[7]);
      s.trades = num(f[8]).toInt();
      s.volume = num(f[9]);
      s.value = num(f[10]);
      s.yesterday = num(f[13]);

      calculateChange(s);
      result.add(s);
    }

    if (result.isEmpty) {
      throw Exception('نمادی از منبع جایگزین شناسایی نشد');
    }

    return result;
  }

  static Future<List<Stock>> getMarketWatch() async {
    try {
      return await getNewMarketWatch();
    } catch (e1) {
      try {
        return await getLegacyMarketWatch();
      } catch (e2) {
        throw Exception(
          'دریافت بازار ناموفق بود.\n'
          'منبع جدید: $e1\n'
          'منبع جایگزین: $e2',
        );
      }
    }
  }

  static Future<int> updateClientTypeAll(
    List<Stock> stocks,
  ) async {
    final url = Uri.parse('$base/ClientType/GetClientTypeAll');

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 40));

    if (response.statusCode != 200) {
      throw Exception('خطای اطلاعات حقیقی و حقوقی');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    dynamic rows;

    if (decoded is List) {
      rows = decoded;
    } else if (decoded is Map) {
      rows = decoded['clientTypeAllDto'] ??
          decoded['clientTypeAll'] ??
          decoded['data'];
    }

    if (rows is! List) {
      throw Exception('ساختار اطلاعات حقیقی معتبر نیست');
    }

    final byCode = {
      for (final s in stocks) s.code: s,
    };

    int updated = 0;

    for (final item in rows) {
      if (item is! Map) continue;

      final code = (pick(
        item,
        ['insCode', 'ins_code', 'InsCode'],
      ) ?? '').toString();

      final s = byCode[code];
      if (s == null) continue;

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

      final buyRaw = pick(item, ['buy_I_Value', 'buyIValue']);
      final sellRaw = pick(item, ['sell_I_Value', 'sellIValue']);

      s.realBuyVolume = buyVolume;
      s.realSellVolume = sellVolume;
      s.realBuyCount = buyCount;
      s.realSellCount = sellCount;

      if (buyCount > 0 &&
          sellCount > 0 &&
          buyVolume > 0 &&
          sellVolume > 0) {
        final averageBuy = buyVolume / buyCount;
        final averageSell = sellVolume / sellCount;
        s.buyerPower =
            averageSell > 0 ? averageBuy / averageSell : 0;
      } else {
        s.buyerPower = 0;
      }

      if (buyRaw != null && sellRaw != null) {
        s.netRealMoney = num(buyRaw) - num(sellRaw);
        s.netRealMoneyEstimated = false;
      } else {
        final price = s.closing > 0 ? s.closing : s.last;
        s.netRealMoney = (buyVolume - sellVolume) * price;
        s.netRealMoneyEstimated = true;
      }

      s.clientDataAvailable = true;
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

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));

    if (decoded is! Map ||
        decoded['instrumentSearch'] is! List) {
      throw Exception('پاسخ جست‌وجو معتبر نیست');
    }

    return (decoded['instrumentSearch'] as List)
        .whereType<Map>()
        .map((item) => Stock(
              symbol: '${item['lVal18AFC'] ?? ''}',
              name: '${item['lVal30'] ?? ''}',
              code: '${item['insCode'] ?? ''}',
            ))
        .where((s) => s.code.isNotEmpty && s.symbol.isNotEmpty)
        .toList();
  }

  static Future<void> update(Stock s) async {
    final url = Uri.parse(
      '$base/ClosingPrice/GetClosingPriceInfo/${s.code}',
    );

    final response = await http.get(
      url,
      headers: headers,
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('دریافت قیمت ناموفق بود');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));

    if (decoded is! Map) {
      throw Exception('پاسخ قیمت معتبر نیست');
    }

    final data = decoded['closingPriceInfo'] ?? decoded;

    if (data is! Map) {
      throw Exception('اطلاعات قیمت پیدا نشد');
    }

    s.last = num(data['pDrCotVal']);
    s.closing = num(data['pClosing']);
    s.yesterday = num(data['priceYesterday']);
    s.volume = num(data['qTotTran5J']);
    s.value = num(data['qTotCap']);
    s.trades = num(data['zTotTran']).toInt();

    calculateChange(s);
    s.error = null;
  }
}

// ============================================================
// تاریخچه و اندیکاتورها
// ============================================================

class PricePoint {
  final int time;
  final double price;

  PricePoint(this.time, this.price);

  Map<String, dynamic> toJson() => {
        'time': time,
        'price': price,
      };

  factory PricePoint.fromJson(Map<String, dynamic> j) {
    return PricePoint(
      (j['time'] as num).toInt(),
      (j['price'] as num).toDouble(),
    );
  }
}

class Indicators {
  static double? average(List<double> values, int period) {
    if (values.length < period) return null;
    final part = values.sublist(values.length - period);
    return part.reduce((a, b) => a + b) / period;
  }

  static double? rsi(List<double> values, {int period = 14}) {
    if (values.length <= period) return null;

    double gains = 0;
    double losses = 0;

    for (int i = values.length - period; i < values.length; i++) {
      final diff = values[i] - values[i - 1];
      if (diff > 0) {
        gains += diff;
      } else {
        losses += diff.abs();
      }
    }

    final avgGain = gains / period;
    final avgLoss = losses / period;

    if (avgLoss == 0) return 100;
    final rs = avgGain / avgLoss;
    return 100 - (100 / (1 + rs));
  }

  static List<double> emaSeries(List<double> values, int period) {
    if (values.isEmpty) return [];

    final multiplier = 2 / (period + 1);
    double ema = values.first;
    final result = <double>[ema];

    for (int i = 1; i < values.length; i++) {
      ema = (values[i] - ema) * multiplier + ema;
      result.add(ema);
    }

    return result;
  }

  static double? macd(List<double> values) {
    if (values.length < 26) return null;
    final ema12 = emaSeries(values, 12);
    final ema26 = emaSeries(values, 26);
    return ema12.last - ema26.last;
  }
}

// ============================================================
// مدل سبد مجازی، هشدار و معامله
// ============================================================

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
  bool triggered;

  PriceAlert({
    required this.stock,
    required this.target,
    required this.above,
    this.triggered = false,
  });
}

class TradeRecord {
  final String symbol;
  final String side;
  final int quantity;
  final double price;
  final int time;
  final double profit;

  TradeRecord({
    required this.symbol,
    required this.side,
    required this.quantity,
    required this.price,
    required this.time,
    this.profit = 0,
  });

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'side': side,
        'quantity': quantity,
        'price': price,
        'time': time,
        'profit': profit,
      };

  factory TradeRecord.fromJson(Map<String, dynamic> j) {
    return TradeRecord(
      symbol: '${j['symbol']}',
      side: '${j['side']}',
      quantity: (j['quantity'] as num).toInt(),
      price: (j['price'] as num).toDouble(),
      time: (j['time'] as num).toInt(),
      profit: (j['profit'] as num?)?.toDouble() ?? 0,
    );
  }
}

// ============================================================
// صفحه اصلی
// ============================================================

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final searchController = TextEditingController();
  final marketSearchController = TextEditingController();

  final minChangeController = TextEditingController(text: '-100');
  final minVolumeController = TextEditingController(text: '0');
  final minValueController = TextEditingController(text: '0');
  final minBuyerPowerController = TextEditingController(text: '1.5');

  final watchlist = <Stock>[];
  final holdings = <VirtualHolding>[];
  final alerts = <PriceAlert>[];
  final trades = <TradeRecord>[];

  List<Stock> marketStocks = [];
  final Map<String, List<PricePoint>> history = {};

  final pages = const [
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

  final icons = const [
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
  bool restoring = true;

  bool onlyPositiveMoney = false;
  bool onlyPositiveChange = false;
  bool requireClientData = false;
  bool useBuyerPowerFilter = false;

  bool robotEnabled = false;
  double robotMinPower = 1.5;
  double robotStopLoss = 5;
  double robotTakeProfit = 10;
  int robotQuantity = 10;
  final Set<String> robotPositions = {};

  String filterSort = 'buyerPower';

  String status = 'آماده دریافت اطلاعات بازار';
  String clientStatus = 'اطلاعات حقیقی و حقوقی هنوز دریافت نشده است';

  DateTime? lastUpdate;
  Timer? timer;

  static const double startingCash = 100000000;
  static const String storageKey = 'bourseyar_state_v3';

  @override
  void initState() {
    super.initState();
    _startApp();
  }

  Future<void> _startApp() async {
    await restoreState();
    if (!mounted) return;

    setState(() => restoring = false);
    await refreshMarket();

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

  String money(double value) => value
      .toStringAsFixed(0)
      .replaceAllMapped(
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

  Stock? findStock(String code) {
    for (final s in marketStocks) {
      if (s.code == code) return s;
    }
    for (final s in watchlist) {
      if (s.code == code) return s;
    }
    for (final h in holdings) {
      if (h.stock.code == code) return h.stock;
    }
    return null;
  }

  // ==========================================================
  // ذخیره و بازیابی
  // ==========================================================

  Future<void> saveState() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final data = {
        'cash': virtualCash,
        'watchlist': watchlist.map((s) => s.toJson()).toList(),
        'holdings': holdings
            .map((h) => {
                  'stock': h.stock.toJson(),
                  'quantity': h.quantity,
                  'averagePrice': h.averagePrice,
                })
            .toList(),
        'alerts': alerts
            .map((a) => {
                  'stock': a.stock.toJson(),
                  'target': a.target,
                  'above': a.above,
                  'triggered': a.triggered,
                })
            .toList(),
        'trades': trades.map((t) => t.toJson()).toList(),
        'history': history.map(
          (key, value) => MapEntry(
            key,
            value.map((p) => p.toJson()).toList(),
          ),
        ),
        'robotEnabled': robotEnabled,
        'robotMinPower': robotMinPower,
        'robotStopLoss': robotStopLoss,
        'robotTakeProfit': robotTakeProfit,
        'robotQuantity': robotQuantity,
        'robotPositions': robotPositions.toList(),
      };

      await prefs.setString(storageKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<void> restoreState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null) return;

      final data = jsonDecode(raw);
      if (data is! Map) return;

      virtualCash =
          (data['cash'] as num?)?.toDouble() ?? startingCash;

      for (final item in (data['watchlist'] as List? ?? [])) {
        if (item is Map) {
          watchlist.add(Stock.fromJson(
            Map<String, dynamic>.from(item),
          ));
        }
      }

      for (final item in (data['holdings'] as List? ?? [])) {
        if (item is! Map || item['stock'] is! Map) continue;

        final stock = Stock.fromJson(
          Map<String, dynamic>.from(item['stock']),
        );

        holdings.add(VirtualHolding(
          stock: stock,
          quantity: (item['quantity'] as num?)?.toInt() ?? 0,
          averagePrice:
              (item['averagePrice'] as num?)?.toDouble() ?? 0,
        ));
      }

      for (final item in (data['alerts'] as List? ?? [])) {
        if (item is! Map || item['stock'] is! Map) continue;

        alerts.add(PriceAlert(
          stock: Stock.fromJson(
            Map<String, dynamic>.from(item['stock']),
          ),
          target: (item['target'] as num?)?.toDouble() ?? 0,
          above: item['above'] == true,
          triggered: item['triggered'] == true,
        ));
      }

      for (final item in (data['trades'] as List? ?? [])) {
        if (item is Map) {
          trades.add(TradeRecord.fromJson(
            Map<String, dynamic>.from(item),
          ));
        }
      }

      final savedHistory = data['history'];
      if (savedHistory is Map) {
        savedHistory.forEach((key, value) {
          if (value is List) {
            history[key.toString()] = value
                .whereType<Map>()
                .map((p) => PricePoint.fromJson(
                      Map<String, dynamic>.from(p),
                    ))
                .toList();
          }
        });
      }

      robotEnabled = data['robotEnabled'] == true;
      robotMinPower =
          (data['robotMinPower'] as num?)?.toDouble() ?? 1.5;
      robotStopLoss =
          (data['robotStopLoss'] as num?)?.toDouble() ?? 5;
      robotTakeProfit =
          (data['robotTakeProfit'] as num?)?.toDouble() ?? 10;
      robotQuantity =
          (data['robotQuantity'] as num?)?.toInt() ?? 10;

      robotPositions.addAll(
        (data['robotPositions'] as List? ?? [])
            .map((e) => e.toString()),
      );
    } catch (_) {}
  }

  // ==========================================================
  // تاریخچه قیمت
  // ==========================================================

  void recordHistory(List<Stock> stocks) {
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final s in stocks) {
      final price = s.closing > 0 ? s.closing : s.last;
      if (price <= 0) continue;

      final list = history.putIfAbsent(s.code, () => []);

      if (list.isNotEmpty) {
        final last = list.last;
        if (now - last.time < 50000) {
          if (last.price == price) continue;
          list[list.length - 1] = PricePoint(now, price);
          continue;
        }
      }

      list.add(PricePoint(now, price));
      if (list.length > 1500) {
        list.removeRange(0, list.length - 1500);
      }
    }
  }

  List<double> pricesFor(Stock s) {
    return (history[s.code] ?? [])
        .map((p) => p.price)
        .where((p) => p > 0)
        .toList();
  }

  // ==========================================================
  // به‌روزرسانی اطلاعات
  // ==========================================================

  void copyClientData(Stock source, Stock destination) {
    destination.realBuyVolume = source.realBuyVolume;
    destination.realSellVolume = source.realSellVolume;
    destination.realBuyCount = source.realBuyCount;
    destination.realSellCount = source.realSellCount;
    destination.buyerPower = source.buyerPower;
    destination.netRealMoney = source.netRealMoney;
    destination.clientDataAvailable = source.clientDataAvailable;
    destination.netRealMoneyEstimated =
        source.netRealMoneyEstimated;
  }

  void copyStockData(Stock source, Stock destination) {
    // اصلاح نام و نماد ذخیره‌شده قدیمی
    destination.symbol = source.symbol;
    destination.name = source.name;

    destination.last = source.last;
    destination.closing = source.closing;
    destination.yesterday = source.yesterday;
    destination.change = source.change;
    destination.volume = source.volume;
    destination.value = source.value;
    destination.trades = source.trades;

    copyClientData(source, destination);
    destination.error = null;
  }

  Future<void> refreshMarket() async {
    if (loading || restoring) return;

    setState(() {
      loading = true;
      status = 'در حال دریافت اطلاعات کل بازار...';
    });

    try {
      final freshMarket = await MarketApi.getMarketWatch();

      int clientCount = 0;
      String newClientStatus =
          'اطلاعات حقیقی و حقوقی در دسترس نیست';

      try {
        clientCount =
            await MarketApi.updateClientTypeAll(freshMarket);
        newClientStatus =
            'اطلاعات حقیقی و حقوقی برای $clientCount نماد دریافت شد';
      } catch (_) {
        newClientStatus =
            'دریافت اطلاعات حقیقی و حقوقی ناموفق بود';
      }

      final marketByCode = {
        for (final s in freshMarket) s.code: s,
      };

      final uniqueStocks = <String, Stock>{};

      for (final s in watchlist) {
        uniqueStocks[s.code] = s;
      }
      for (final h in holdings) {
        uniqueStocks[h.stock.code] = h.stock;
      }
      for (final a in alerts) {
        uniqueStocks[a.stock.code] = a.stock;
      }

      for (final s in uniqueStocks.values) {
        final fresh = marketByCode[s.code];

        if (fresh != null) {
          copyStockData(fresh, s);
        } else {
          try {
            await MarketApi.update(s);
          } catch (_) {
            s.error = 'دریافت اطلاعات ناموفق';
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

      recordHistory(freshMarket);
      checkAlerts();
      runVirtualRobot();
      await saveState();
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

  // ==========================================================
  // جست‌وجو و دیده‌بان
  // ==========================================================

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
        showMessage('این نماد قبلاً اضافه شده است');
        return;
      }

      Stock? marketStock;
      for (final s in marketStocks) {
        if (s.code == stock.code) {
          marketStock = s;
          break;
        }
      }

      if (marketStock != null) {
        watchlist.add(marketStock);
      } else {
        await MarketApi.update(stock);
        watchlist.add(stock);
      }

      searchController.clear();
      setState(() => status = 'نماد به دیده‌بان اضافه شد');
      await saveState();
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

    setState(() => watchlist.add(stock));
    saveState();
    showMessage('${stock.symbol} به دیده‌بان اضافه شد');
  }

  void removeFromWatchlist(Stock stock) {
    setState(() {
      watchlist.removeWhere((s) => s.code == stock.code);
    });
    saveState();
  }

  // ==========================================================
  // هشدارها
  // ==========================================================

  void checkAlerts() {
    bool changed = false;

    for (final alert in alerts) {
      if (alert.triggered) continue;

      final price = alert.stock.last;
      if (price <= 0) continue;

      if ((alert.above && price >= alert.target) ||
          (!alert.above && price <= alert.target)) {
        alert.triggered = true;
        changed = true;
        showMessage(
          'هشدار ${alert.stock.symbol}: قیمت به محدوده تعیین‌شده رسید',
        );
      }
    }

    if (changed && mounted) {
      setState(() {});
      saveState();
    }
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
                      ? 'هشدار در قیمت بالاتر'
                      : 'هشدار در قیمت پایین‌تر',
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
                final target = double.tryParse(controller.text);

                if (target != null &&
                    target.isFinite &&
                    target > 0) {
                  setState(() {
                    alerts.add(PriceAlert(
                      stock: stock,
                      target: target,
                      above: above,
                    ));
                  });
                  saveState();
                }

                Navigator.pop(dialogContext);
                controller.dispose();
              },
              child: const Text('ثبت هشدار'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // معاملات مجازی
  // ==========================================================

  void buyVirtual(Stock stock, int quantity) {
    if (quantity <= 0 || stock.last <= 0) {
      showMessage('تعداد یا قیمت معتبر نیست');
      return;
    }

    final cost = stock.last * quantity;

    if (!cost.isFinite || cost <= 0) {
      showMessage('مبلغ معامله معتبر نیست');
      return;
    }

    if (cost > virtualCash) {
      showMessage('موجودی مجازی کافی نیست');
      return;
    }

    setState(() {
      virtualCash -= cost;

      final existing = holdings.where(
        (h) => h.stock.code == stock.code,
      );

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

      trades.insert(
        0,
        TradeRecord(
          symbol: stock.symbol,
          side: 'خرید',
          quantity: quantity,
          price: stock.last,
          time: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      if (trades.length > 500) {
        trades.removeLast();
      }
    });

    saveState();
    showMessage('خرید مجازی ثبت شد');
  }

  void sellVirtual(VirtualHolding holding, int quantity) {
    if (quantity <= 0 || quantity > holding.quantity) {
      showMessage('تعداد فروش معتبر نیست');
      return;
    }

    final price = holding.stock.last;
    if (price <= 0) {
      showMessage('قیمت معتبر در دسترس نیست');
      return;
    }

    final proceeds = price * quantity;
    final profit =
        (price - holding.averagePrice) * quantity;

    if (!proceeds.isFinite || proceeds <= 0) {
      showMessage('مبلغ فروش معتبر نیست');
      return;
    }

    setState(() {
      virtualCash += proceeds;
      holding.quantity -= quantity;

      trades.insert(
        0,
        TradeRecord(
          symbol: holding.stock.symbol,
          side: 'فروش',
          quantity: quantity,
          price: price,
          time: DateTime.now().millisecondsSinceEpoch,
          profit: profit,
        ),
      );

      if (holding.quantity == 0) {
        holdings.remove(holding);
      }
    });

    saveState();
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
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('قیمت فعلی: ${money(stock.last)} ریال'),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'تعداد سهم',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              controller.dispose();
            },
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final quantity =
                  int.tryParse(controller.text.trim()) ?? 0;

              if (isBuy) {
                buyVirtual(stock, quantity);
              } else if (holding != null) {
                sellVirtual(holding, quantity);
              }

              Navigator.pop(dialogContext);
              controller.dispose();
            },
            child: const Text('ثبت معامله مجازی'),
          ),
        ],
      ),
    );
  }

  // جست‌وجوی مستقل برای افزودن نماد به سبد مجازی
  Future<void> showPortfolioAddDialog() async {
    final controller = TextEditingController();
    List<Stock> results = [];
    bool searching = false;
    String message = 'نام یا نماد موردنظر را جست‌وجو کن.';

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> search() async {
              final query = controller.text.trim();

              if (query.isEmpty) {
                setDialogState(() {
                  message = 'ابتدا نام یا نماد را وارد کن.';
                  results = [];
                });
                return;
              }

              setDialogState(() {
                searching = true;
                message = 'در حال جست‌وجو...';
                results = [];
              });

              try {
                final found = await MarketApi.search(query);

                setDialogState(() {
                  results = found.take(40).toList();
                  message = results.isEmpty
                      ? 'نمادی پیدا نشد.'
                      : '${results.length} نتیجه پیدا شد.';
                });
              } catch (e) {
                setDialogState(() {
                  message = 'خطا در جست‌وجو: $e';
                });
              } finally {
                setDialogState(() => searching = false);
              }
            }

            return AlertDialog(
              title: const Text('افزودن نماد به سبد مجازی'),
              content: SizedBox(
                width: double.maxFinite,
                height: 390,
                child: Column(
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      onSubmitted: (_) => search(),
                      decoration: InputDecoration(
                        hintText: 'مثلاً فولاد یا فملی',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          onPressed: searching ? null : search,
                          icon: const Icon(Icons.search),
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (searching)
                      const LinearProgressIndicator(),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final stock = results[index];

                          return ListTile(
                            dense: true,
                            title: Text(
                              stock.symbol,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(stock.name),
                            trailing:
                                const Icon(Icons.add_circle_outline),
                            onTap: () async {
                              Navigator.pop(dialogContext);

                              Stock selected = stock;

                              for (final s in marketStocks) {
                                if (s.code == stock.code) {
                                  selected = s;
                                  break;
                                }
                              }

                              if (selected.last <= 0) {
                                try {
                                  await MarketApi.update(selected);
                                } catch (_) {
                                  showMessage(
                                    'قیمت نماد دریافت نشد؛ کمی بعد دوباره امتحان کن.',
                                  );
                                  return;
                                }
                              }

                              if (selected.last <= 0) {
                                showMessage(
                                  'قیمت معتبر برای این نماد موجود نیست.',
                                );
                                return;
                              }

                              if (!mounted) return;

                              showQuantityDialog(
                                selected,
                                isBuy: true,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext),
                  child: const Text('بستن'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
  }

  double get portfolioValue => holdings.fold(
        0,
        (sum, h) => sum + h.quantity * h.stock.last,
      );

  double get totalPortfolio => virtualCash + portfolioValue;

  double get totalUnrealizedProfit => holdings.fold(
        0,
        (sum, h) =>
            sum + (h.stock.last - h.averagePrice) * h.quantity,
      );

  double get totalRealizedProfit => trades
      .where((t) => t.side == 'فروش')
      .fold(0, (sum, t) => sum + t.profit);

  // ==========================================================
  // ربات معامله‌گر مجازی
  // ==========================================================

  void runVirtualRobot() {
    if (!robotEnabled || marketStocks.isEmpty) return;

    bool changed = false;

    // مدیریت خروج از موقعیت‌هایی که ربات ثبت کرده است.
    final currentHoldings = [...holdings];

    for (final h in currentHoldings) {
      if (!robotPositions.contains(h.stock.code)) continue;
      if (h.stock.last <= 0 || h.averagePrice <= 0) continue;

      final percent =
          ((h.stock.last - h.averagePrice) / h.averagePrice) * 100;

      if (percent <= -robotStopLoss ||
          percent >= robotTakeProfit) {
        final code = h.stock.code;
        final quantity = h.quantity;

        sellVirtual(h, quantity);
        robotPositions.remove(code);
        changed = true;
      }
    }

    // در هر نوبت به‌روزرسانی فقط یک نماد جدید انتخاب می‌شود
    // تا ربات تمام موجودی مجازی را یک‌باره مصرف نکند.
    Stock? candidate;

    for (final s in marketStocks) {
      if (robotPositions.contains(s.code)) continue;
      if (s.last <= 0 || !s.clientDataAvailable) continue;
      if (s.change <= 0) continue;
      if (s.netRealMoney <= 0) continue;
      if (s.buyerPower < robotMinPower) continue;

      final cost = s.last * robotQuantity;
      if (!cost.isFinite || cost <= 0 || cost > virtualCash) {
        continue;
      }

      candidate = s;
      break;
    }

    if (candidate != null) {
      buyVirtual(candidate, robotQuantity);
      robotPositions.add(candidate.code);
      changed = true;
    }

    if (changed) saveState();
  }

  int get eligibleRobotStocks {
    return marketStocks.where((s) {
      return s.last > 0 &&
          s.clientDataAvailable &&
          s.change > 0 &&
          s.netRealMoney > 0 &&
          s.buyerPower >= robotMinPower &&
          !robotPositions.contains(s.code) &&
          s.last * robotQuantity <= virtualCash;
    }).length;
  }

  // ==========================================================
  // ابزارهای رابط کاربری
  // ==========================================================

  Widget sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget infoCard(String title, String value, {Color? color}) {
    return Card(
      child: ListTile(
        title: Text(title),
        trailing: Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget stockCard(Stock stock, {bool fromMarket = false}) {
    return Card(
      child: ListTile(
        // فقط نماد نمایش داده می‌شود تا نام شرکت با نماد اشتباه نشود.
        title: Text(
          stock.symbol,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (stock.name.isNotEmpty) Text(stock.name),
            Text('آخرین معامله: ${money(stock.last)} ریال'),
            Text('قیمت پایانی: ${money(stock.closing)} ریال'),
            Text('حجم: ${money(stock.volume)}'),
            Text('ارزش معاملات: ${money(stock.value)} ریال'),
            Text('تعداد معاملات: ${stock.trades}'),
            if (stock.clientDataAvailable) ...[
              Text(
                'قدرت خریدار حقیقی: ${stock.buyerPower.toStringAsFixed(2)}',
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
          width: 82,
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
                    removeFromWatchlist(stock);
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
                      child: Text('افزودن به دیده‌بان'),
                    ),
                  if (!fromMarket)
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('حذف از دیده‌بان'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // دیده‌بان بازار
  // ==========================================================

  Widget marketPage() {
    final query = marketSearchController.text.trim().toLowerCase();

    final visibleStocks = marketStocks.where((s) {
      return query.isEmpty ||
          s.symbol.toLowerCase().contains(query) ||
          s.name.toLowerCase().contains(query);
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
              if (lastUpdate != null)
                Text(
                  'آخرین دریافت: ${lastUpdate.toString().substring(0, 19)}',
                  style: const TextStyle(fontSize: 11),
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
                        : 'نمادی برای نمایش وجود ندارد.',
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

  // ==========================================================
  // فیلتر و غربالگری
  // ==========================================================

  Widget filterPage() {
    final minChange =
        double.tryParse(minChangeController.text) ?? -100;
    final minVolume =
        double.tryParse(minVolumeController.text) ?? 0;
    final minValue =
        double.tryParse(minValueController.text) ?? 0;
    final minPower =
        double.tryParse(minBuyerPowerController.text) ?? 1.5;

    final filtered = marketStocks.where((s) {
      if (s.change < minChange) return false;
      if (s.volume < minVolume) return false;
      if (s.value < minValue) return false;
      if (onlyPositiveChange && s.change <= 0) return false;

      if (requireClientData && !s.clientDataAvailable) {
        return false;
      }

      if (useBuyerPowerFilter &&
          (!s.clientDataAvailable || s.buyerPower < minPower)) {
        return false;
      }

      if (onlyPositiveMoney &&
          (!s.clientDataAvailable || s.netRealMoney <= 0)) {
        return false;
      }

      return true;
    }).toList();

    if (filterSort == 'buyerPower') {
      filtered.sort((a, b) => b.buyerPower.compareTo(a.buyerPower));
    } else if (filterSort == 'money') {
      filtered.sort((a, b) => b.netRealMoney.compareTo(a.netRealMoney));
    } else if (filterSort == 'value') {
      filtered.sort((a, b) => b.value.compareTo(a.value));
    } else if (filterSort == 'volume') {
      filtered.sort((a, b) => b.volume.compareTo(a.volume));
    } else if (filterSort == 'change') {
      filtered.sort((a, b) => b.change.compareTo(a.change));
    }

    final clientCount =
        marketStocks.where((s) => s.clientDataAvailable).length;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('غربالگری هوشمند کل بازار'),
        Text('تعداد کل نمادها: ${marketStocks.length}'),
        Text('نمادهای دارای اطلاعات حقیقی: $clientCount'),
        Text('تعداد نتایج فیلتر: ${filtered.length}'),
        Text(status),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('به‌روزرسانی اطلاعات بازار'),
        ),
        const Divider(),
        TextField(
          controller: minChangeController,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'حداقل تغییر قیمت به درصد',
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('فقط نمادهای مثبت'),
          value: onlyPositiveChange,
          onChanged: (v) => setState(() => onlyPositiveChange = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('فقط نمادهای دارای ورود پول حقیقی'),
          value: onlyPositiveMoney,
          onChanged: (v) => setState(() => onlyPositiveMoney = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('فقط نمادهای دارای داده حقیقی'),
          value: requireClientData,
          onChanged: (v) => setState(() => requireClientData = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('اعمال حداقل قدرت خریدار'),
          value: useBuyerPowerFilter,
          onChanged: (v) => setState(() => useBuyerPowerFilter = v),
        ),
        if (useBuyerPowerFilter)
          TextField(
            controller: minBuyerPowerController,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'حداقل قدرت خریدار',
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
          onChanged: (v) {
            if (v != null) setState(() => filterSort = v);
          },
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => setState(() {}),
          icon: const Icon(Icons.filter_alt),
          label: const Text('اجرای فیلتر'),
        ),
        const Divider(),
        sectionTitle('نتایج غربالگری: ${filtered.length} نماد'),
        if (filtered.isEmpty)
          const Text('با شرایط انتخاب‌شده نمادی پیدا نشد.')
        else
          ...filtered.take(100).map((s) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.symbol,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          Text(
                            '${s.change.toStringAsFixed(2)}٪',
                            style: TextStyle(
                              color: changeColor(s.change),
                            ),
                          ),
                        ],
                      ),
                      Text('قیمت پایانی: ${money(s.closing)} ریال'),
                      Text(
                        'حجم: ${money(s.volume)} | '
                        'ارزش: ${money(s.value)} ریال',
                      ),
                      if (s.clientDataAvailable) ...[
                        Text(
                          'قدرت خریدار حقیقی: ${s.buyerPower.toStringAsFixed(2)}',
                        ),
                        Text(
                          '${s.netRealMoney >= 0 ? 'ورود' : 'خروج'} پول حقیقی: '
                          '${money(s.netRealMoney.abs())} ریال'
                          '${s.netRealMoneyEstimated ? ' (تخمینی)' : ''}',
                          style: TextStyle(
                            color: moneyFlowColor(s.netRealMoney),
                          ),
                        ),
                      ],
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => addToWatchlist(s),
                          icon: const Icon(Icons.add),
                          label: const Text('افزودن به دیده‌بان'),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        if (filtered.length > 100)
          Text(
            '۱۰۰ نتیجه اول نمایش داده شده؛ کل نتایج: ${filtered.length}',
          ),
        const Divider(),
        const Text(
          'قدرت خریدار از نسبت سرانه خرید حقیقی به سرانه فروش حقیقی محاسبه می‌شود. '
          'اگر ارزش خرید و فروش حقیقی در منبع وجود نداشته باشد، خالص پول تخمینی است.',
        ),
      ],
    );
  }

  // ==========================================================
  // تحلیل تکنیکال
  // ==========================================================

  Widget technicalPage() {
    final stocks = watchlist.isNotEmpty
        ? watchlist
        : marketStocks.take(30).toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('تحلیل تکنیکال'),
        const Text(
          'اندیکاتورها از تاریخچه‌ای محاسبه می‌شوند که برنامه از زمان نصب این نسخه جمع‌آوری می‌کند. '
          'این داده‌ها جایگزین تاریخچه رسمی روزانه بورس نیستند.',
        ),
        const SizedBox(height: 8),
        Text(
          'تعداد نمادهای دارای تاریخچه: '
          '${history.values.where((v) => v.length >= 2).length}',
        ),
        const Divider(),
        ...stocks.map((s) {
          final values = pricesFor(s);
          final ma5 = Indicators.average(values, 5);
          final ma20 = Indicators.average(values, 20);
          final rsi = Indicators.rsi(values);
          final macd = Indicators.macd(values);

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.symbol,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (s.name.isNotEmpty) Text(s.name),
                  Text('قیمت فعلی: ${money(s.last)} ریال'),
                  Text('تعداد نقاط ذخیره‌شده: ${values.length}'),
                  Text(
                    'میانگین ۵ داده: ${ma5 == null ? 'داده کافی نیست' : money(ma5)}',
                  ),
                  Text(
                    'میانگین ۲۰ داده: ${ma20 == null ? 'داده کافی نیست' : money(ma20)}',
                  ),
                  Text(
                    'RSI (۱۴): ${rsi == null ? 'داده کافی نیست' : rsi.toStringAsFixed(2)}',
                  ),
                  Text(
                    'MACD (۱۲ و ۲۶): ${macd == null ? 'داده کافی نیست' : macd.toStringAsFixed(2)}',
                  ),
                  if (values.length >= 26)
                    Text(
                      ma5 != null && ma20 != null
                          ? ma5 > ma20
                              ? 'وضعیت میانگین‌ها: میانگین کوتاه‌مدت بالاتر است'
                              : 'وضعیت میانگین‌ها: میانگین کوتاه‌مدت پایین‌تر است'
                          : 'وضعیت میانگین‌ها: نامشخص',
                    ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('دریافت داده جدید برای تاریخچه'),
        ),
      ],
    );
  }

  // ==========================================================
  // تحلیل بنیادی
  // ==========================================================

  Widget fundamentalPage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        sectionTitle('تحلیل بنیادی'),
        const Text(
          'برای تحلیل بنیادی معتبر باید صورت‌های مالی و گزارش‌های رسمی شرکت‌ها دریافت شوند.',
        ),
        const SizedBox(height: 10),
        const Text('اطلاعات موردنیاز:'),
        const Text('• درآمد عملیاتی و رشد درآمد'),
        const Text('• سود خالص و حاشیه سود'),
        const Text('• سود هر سهم (EPS)'),
        const Text('• بدهی‌ها و جریان نقدی'),
        const Text('• نسبت‌های P/E و P/S'),
        const Text('• مقایسه با شرکت‌های هم‌گروه'),
        const Divider(),
        const Text(
          'منبع رسمی صورت‌های مالی هنوز به برنامه متصل نشده است؛ '
          'بنابراین هیچ عدد بنیادی یا ارزش‌گذاری ساختگی نمایش داده نمی‌شود.',
        ),
      ],
    );
  }

  // ==========================================================
  // تابلوخوانی
  // ==========================================================

  Widget boardPage() {
    final available =
        marketStocks.where((s) => s.clientDataAvailable).toList();

    final byPower = [...available]
      ..sort((a, b) => b.buyerPower.compareTo(a.buyerPower));

    final byMoney = [...available]
      ..sort((a, b) => b.netRealMoney.compareTo(a.netRealMoney));

    final positive = available.where((s) => s.netRealMoney > 0).length;
    final negative = available.where((s) => s.netRealMoney < 0).length;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('تابلوخوانی حقیقی و حقوقی'),
        Text('تعداد نمادهای بازار: ${marketStocks.length}'),
        Text('نمادهای دارای داده حقیقی: ${available.length}'),
        Text('نمادهای دارای ورود پول: $positive'),
        Text('نمادهای دارای خروج پول: $negative'),
        Text(clientStatus),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('به‌روزرسانی تابلو'),
        ),
        const Divider(),
        sectionTitle('بیشترین قدرت خریدار حقیقی'),
        if (byPower.isEmpty)
          const Text('اطلاعات حقیقی و حقوقی موجود نیست.')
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
                    ),
                  ),
                ),
              )),
        const Divider(),
        sectionTitle('بیشترین خالص ورود پول حقیقی'),
        ...byMoney.take(30).map((s) => Card(
              child: ListTile(
                title: Text(s.symbol),
                subtitle: Text(
                  s.netRealMoneyEstimated
                      ? 'مقدار تخمینی'
                      : 'بر اساس ارزش معاملات',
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
          'قدرت خریدار بالاتر از ۱ یعنی سرانه خرید حقیقی از سرانه فروش بیشتر است. '
          'این شاخص به‌تنهایی معیار کافی برای ارزیابی یک نماد نیست.',
        ),
      ],
    );
  }

  // ==========================================================
  // پیش‌بینی بازار
  // ==========================================================

  Widget forecastPage() {
    final positive = marketStocks.where((s) => s.change > 0).length;
    final negative = marketStocks.where((s) => s.change < 0).length;
    final neutral = marketStocks.length - positive - negative;

    final totalValue =
        marketStocks.fold<double>(0, (sum, s) => sum + s.value);

    final moneyIn = marketStocks
        .where((s) => s.clientDataAvailable && s.netRealMoney > 0)
        .fold<double>(0, (sum, s) => sum + s.netRealMoney);

    final moneyOut = marketStocks
        .where((s) => s.clientDataAvailable && s.netRealMoney < 0)
        .fold<double>(0, (sum, s) => sum + s.netRealMoney.abs());

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('نمای کلی وضعیت بازار'),
        infoCard('نمادهای مثبت', '$positive',
            color: Colors.greenAccent),
        infoCard('نمادهای منفی', '$negative',
            color: Colors.redAccent),
        infoCard('نمادهای بدون تغییر', '$neutral'),
        infoCard('ارزش معاملات بازار', '${money(totalValue)} ریال'),
        infoCard('مجموع ورود پول حقیقی', '${money(moneyIn)} ریال'),
        infoCard('مجموع خروج پول حقیقی', '${money(moneyOut)} ریال'),
        const Divider(),
        const Text(
          'این صفحه خلاصه وضعیت فعلی بازار را نمایش می‌دهد و پیش‌بینی قطعی آینده نیست. '
          'برای تحلیل دقیق‌تر باید داده تاریخی شاخص‌ها و ارزش معاملات نیز متصل شود.',
        ),
      ],
    );
  }

  // ==========================================================
  // سبد مجازی
  // ==========================================================

  Widget portfolioPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('سبد مجازی'),
        FilledButton.icon(
          onPressed: showPortfolioAddDialog,
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('جست‌وجو و خرید نماد در سبد مجازی'),
        ),
        const SizedBox(height: 8),
        infoCard('موجودی نقد مجازی', '${money(virtualCash)} ریال'),
        infoCard('ارزش روز دارایی‌ها', '${money(portfolioValue)} ریال'),
        infoCard('ارزش کل سبد', '${money(totalPortfolio)} ریال'),
        infoCard(
          'سود و زیان تحقق‌نیافته',
          '${money(totalUnrealizedProfit)} ریال',
          color: changeColor(totalUnrealizedProfit),
        ),
        infoCard(
          'سود و زیان معاملات بسته‌شده',
          '${money(totalRealizedProfit)} ریال',
          color: changeColor(totalRealizedProfit),
        ),
        infoCard(
          'تعداد دارایی‌های موجود',
          '${holdings.length} نماد',
        ),
        const Divider(),
        sectionTitle('دارایی‌های مجازی'),
        if (holdings.isEmpty)
          const Text(
            'هنوز دارایی مجازی نداری. از دکمه بالای صفحه نماد را جست‌وجو کن و خرید آزمایشی انجام بده.',
          )
        else
          ...holdings.map((h) {
            final profit =
                (h.stock.last - h.averagePrice) * h.quantity;
            final percent = h.averagePrice > 0
                ? (h.stock.last - h.averagePrice) /
                    h.averagePrice *
                    100
                : 0.0;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.stock.symbol,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (h.stock.name.isNotEmpty)
                      Text(h.stock.name),
                    const SizedBox(height: 5),
                    Text('تعداد: ${h.quantity} سهم'),
                    Text(
                      'میانگین خرید مجازی: ${money(h.averagePrice)} ریال',
                    ),
                    Text(
                      'قیمت فعلی: ${money(h.stock.last)} ریال',
                    ),
                    Text(
                      'ارزش روز: ${money(h.stock.last * h.quantity)} ریال',
                    ),
                    Text(
                      'سود/زیان: ${money(profit)} ریال '
                      '(${percent.toStringAsFixed(2)}٪)',
                      style: TextStyle(
                        color: changeColor(profit),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => showQuantityDialog(
                              h.stock,
                              isBuy: true,
                            ),
                            icon: const Icon(Icons.add),
                            label: const Text('خرید بیشتر'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => showQuantityDialog(
                              h.stock,
                              isBuy: false,
                              holding: h,
                            ),
                            icon: const Icon(Icons.sell_outlined),
                            label: const Text('فروش مجازی'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        const Divider(),
        sectionTitle('آخرین معاملات مجازی'),
        if (trades.isEmpty)
          const Text('هنوز معامله‌ای ثبت نشده است.')
        else
          ...trades.take(50).map((t) {
            final date =
                DateTime.fromMillisecondsSinceEpoch(t.time);

            return Card(
              child: ListTile(
                title: Text('${t.side} ${t.symbol}'),
                subtitle: Text(
                  'تعداد: ${t.quantity}\n'
                  'قیمت: ${money(t.price)} ریال\n'
                  'زمان: ${date.toString().substring(0, 16)}',
                ),
                isThreeLine: true,
                trailing: t.side == 'فروش'
                    ? Text(
                        '${money(t.profit)} ریال',
                        style: TextStyle(
                          color: changeColor(t.profit),
                        ),
                      )
                    : const Text(''),
              ),
            );
          }),
        const Divider(),
        const Text(
          'تمام معاملات این صفحه فرضی هستند و سفارشی به بازار واقعی ارسال نمی‌کنند.',
        ),
      ],
    );
  }

  // ==========================================================
  // ربات مجازی
  // ==========================================================

  Widget robotPage() {
    final clientStocks =
        marketStocks.where((s) => s.clientDataAvailable).length;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('ربات معامله‌گر مجازی'),
        const Text(
          'ربات فقط در زمان باز بودن برنامه و پس از دریافت اطلاعات جدید بازار بررسی انجام می‌دهد. '
          'معاملات آن کاملاً فرضی است.',
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('فعال‌سازی ربات مجازی'),
          subtitle: Text(
            robotEnabled ? 'ربات فعال است' : 'ربات غیرفعال است',
          ),
          value: robotEnabled,
          onChanged: (v) {
            setState(() => robotEnabled = v);
            saveState();
          },
        ),
        const SizedBox(height: 8),
        Text(
          'حداقل قدرت خریدار: ${robotMinPower.toStringAsFixed(2)}',
        ),
        Slider(
          value: robotMinPower.clamp(1, 5),
          min: 1,
          max: 5,
          divisions: 16,
          label: robotMinPower.toStringAsFixed(2),
          onChanged: (v) {
            setState(() => robotMinPower = v);
          },
          onChangeEnd: (_) => saveState(),
        ),
        Text('حد ضرر مجازی: ${robotStopLoss.toStringAsFixed(1)}٪'),
        Slider(
          value: robotStopLoss.clamp(1, 20),
          min: 1,
          max: 20,
          divisions: 19,
          label: robotStopLoss.toStringAsFixed(1),
          onChanged: (v) {
            setState(() => robotStopLoss = v);
          },
          onChangeEnd: (_) => saveState(),
        ),
        Text('حد سود مجازی: ${robotTakeProfit.toStringAsFixed(1)}٪'),
        Slider(
          value: robotTakeProfit.clamp(1, 30),
          min: 1,
          max: 30,
          divisions: 29,
          label: robotTakeProfit.toStringAsFixed(1),
          onChanged: (v) {
            setState(() => robotTakeProfit = v);
          },
          onChangeEnd: (_) => saveState(),
        ),
        Text('تعداد سهم در هر معامله آزمایشی: $robotQuantity'),
        Slider(
          value: robotQuantity.toDouble().clamp(1, 100),
          min: 1,
          max: 100,
          divisions: 99,
          label: '$robotQuantity',
          onChanged: (v) {
            setState(() => robotQuantity = v.round());
          },
          onChangeEnd: (_) => saveState(),
        ),
        const Divider(),
        infoCard('وضعیت ربات', robotEnabled ? 'فعال' : 'غیرفعال'),
        infoCard('تعداد کل نمادهای بازار', '${marketStocks.length}'),
        infoCard('نمادهای دارای اطلاعات حقیقی', '$clientStocks'),
        infoCard(
          'نمادهای واجد شرایط ورود',
          '$eligibleRobotStocks',
        ),
        infoCard(
          'موقعیت‌های تحت مدیریت ربات',
          '${robotPositions.length}',
        ),
        infoCard('موجودی مجازی', '${money(virtualCash)} ریال'),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('بررسی دوباره بازار'),
        ),
        const Divider(),
        const Text(
          'شرط ورود آزمایشی: نماد باید اطلاعات حقیقی داشته باشد، تغییر قیمت مثبت باشد، '
          'خالص پول حقیقی مثبت باشد و قدرت خریدار از حد تعیین‌شده بیشتر باشد.\n'
          'ربات در هر نوبت به‌روزرسانی حداکثر یک نماد جدید انتخاب می‌کند. '
          'خروج آزمایشی با رسیدن به حد سود یا حد ضرر انجام می‌شود.',
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () {
            setState(() {
              robotEnabled = false;
            });
            saveState();
            showMessage(
              'ربات متوقف شد. موقعیت‌های موجود در سبد مجازی باقی می‌مانند.',
            );
          },
          child: const Text('توقف ربات مجازی'),
        ),
      ],
    );
  }

  // ==========================================================
  // بک‌تست
  // ==========================================================

  Widget backtestPage() {
    // برای اجرای حلقه از اندیس ۱۰، حداقل ۱۱ نقطه لازم است.
    final candidates = history.entries
        .where((e) => e.value.length >= 11)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('آزمون و بک‌تست'),
        const Text(
          'بک‌تست زیر یک آزمایش ساده روی قیمت‌های ذخیره‌شده در همین گوشی است. '
          'این داده‌ها از زمان نصب و اجرای این نسخه جمع‌آوری می‌شوند و تاریخچه رسمی کامل بورس نیستند.',
        ),
        const Divider(),
        infoCard(
          'نمادهای دارای حداقل ۱۱ داده',
          '${candidates.length}',
        ),
        if (candidates.isEmpty)
          const Text(
            'هنوز داده کافی وجود ندارد. برنامه را در چند نوبت به‌روزرسانی کن تا نقاط بیشتری ذخیره شود.',
          )
        else
          ...candidates.map((entry) {
            final s = findStock(entry.key);
            final values = entry.value.map((p) => p.price).toList();

            double cash = 1000000;
            int quantity = 0;
            int completed = 0;

            for (int i = 10; i < values.length; i++) {
              final previous = values.sublist(0, i);
              final ma5 = Indicators.average(previous, 5);
              final ma10 = Indicators.average(previous, 10);

              if (ma5 == null || ma10 == null) continue;

              final price = values[i];
              if (price <= 0) continue;

              if (quantity == 0 && ma5 > ma10 && cash >= price) {
                quantity = (cash / price).floor();
                cash -= quantity * price;
              } else if (quantity > 0 && ma5 < ma10) {
                cash += quantity * price;
                quantity = 0;
                completed++;
              }
            }

            final lastPrice = values.last;
            final finalValue = cash + quantity * lastPrice;
            final profit = finalValue - 1000000;
            final percent = (profit / 1000000) * 100;

            return Card(
              child: ListTile(
                title: Text(s?.symbol ?? entry.key),
                subtitle: Text(
                  'تعداد داده: ${values.length}\n'
                  'معاملات بسته‌شده: $completed\n'
                  'ارزش نهایی فرضی: ${money(finalValue)} ریال',
                ),
                isThreeLine: true,
                trailing: Text(
                  '${percent.toStringAsFixed(2)}٪',
                  style: TextStyle(
                    color: changeColor(percent),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
          }),
        const Divider(),
        const Text(
          'سرمایه فرضی بک‌تست یک میلیون ریال است. '
          'کارمزد، محدودیت دامنه نوسان، صف خرید و فروش، توقف نماد و لغزش قیمت در این نسخه لحاظ نشده‌اند؛ '
          'پس نتیجه صرفاً آموزشی است.',
        ),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('جمع‌آوری داده جدید'),
        ),
      ],
    );
  }

  // ==========================================================
  // هشدارها
  // ==========================================================

  Widget alertsPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('هشدارهای بازار'),
        const Text(
          'هشدارها هنگام دریافت اطلاعات جدید بررسی می‌شوند. '
          'برای اعلان در زمان بسته بودن برنامه، سرویس اعلان پس‌زمینه لازم است.',
        ),
        const Divider(),
        if (alerts.isEmpty)
          const Text('هنوز هشداری ثبت نشده است.')
        else
          ...alerts.asMap().entries.map((entry) {
            final index = entry.key;
            final a = entry.value;

            return Card(
              child: ListTile(
                title: Text(a.stock.symbol),
                subtitle: Text(
                  '${a.above ? 'بالاتر از' : 'پایین‌تر از'} '
                  '${money(a.target)} ریال',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      a.triggered ? 'فعال شد' : 'در انتظار',
                      style: TextStyle(
                        color: a.triggered
                            ? Colors.greenAccent
                            : Colors.orange,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        setState(() => alerts.removeAt(index));
                        saveState();
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  // ==========================================================
  // عرضه اولیه
  // ==========================================================

  Widget ipoPage() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'بخش عرضه اولیه برای نمایش اطلاعیه‌های رسمی، تاریخ، دامنه قیمت، '
        'تعداد قابل تخصیص و یادآوری طراحی شده است.\n\n'
        'در این نسخه هنوز منبع رسمی اطلاعیه‌های عرضه اولیه متصل نشده است؛ '
        'بنابراین تاریخ یا عرضه اولیه تأییدنشده نمایش داده نمی‌شود.',
      ),
    );
  }

  // ==========================================================
  // ربات بازار واقعی - غیرفعال
  // ==========================================================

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
            'این بخش غیرفعال است. برنامه به حساب کارگزاری متصل نمی‌شود '
            'و سفارش واقعی ارسال نمی‌کند. تمام معاملات این پروژه آموزشی و مجازی هستند.',
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // تنظیمات
  // ==========================================================

  Widget settingsPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sectionTitle('تنظیمات و مدیریت داده‌ها'),
        const ListTile(
          leading: Icon(Icons.timer),
          title: Text('فاصله به‌روزرسانی بازار'),
          subtitle: Text('۶۰ ثانیه، تا زمانی که برنامه باز باشد'),
        ),
        const ListTile(
          leading: Icon(Icons.cloud_sync),
          title: Text('منبع قیمت'),
          subtitle: Text('API عمومی TSETMC با منبع جایگزین'),
        ),
        const ListTile(
          leading: Icon(Icons.people),
          title: Text('منبع اطلاعات حقیقی و حقوقی'),
          subtitle: Text('TSETMC - ClientType/GetClientTypeAll'),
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
          leading: const Icon(Icons.history),
          title: const Text('تعداد تاریخچه‌های ذخیره‌شده'),
          subtitle: Text('${history.length} نماد'),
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
          'سبد مجازی، دیده‌بان، هشدارها، معاملات و تاریخچه قیمت روی حافظه برنامه ذخیره می‌شوند.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: loading ? null : refreshMarket,
          icon: const Icon(Icons.refresh),
          label: const Text('دریافت مجدد کل بازار'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('پاک‌کردن اطلاعات'),
                content: const Text(
                  'دیده‌بان، سبد مجازی، هشدارها، معاملات و تاریخچه ذخیره‌شده پاک می‌شوند. ادامه می‌دهی؟',
                ),
                actions: [
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(dialogContext, false),
                    child: const Text('انصراف'),
                  ),
                  FilledButton(
                    onPressed: () =>
                        Navigator.pop(dialogContext, true),
                    child: const Text('پاک شود'),
                  ),
                ],
              ),
            );

            if (confirm != true) return;

            final prefs = await SharedPreferences.getInstance();
            await prefs.remove(storageKey);

            setState(() {
              watchlist.clear();
              holdings.clear();
              alerts.clear();
              trades.clear();
              history.clear();
              robotPositions.clear();

              robotEnabled = false;
              virtualCash = startingCash;
              status = 'اطلاعات ذخیره‌شده پاک شد';
            });

            showMessage('اطلاعات برنامه پاک شد');
          },
          icon: const Icon(Icons.delete_outline),
          label: const Text('پاک‌کردن همه اطلاعات ذخیره‌شده'),
        ),
      ],
    );
  }

  // ==========================================================
  // انتخاب صفحه
  // ==========================================================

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
    if (restoring) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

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
