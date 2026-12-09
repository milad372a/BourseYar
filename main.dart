import 'package:flutter/material.dart';

void main() => runApp(const BourseYarApp());

class BourseYarApp extends StatelessWidget {
  const BourseYarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'بورس‌یار هوشمند',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
        fontFamily: 'Roboto',
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: MainShell(),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;
  final pages = const [
    DashboardPage(),
    WatchlistPage(),
    ScreenerPage(),
    PaperPortfolioPage(),
    AboutPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('بورس‌یار هوشمند', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: pages[index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'خانه'),
          NavigationDestination(icon: Icon(Icons.visibility_outlined), selectedIcon: Icon(Icons.visibility), label: 'دیده‌بان'),
          NavigationDestination(icon: Icon(Icons.filter_alt_outlined), selectedIcon: Icon(Icons.filter_alt), label: 'فیلتر'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'سبد مجازی'),
          NavigationDestination(icon: Icon(Icons.info_outline), label: 'درباره'),
        ],
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('نسخه آزمایشی ۰.۱', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('محیط آموزشی تحلیل بازار؛ اطلاعات این نسخه نمونه هستند و قیمت زنده بورس را نمایش نمی‌دهند.'),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Text('نمای کلی بازار', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Row(children: [
          Expanded(child: MetricCard(title: 'شاخص کل', value: '—', note: 'داده متصل نیست')),
          SizedBox(width: 8),
          Expanded(child: MetricCard(title: 'ارزش معاملات', value: '—', note: 'داده متصل نیست')),
        ]),
        const SizedBox(height: 8),
        const Row(children: [
          Expanded(child: MetricCard(title: 'نمادهای مثبت', value: '—', note: 'داده متصل نیست')),
          SizedBox(width: 8),
          Expanded(child: MetricCard(title: 'نمادهای منفی', value: '—', note: 'داده متصل نیست')),
        ]),
        const SizedBox(height: 18),
        const Text('ابزارهای اصلی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const FeatureTile(icon: Icons.show_chart, title: 'تحلیل تکنیکال', subtitle: 'محاسبه آموزشی RSI، MACD و میانگین متحرک'),
        const FeatureTile(icon: Icons.manage_search, title: 'فیلترنویسی', subtitle: 'جست‌وجوی نمادها بر اساس معیارهای انتخابی'),
        const FeatureTile(icon: Icons.science_outlined, title: 'معاملات مجازی', subtitle: 'تمرین بدون پول واقعی و بدون ارسال سفارش'),
      ],
    );
  }
}

class MetricCard extends StatelessWidget {
  final String title, value, note;
  const MetricCard({super.key, required this.title, required this.value, required this.note});
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(14),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      Text(note, style: Theme.of(context).textTheme.bodySmall),
    ]),
  ));
}

class FeatureTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  const FeatureTile({super.key, required this.icon, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
  ));
}

class WatchlistPage extends StatelessWidget {
  const WatchlistPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: const [
      Text('دیده‌بان نمادها', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      SizedBox(height: 8),
      Text('نمادهای زیر صرفاً نمونه نمایشی هستند؛ قیمت و درصد تغییر واقعی نیست.'),
      SizedBox(height: 12),
      WatchRow(symbol: 'فولاد', company: 'فولاد مبارکه اصفهان'),
      WatchRow(symbol: 'فملی', company: 'ملی صنایع مس ایران'),
      WatchRow(symbol: 'عالیس', company: 'بهار best'),
      WatchRow(symbol: 'فنورد', company: 'نورد و قطعات فولادی'),
    ],
  );
}

class WatchRow extends StatelessWidget {
  final String symbol, company;
  const WatchRow({super.key, required this.symbol, required this.company});
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    title: Text(symbol, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(company),
    trailing: const Text('بدون داده', style: TextStyle(color: Colors.grey)),
  ));
}

class ScreenerPage extends StatefulWidget {
  const ScreenerPage({super.key});
  @override
  State<ScreenerPage> createState() => _ScreenerPageState();
}

class _ScreenerPageState extends State<ScreenerPage> {
  double minVolume = 1;
  bool positiveOnly = false;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('فیلترساز آموزشی', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('فعلاً فیلترها روی داده واقعی اجرا نمی‌شوند؛ این بخش آماده اتصال به موتور داده است.'),
      const SizedBox(height: 20),
      Text('حداقل حجم نسبی: ${minVolume.toStringAsFixed(1)}'),
      Slider(value: minVolume, min: 0, max: 5, divisions: 10, label: minVolume.toStringAsFixed(1),
        onChanged: (v) => setState(() => minVolume = v)),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('فقط نمادهای مثبت'),
        value: positiveOnly,
        onChanged: (v) => setState(() => positiveOnly = v),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('فیلتر نمونه ثبت شد؛ برای نتیجه واقعی باید منبع داده متصل شود.'))),
        icon: const Icon(Icons.search),
        label: const Text('اجرای فیلتر آزمایشی'),
      ),
    ],
  );
}

class PaperPortfolioPage extends StatefulWidget {
  const PaperPortfolioPage({super.key});
  @override
  State<PaperPortfolioPage> createState() => _PaperPortfolioPageState();
}

class _PaperPortfolioPageState extends State<PaperPortfolioPage> {
  double virtualCash = 100000000;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('سبد معاملات مجازی', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('این موجودی کاملاً فرضی است و هیچ ارتباطی با حساب کارگزاری ندارد.'),
      const SizedBox(height: 16),
      Card(child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('موجودی فرضی'),
          const SizedBox(height: 8),
          Text('${virtualCash.toStringAsFixed(0)} ریال', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        ]),
      )),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: () => setState(() => virtualCash = 100000000),
        child: const Text('بازنشانی موجودی مجازی'),
      ),
      const SizedBox(height: 8),
      const Text('ثبت خرید و فروش مجازی و محاسبه سود و زیان در نسخه بعدی اضافه می‌شود.'),
    ],
  );
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('درباره بورس‌یار', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      SizedBox(height: 12),
      Text('بورس‌یار یک ابزار آموزشی برای بررسی بازار سرمایه ایران است.'),
      SizedBox(height: 8),
      Text('نسخه فعلی نمایشی است. برای تحلیل معتبر باید داده‌های رسمی و به‌روز بازار دریافت و صحت‌سنجی شوند.'),
      SizedBox(height: 8),
      Text('این برنامه سفارش واقعی ثبت نمی‌کند و امتیازها یا فیلترها توصیه خرید و فروش نیستند.'),
    ]),
  );
}
