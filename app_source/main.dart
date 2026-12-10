import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const CalorieApp());

// ===================== النماذج (Models) =====================

/// أكلة بقيمها الغذائية لكل 100 جرام
class Food {
  final String name;
  final double calories; // سعرات لكل 100 جرام
  final double protein; // بروتين (جرام) لكل 100 جرام

  const Food(this.name, this.calories, this.protein);

  Map<String, dynamic> toJson() =>
      {'name': name, 'cal': calories, 'pro': protein};

  factory Food.fromJson(Map<String, dynamic> j) => Food(
        j['name'] as String,
        (j['cal'] as num).toDouble(),
        (j['pro'] as num).toDouble(),
      );
}

/// وجبة مسجلة: أكلة + كمية بالجرام
class MealEntry {
  final Food food;
  final double grams;

  MealEntry(this.food, this.grams);

  double get calories => food.calories * grams / 100;
  double get protein => food.protein * grams / 100;

  Map<String, dynamic> toJson() => {'food': food.toJson(), 'grams': grams};

  factory MealEntry.fromJson(Map<String, dynamic> j) => MealEntry(
        Food.fromJson(j['food'] as Map<String, dynamic>),
        (j['grams'] as num).toDouble(),
      );
}

/// قائمة أكلات جاهزة (قيم تقريبية لكل 100 جرام)
const List<Food> defaultFoods = [
  Food('صدر فراخ مشوي', 165, 31),
  Food('لحمة مشوية', 250, 26),
  Food('كفتة مشوية', 240, 18),
  Food('بيض مسلوق', 155, 13),
  Food('تونة معلبة (في ماء)', 116, 26),
  Food('جبنة قريش', 98, 11),
  Food('زبادي', 61, 3.5),
  Food('رز مطبوخ', 130, 2.7),
  Food('مكرونة مطبوخة', 158, 5.8),
  Food('عيش بلدي', 270, 9),
  Food('فول مدمس', 110, 7),
  Food('طعمية', 333, 13),
  Food('عدس مطبوخ', 116, 9),
  Food('بطاطس مسلوقة', 87, 1.9),
  Food('موز', 89, 1.1),
  Food('تفاح', 52, 0.3),
];

// ===================== دوال مساعدة =====================

/// تحويل النص لرقم (يقبل الأرقام العربية والفاصلة)
double? parseNum(String s) {
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  var t = s.trim().replaceAll(',', '.').replaceAll('٫', '.');
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(arabicDigits[i], '$i');
  }
  return double.tryParse(t);
}

// ===================== التطبيق =====================

class CalorieApp extends StatelessWidget {
  const CalorieApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'عداد السعرات',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true),
      // اتجاه الواجهة من اليمين لليسار
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  SharedPreferences? prefs;
  DateTime day = DateTime.now();
  List<MealEntry> entries = [];
  List<Food> customFoods = [];
  double goalCal = 2000;
  double goalPro = 100;

  @override
  void initState() {
    super.initState();
    _init();
  }

  // تحميل البيانات المحفوظة عند فتح التطبيق
  Future<void> _init() async {
    final p = await SharedPreferences.getInstance();
    prefs = p;
    goalCal = p.getDouble('goal_cal') ?? 2000;
    goalPro = p.getDouble('goal_pro') ?? 100;
    customFoods = (p.getStringList('custom_foods') ?? [])
        .map((s) => Food.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
    _loadEntries();
    setState(() {});
  }

  String get dayKey {
    final m = day.month.toString().padLeft(2, '0');
    final d = day.day.toString().padLeft(2, '0');
    return 'entries_${day.year}-$m-$d';
  }

  void _loadEntries() {
    final raw = prefs!.getStringList(dayKey) ?? [];
    entries = raw
        .map((s) => MealEntry.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveEntries() async {
    await prefs!
        .setStringList(dayKey, entries.map((e) => jsonEncode(e.toJson())).toList());
  }

  Future<void> _saveCustomFoods() async {
    await prefs!.setStringList(
        'custom_foods', customFoods.map((f) => jsonEncode(f.toJson())).toList());
  }

  List<Food> get allFoods => [...defaultFoods, ...customFoods];

  double get totalCal => entries.fold(0.0, (sum, e) => sum + e.calories);
  double get totalPro => entries.fold(0.0, (sum, e) => sum + e.protein);

  bool get isToday {
    final now = DateTime.now();
    return day.year == now.year && day.month == now.month && day.day == now.day;
  }

  // ---------- اختيار اليوم ----------
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        day = picked;
        _loadEntries();
      });
    }
  }

  // ---------- إضافة وجبة ----------
  Future<void> _showAddMealDialog() async {
    final foods = allFoods;
    Food selected = foods.first;
    final gramsCtrl = TextEditingController();
    String? error;
    bool wantsNewFood = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('إضافة وجبة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<Food>(
                  value: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الأكلة'),
                  items: foods
                      .map((f) => DropdownMenuItem(value: f, child: Text(f.name)))
                      .toList(),
                  onChanged: (f) => setLocal(() => selected = f!),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: gramsCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'الكمية (جرام)',
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('الأكلة مش موجودة؟ أضفها'),
                  onPressed: () {
                    wantsNewFood = true;
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final g = parseNum(gramsCtrl.text);
                if (g == null || g <= 0) {
                  setLocal(() => error = 'اكتب كمية صحيحة');
                  return;
                }
                setState(() => entries.add(MealEntry(selected, g)));
                _saveEntries();
                Navigator.pop(ctx);
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );

    // لو المستخدم اختار إضافة أكلة جديدة، نفتح نافذتها ثم نرجع لنافذة الوجبة
    if (wantsNewFood) {
      await _showNewFoodDialog();
      if (!mounted) return;
      _showAddMealDialog();
    }
  }

  // ---------- إضافة أكلة جديدة ----------
  Future<void> _showNewFoodDialog() async {
    final nameCtrl = TextEditingController();
    final calCtrl = TextEditingController();
    final proCtrl = TextEditingController();
    String? error;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('أكلة جديدة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الأكلة'),
                ),
                TextField(
                  controller: calCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                      const InputDecoration(labelText: 'السعرات لكل 100 جرام'),
                ),
                TextField(
                  controller: proCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'البروتين (جرام) لكل 100 جرام',
                    errorText: error,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final cal = parseNum(calCtrl.text);
                final pro = parseNum(proCtrl.text);
                if (name.isEmpty || cal == null || pro == null || cal < 0 || pro < 0) {
                  setLocal(() => error = 'راجع البيانات المدخلة');
                  return;
                }
                setState(() => customFoods.add(Food(name, cal, pro)));
                _saveCustomFoods();
                Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- تعديل الأهداف ----------
  Future<void> _showGoalsDialog() async {
    final calCtrl = TextEditingController(text: goalCal.round().toString());
    final proCtrl = TextEditingController(text: goalPro.round().toString());

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('هدفك اليومي'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: calCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'السعرات'),
            ),
            TextField(
              controller: proCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'البروتين (جرام)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final c = parseNum(calCtrl.text);
              final p = parseNum(proCtrl.text);
              if (c != null && c > 0 && p != null && p > 0) {
                setState(() {
                  goalCal = c;
                  goalPro = p;
                });
                prefs!.setDouble('goal_cal', c);
                prefs!.setDouble('goal_pro', p);
                Navigator.pop(ctx);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  // ---------- الواجهة ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('عداد السعرات'),
        actions: [
          IconButton(
            tooltip: 'الهدف اليومي',
            icon: const Icon(Icons.flag_outlined),
            onPressed: prefs == null ? null : _showGoalsDialog,
          ),
        ],
      ),
      floatingActionButton: prefs == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _showAddMealDialog,
              icon: const Icon(Icons.add),
              label: const Text('إضافة وجبة'),
            ),
      body: prefs == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // اختيار اليوم
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(
                      isToday
                          ? 'اليوم (${day.day}/${day.month}/${day.year})'
                          : '${day.day}/${day.month}/${day.year}',
                    ),
                  ),
                ),
                // ملخص اليوم
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _progressRow(
                            'السعرات', totalCal, goalCal, 'سعرة', Colors.orange, 0),
                        const SizedBox(height: 16),
                        _progressRow(
                            'البروتين', totalPro, goalPro, 'جم', Colors.red, 1),
                      ],
                    ),
                  ),
                ),
                // قائمة الوجبات
                Expanded(
                  child: entries.isEmpty
                      ? const Center(child: Text('لسه ما سجلتش أي وجبة النهارده'))
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: entries.length,
                          itemBuilder: (context, i) {
                            final e = entries[i];
                            return ListTile(
                              title: Text(e.food.name),
                              subtitle: Text(
                                '${e.grams.round()} جم  •  ${e.calories.round()} سعرة  •  ${e.protein.toStringAsFixed(1)} جم بروتين',
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () {
                                  setState(() => entries.removeAt(i));
                                  _saveEntries();
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _progressRow(String label, double value, double goal, String unit,
      Color color, int decimals) {
    final progress = goal > 0 ? (value / goal).clamp(0.0, 1.0).toDouble() : 0.0;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${value.toStringAsFixed(decimals)} / ${goal.round()} $unit'),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: progress,
          minHeight: 10,
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
      ],
    );
  }
}
