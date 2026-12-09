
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
    theme: ThemeData(
      colorSchemeSeed: const Color(0xff176b55),
      useMaterial3: true,
    ),
    home: const HomePage(),
  );
}

class Stock {
  final String symbol;
  final String code;
  double? last;
  double? close;
  String? error;
  DateTime? updated;

  Stock({required this.symbol, required this.code});
}

class TsetmcApi {
  static const base = 'https://cdn.tsetmc.com/api';

  static Future<List<Stock>> search(String query) async {
    final url = Uri.parse(
      '$base/Instrument/GetInstrumentSearch/${Uri.encodeComponent(query)}',
    );

    final r = await http.get(url, headers: {
      'User-Agent': 'Mozilla/5.0',
      'Accept': 'application/json',
    });

    if (r.statusCode != 200) {
      throw Exception('پاسخ سرور: ${r.statusCode}');
    }

    final json = jsonDecode(utf8.decode(r.bodyBytes));
    final found = <Stock>[];

    void scan(dynamic x) {
      if (x is Map) {
        final m = Map<String, dynamic>.from(x);
        final code = m['insCode'] ?? m['InsCode'] ?? m['inscode'];
        final name = m['lVal18AFC'] ??
            m['LVal18afc'] ??
            m['symbol'] ??
            m['Symbol'] ??
            m['lVal30'];

        if (code != null && name != null) {
          found.add(Stock(symbol: '$name', code: '$code'));
        }

        for (final v in m.values) {
          if (v is Map || v is List) scan(v);
        }
      } else if (x is List) {
        for (final v in x) {
          if (v is Map || v is List) scan(v);
        }
      }
    }

    scan(json);

    final unique = <String, Stock>{};
    for (final s in found) {
      unique[s.code] = s;
    }

    return unique.values.take(20).toList();
  }

  static Future<void> quote(Stock s) async {
    final url = Uri.parse(
      '$base/ClosingPrice/GetClosingPriceInfo/${s.code}',
    );

    final r = await http.get(url, headers: {
      'User-Agent': 'Mozilla/5.0',
      'Accept': 'application/json',
    });

    if (r.statusCode != 200) {
      throw Exception('پاسخ سرور: ${r.statusCode}');
    }

    final json = jsonDecode(utf8.decode(r.bodyBytes));
    Map<String, dynamic>? result;

    void scan(dynamic x) {
      if (result != null) return;

      if (x is Map) {
        final m = Map<String, dynamic>.from(x);

        if (m.containsKey('pDrCotVal') ||
            m.containsKey('pl') ||
            m.containsKey('pClosing') ||
            m.containsKey('pc')) {
          result = m;
          return;
        }

        for (final v in m.values) {
          if (v is Map || v is List) scan(v);
        }
      } else if (x is List) {
        for (final v in x) {
          if (v is Map || v is List) scan(v);
        }
      }
    }

    scan(json);

    if (result == null) {
      throw Exception('قیمت در پاسخ پیدا نشد');
    }

    s.last = double.tryParse(
      '${result!['pDrCotVal'] ?? result!['pl']}',
    );

    s.close = double.tryParse(
      '${result!['pClosing'] ?? result!['pc']}',
    );

    s.updated = DateTime.now();
    s.error = null;
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selected = 0;

  final search = TextEditingController();
  final stocks = <Stock>[];

  Timer? timer;
  bool loading = false;

  String message = 'برای شروع، نماد را جست‌وجو کن.';

  final sections = const [
    'خانه',
    'فیلتر و غربالگری سهام',
    'تحلیل تکنیکال',
    'تابلوخوانی',
    'سبد مجازی',
    'هشدارهای بازار',
    'آزمون‌های استراتژی',
  ];

  @override
  void initState() {
    super.initState();

    timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => refreshAll(),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  String price(double? n) {
    return n == null ? '—' : n.toStringAsFixed(0);
  }

  Future<void> findSymbol() async {
    final q = search.text.trim();

    if (q.isEmpty) return;

    setState(() {
      loading = true;
      message = 'در حال جست‌وجو...';
    });

    try {
      final results = await TsetmcApi.search(q);

      if (results.isEmpty) {
        message = 'نمادی پیدا نشد. املای نماد را بررسی کن.';
      } else {
        final s = results.first;

        if (!stocks.any((x) => x.code == s.code)) {
          stocks.add(s);
        }

        search.clear();

        await refreshOne(s);

        message =
            'بررسی قیمت انجام شد؛ به‌روزرسانی خودکار هر ۶۰ ثانیه.';
      }
    } catch (e) {
      message = 'خطای اتصال یا پاسخ نامعتبر: $e';
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  Future<void> refreshOne(Stock s) async {
    try {
      await TsetmcApi.quote(s);
    } catch (e) {
      s.error = '$e';
    }
  }

  Future<void> refreshAll() async {
    for (final s in stocks) {
      await refreshOne(s);
    }

    if (mounted) {
      setState(() {
        message =
            'آخرین بررسی: ${TimeOfDay.now().format(context)}';
      });
    }
  }

  Widget home() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'بورس‌یار هوشمند',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 6),

        const Text('نسخه آموزشی؛ بدون ثبت سفارش واقعی.'),

        const SizedBox(height: 18),

        TextField(
          controller: search,
          textDirection: TextDirection.rtl,
          decoration: InputDecoration(
            labelText: 'جست‌وجوی نماد، مثلاً فولاد',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              onPressed: loading ? null : findSymbol,
              icon: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.search),
            ),
          ),
          onSubmitted: (_) => findSymbol(),
        ),

        const SizedBox(height: 8),

        Text(
          message,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.black54,
          ),
        ),

        const SizedBox(height: 16),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'نمادهای پیگیری',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            TextButton.icon(
              onPressed: refreshAll,
              icon: const Icon(Icons.refresh),
              label: const Text('تازه‌سازی'),
            ),
          ],
        ),

        if (stocks.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text('هنوز نمادی اضافه نشده است.'),
            ),
          ),

        ...stocks.map(
          (s) => Card(
            child: ListTile(
              title: Text(s.symbol),
              subtitle: Text(
                s.error ??
                    (s.updated == null
                        ? 'قیمت دریافت نشده'
                        : 'به‌روزرسانی: ${TimeOfDay.fromDateTime(s.updated!).format(context)}'),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price(s.last),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'پایانی: ${price(s.close)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
              onLongPress: () {
                setState(() => stocks.remove(s));
              },
            ),
          ),
        ),

        const Text(
          'برای حذف نماد، ردیف آن را چند لحظه نگه دار.',
          style: TextStyle(
            fontSize: 11,
            color: Colors.black54,
          ),
        ),
      ],
    );
  }

  Widget sectionPage(int i) {
    final texts = {
      1: 'بخش غربالگری آموزشی. فیلترهای بازار در نسخه‌های بعدی تکمیل می‌شوند.',
      2: 'بخش تحلیل تکنیکال. محاسبه معتبر RSI، MACD و میانگین متحرک هنوز در حال توسعه است.',
      3: 'بخش تابلوخوانی. اطلاعات سفارش‌ها و قدرت خریدار/فروشنده هنوز به منبع زنده متصل نشده‌اند.',
      4: 'سبد مجازی برای تمرین با پول فرضی طراحی شده است؛ هیچ سفارش واقعی ثبت نمی‌شود.',
      5: 'هشدارهای بازار پس از تکمیل اتصال داده و قواعد هشدار فعال خواهند شد.',
      6: 'آزمون استراتژی با داده تاریخی و سرمایه فرضی در نسخه‌های بعدی تکمیل می‌شود.',
    };

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          sections[i],
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(
              texts[i]!,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ),

        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Text(
              'وضعیت: نسخه پایه آموزشی. داده‌های منبع عمومی ممکن است موقتاً قطع شوند.',
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(sections[selected]),
          centerTitle: true,
        ),

        body: selected == 0 ? home() : sectionPage(selected),

        bottomNavigationBar: NavigationBar(
          selectedIndex: selected,

          onDestinationSelected: (i) {
            setState(() => selected = i);
          },

          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'خانه',
            ),
            NavigationDestination(
              icon: Icon(Icons.filter_alt_outlined),
              label: 'فیلتر',
            ),
            NavigationDestination(
              icon: Icon(Icons.show_chart),
              label: 'تکنیکال',
            ),
            NavigationDestination(
              icon: Icon(Icons.table_chart_outlined),
              label: 'تابلو',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              label: 'سبد مجازی',
            ),
            NavigationDestination(
              icon: Icon(Icons.notifications_none),
              label: 'هشدار',
            ),
            NavigationDestination(
              icon: Icon(Icons.science_outlined),
              label: 'آزمون',
            ),
          ],
        ),
      ),
    );
  }
}
