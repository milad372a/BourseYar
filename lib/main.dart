
import 'package:flutter/material.dart';

void main() {
  runApp(const BourseYarApp());
}

class BourseYarApp extends StatelessWidget {
  const BourseYarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'بورس‌یار هوشمند',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.teal,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بورس‌یار هوشمند'),
          centerTitle: true,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: const [
                    Icon(Icons.trending_up, size: 55),
                    SizedBox(height: 12),
                    Text(
                      'دستیار هوشمند بورس ایران',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text('نسخه آزمایشی بورس‌یار'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            feature(Icons.search, 'فیلتر و غربالگری سهام'),
            feature(Icons.show_chart, 'تحلیل تکنیکال'),
            feature(Icons.bar_chart, 'تابلوخوانی'),
            feature(Icons.account_balance_wallet, 'سبد مجازی'),
            feature(Icons.notifications, 'هشدارهای بازار'),
            feature(Icons.history, 'آزمون استراتژی‌ها'),
          ],
        ),
      ),
    );
  }

  static Widget feature(IconData icon, String title) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      ),
    );
  }
}
