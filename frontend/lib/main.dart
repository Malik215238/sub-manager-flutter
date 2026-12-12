import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;

// Глобальный ключ для управления Scaffold (открытие Drawer)
final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

// Глобальный экземпляр менеджера уведомлений
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

// Глобальный notifier для управления темой приложения
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.dark);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _loadSavedTheme();
  runApp(const SubManagerApp());
  _initBackgroundServices();
}

Future<void> _loadSavedTheme() async {
  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('is_dark_theme') ?? true;
  themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
}

Future<void> _initBackgroundServices() async {
  try {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Moscow'));

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('app_icon');
    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
    );

    debugPrint('✅ Background services initialized successfully');
  } catch (e) {
    debugPrint('❌ Notification init error: $e');
  }
}

class SubManagerApp extends StatelessWidget {
  const SubManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, currentThemeMode, _) {
        return MaterialApp(
          title: 'Sub Manager',
          debugShowCheckedModeBanner: false,
          themeMode: currentThemeMode,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF5F5F5),
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF21A038),
              secondaryContainer: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black87,
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.white,
              elevation: 1,
              titleTextStyle: TextStyle(color: Colors.black87, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            floatingActionButtonTheme: const FloatingActionButtonThemeData(
              backgroundColor: Color(0xFF21A038),
              foregroundColor: Colors.white,
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.grey.shade100,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF121212),
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF21A038),
              secondaryContainer: Color(0xFF1E1E1E),
              surface: Color(0xFF1E1E1E),
              onSurface: Colors.white,
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF121212),
              elevation: 0,
              titleTextStyle: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            floatingActionButtonTheme: const FloatingActionButtonThemeData(
              backgroundColor: Color(0xFF21A038),
              foregroundColor: Colors.white,
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: const Color(0xFF2A2A2A),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              labelStyle: const TextStyle(color: Colors.grey),
            ),
          ),
          home: const AuthWrapper(),
        );
      },
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _isLoading = true;
  int? _userId;
  String? _username;

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _userId = prefs.getInt('user_id');
      _username = prefs.getString('username');
      _isLoading = false;
    });
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_id');
    await prefs.remove('username');
    setState(() {
      _userId = null;
      _username = null;
    });
  }

  void _onAuthSuccess() {
    _checkLoginStatus();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
      );
    }

    if (_userId != null && _username != null) {
      return SubscriptionsScreen(
        userId: _userId!,
        username: _username!,
        onLogout: _logout,
      );
    }

    return AuthScreen(onAuthSuccess: _onAuthSuccess);
  }
}

class AuthScreen extends StatefulWidget {
  final VoidCallback onAuthSuccess;

  const AuthScreen({super.key, required this.onAuthSuccess});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLogin = true;
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  static const String _baseUrl = 'https://sub-manager-malik78.msk1.amvera.tech';

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final url = _isLogin ? '$_baseUrl/api/login' : '$_baseUrl/api/register';

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': _usernameController.text.trim(),
          'password': _passwordController.text,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('user_id', data['user_id'] as int);
        await prefs.setString('username', data['username'] as String);

        if (mounted) {
          widget.onAuthSuccess();
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['error'] ?? 'Ошибка авторизации'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка сети: проверьте подключение'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final iconColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 64, color: iconColor),
                const SizedBox(height: 16),
                Text(
                  'Sub Manager',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: iconColor),
                ),
                const SizedBox(height: 40),
                TextFormField(
                  controller: _usernameController,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(labelText: 'Логин', prefixIcon: Icon(Icons.person, color: Colors.grey)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Введите логин' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(labelText: 'Пароль', prefixIcon: Icon(Icons.lock, color: Colors.grey)),
                  validator: (v) => v == null || v.isEmpty ? 'Введите пароль' : null,
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF21A038),
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isLoading ? null : _submit,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Text(_isLogin ? 'Войти' : 'Зарегистрироваться'),
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: () => setState(() => _isLogin = !_isLogin),
                  child: Text(
                    _isLogin ? 'Нет аккаунта? Создать' : 'Уже есть аккаунт? Войти',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Subscription {
  final int id;
  final String name;
  final double price;
  final String status;
  final String nextPaymentDate;
  final String usageStatus; // Новое поле: active, rare, cancel

  Subscription({
    required this.id,
    required this.name,
    required this.price,
    required this.status,
    required this.nextPaymentDate,
    this.usageStatus = 'active', // По умолчанию активно
  });

  factory Subscription.fromJson(Map<String, dynamic> json) {
    return Subscription(
      id: json['id'] as int,
      name: json['name'] as String,
      price: (json['price'] as num).toDouble(),
      status: json['status'] as String,
      nextPaymentDate: json['next_payment_date'] as String,
      usageStatus: json['usage_status'] ?? 'active',
    );
  }
}

class SubscriptionsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final VoidCallback onLogout;

  const SubscriptionsScreen({
    super.key,
    required this.userId,
    required this.username,
    required this.onLogout,
  });

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  static const String _baseUrl = 'https://sub-manager-malik78.msk1.amvera.tech';
  
  List<Subscription> _subscriptions = [];
  bool _isLoading = true;
  bool _notificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _loadSubscriptions();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
    });
  }

  Future<void> _saveNotificationSetting(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', value);
    setState(() {
      _notificationsEnabled = value;
    });

    if (!value) {
      await flutterLocalNotificationsPlugin.cancelAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Все напоминания отменены')),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Напоминания активированы для новых подписок')),
        );
      }
    }
  }

  Future<void> _deleteAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text('Удалить аккаунт?', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        content: Text('Это действие необратимо. Все ваши подписки будут удалены.', style: TextStyle(color: Colors.grey.shade600)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final response = await http.delete(Uri.parse('$_baseUrl/api/users/${widget.userId}'));
        if (response.statusCode == 200) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.clear();
          await flutterLocalNotificationsPlugin.cancelAll();
          widget.onLogout();
        } else {
          throw Exception('Ошибка сервера при удалении');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _loadSubscriptions() async {
    setState(() => _isLoading = true);
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/subscriptions?user_id=${widget.userId}'));
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _subscriptions = data.map((item) => Subscription.fromJson(item)).toList();
          _isLoading = false;
        });
      } else {
        throw Exception('Ошибка сервера');
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось загрузить данные'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _scheduleNotification(Subscription sub) async {
    if (!_notificationsEnabled) return;

    try {
      final paymentDate = DateTime.parse(sub.nextPaymentDate);
      final now = DateTime.now();
      
      DateTime notificationDate = paymentDate.subtract(const Duration(days: 1));
      notificationDate = DateTime(notificationDate.year, notificationDate.month, notificationDate.day, 10, 0, 0);

      if (notificationDate.isBefore(now)) {
         await _showInstantNotification(sub);
         return;
      }

      final tz.TZDateTime scheduledDate = tz.TZDateTime.from(notificationDate, tz.local);

      await flutterLocalNotificationsPlugin.zonedSchedule(
        id: sub.id,
        title: 'Sub Manager',
        body: 'Завтра списание за ${sub.name}: ${sub.price.toStringAsFixed(2)} ₽',
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'sub_reminder',
            'Напоминания о подписках',
            channelDescription: 'Уведомления о предстоящих оплатах',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dateAndTime,
      );
    } catch (e) {
      debugPrint('❌ Error scheduling notification: $e');
    }
  }

  Future<void> _showInstantNotification(Subscription sub) async {
    try {
      await flutterLocalNotificationsPlugin.show(
        id: 999,
        title: 'Sub Manager',
        body: 'Подписка ${sub.name} добавлена. Напоминание активно!',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'sub_reminder',
            'Напоминания о подписках',
            channelDescription: 'Уведомления о предстоящих оплатах',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (e) {
      debugPrint('❌ Error showing instant notification: $e');
    }
  }

  Future<void> _addSubscription(String name, double price, String date, String usageStatus) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/subscriptions'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': widget.userId,
          'name': name,
          'price': price,
          'next_payment_date': date,
          'usage_status': usageStatus, // Отправляем статус полезности
        }),
      );
      if (response.statusCode == 201) {
        if (mounted) Navigator.pop(context);
        
        final newSub = Subscription(
          id: 0,
          name: name,
          price: price,
          status: 'active',
          nextPaymentDate: date,
          usageStatus: usageStatus,
        );
        
        await _scheduleNotification(newSub);
        _loadSubscriptions();
      } else {
        throw Exception('Ошибка создания');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteSubscription(int id) async {
    try {
      final response = await http.delete(Uri.parse('$_baseUrl/api/subscriptions/$id'));
      if (response.statusCode == 200) {
        await flutterLocalNotificationsPlugin.cancel(id: id);
        _loadSubscriptions();
      } else {
        throw Exception('Ошибка удаления');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  double get _totalAmount => _subscriptions.fold(0.0, (sum, item) => sum + item.price);
  
  // Расчет возможной экономии (сумма подписок со статусом 'cancel')
  double get _potentialSavings => _subscriptions
      .where((sub) => sub.usageStatus == 'cancel')
      .fold(0.0, (sum, item) => sum + item.price);

  Subscription? get _mostExpensiveSub {
    if (_subscriptions.isEmpty) return null;
    return _subscriptions.reduce((a, b) => a.price > b.price ? a : b);
  }

  Map<String, dynamic> _getUrgencyStatus(String dateStr) {
    final now = DateTime.now();
    final paymentDate = DateTime.parse(dateStr);
    final diff = paymentDate.difference(DateTime(now.year, now.month, now.day)).inDays;

    if (diff < 0) return {'text': 'Просрочено', 'color': Colors.redAccent, 'border': Colors.redAccent};
    if (diff == 0) return {'text': 'Списание сегодня', 'color': Colors.orange, 'border': Colors.orange};
    if (diff <= 3) return {'text': 'Скоро списание', 'color': Colors.orangeAccent, 'border': Colors.orangeAccent};
    return {'text': '', 'color': Colors.transparent, 'border': Colors.grey.shade800};
  }

  // Получение цвета и текста для бейджа полезности
  Map<String, dynamic> _getUsageBadge(String status) {
    switch (status) {
      case 'rare':
        return {'text': 'Использую редко', 'color': Colors.orange};
      case 'cancel':
        return {'text': 'Пора отписаться', 'color': Colors.red};
      default: // active
        return {'text': 'Использую активно', 'color': const Color(0xFF21A038)};
    }
  }

  void _showAddDialog() {
    final nameController = TextEditingController();
    final priceController = TextEditingController();
    DateTime? selectedDate;
    String selectedUsageStatus = 'active'; // Значение по умолчанию
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Text('Новая подписка', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                      decoration: const InputDecoration(labelText: 'Название'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                      decoration: const InputDecoration(labelText: 'Цена (₽)'),
                    ),
                    const SizedBox(height: 12),
                    // Выбор статуса полезности
                    DropdownButtonFormField<String>(
                      value: selectedUsageStatus,
                      decoration: InputDecoration(
                        labelText: 'Статус полезности',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: Theme.of(context).inputDecorationTheme.fillColor,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'active', child: Text('Использую активно')),
                        DropdownMenuItem(value: 'rare', child: Text('Использую редко')),
                        DropdownMenuItem(value: 'cancel', child: Text('Пора отписаться')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedUsageStatus = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface, side: BorderSide(color: Colors.grey.shade600)),
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(selectedDate == null ? 'Выбрать дату' : DateFormat('yyyy-MM-dd').format(selectedDate!)),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now().add(const Duration(days: 30)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                          builder: (context, child) => Theme(data: ThemeData(brightness: isDark ? Brightness.dark : Brightness.light), child: child!),
                        );
                        if (picked != null) setDialogState(() => selectedDate = picked);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Отмена', style: TextStyle(color: Colors.grey.shade600)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF21A038), foregroundColor: Colors.white),
                  onPressed: () {
                    if (nameController.text.isEmpty || priceController.text.isEmpty || selectedDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Заполните все поля')));
                      return;
                    }
                    _addSubscription(
                      nameController.text,
                      double.tryParse(priceController.text) ?? 0.0,
                      DateFormat('yyyy-MM-dd').format(selectedDate!),
                      selectedUsageStatus,
                    );
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Sub Manager'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: GestureDetector(
              onTap: () {
                _scaffoldKey.currentState?.openDrawer();
              },
              child: CircleAvatar(
                backgroundColor: const Color(0xFF21A038),
                radius: 20,
                child: const Icon(Icons.person, color: Colors.white, size: 24),
              ),
            ),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        child: SafeArea(
          child: Column(
            children: [
              UserAccountsDrawerHeader(
                accountName: Text(widget.username, style: const TextStyle(fontWeight: FontWeight.bold)),
                accountEmail: Text('${_subscriptions.length} активных подписок', style: TextStyle(color: Colors.grey.shade600)),
                currentAccountPicture: CircleAvatar(
                  backgroundColor: const Color(0xFF21A038),
                  child: const Icon(Icons.person, color: Colors.white, size: 40),
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Статистика', style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Расходы за год', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                                    Text('${(_totalAmount * 12).toStringAsFixed(0)} ₽', style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Самая дорогая', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                                    Text(_mostExpensiveSub != null ? '${_mostExpensiveSub!.name}' : '-', style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Карточка возможной экономии
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.red.withOpacity(0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Возможная экономия', style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                Text('${_potentialSavings.toStringAsFixed(2)} ₽ / мес', style: TextStyle(color: Colors.red, fontSize: 18, fontWeight: FontWeight.bold)),
                                Text('Если отписаться от ненужного', style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(color: Colors.grey),
                    SwitchListTile(
                      title: Text('Тёмная тема', style: TextStyle(color: textColor)),
                      subtitle: Text('Переключить оформление', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                      value: isDark,
                      activeColor: const Color(0xFF21A038),
                      onChanged: (bool value) async {
                        themeNotifier.value = value ? ThemeMode.dark : ThemeMode.light;
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool('is_dark_theme', value);
                      },
                    ),
                    SwitchListTile(
                      title: Text('Уведомления о списаниях', style: TextStyle(color: textColor)),
                      subtitle: Text('Напоминать за 1 день до оплаты', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                      value: _notificationsEnabled,
                      activeColor: const Color(0xFF21A038),
                      onChanged: (bool value) {
                        _saveNotificationSetting(value);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.notifications_active, color: Color(0xFF21A038)),
                      title: Text('Проверить уведомление', style: TextStyle(color: textColor)),
                      subtitle: const Text('Отправить тестовый пуш', style: TextStyle(fontSize: 12)),
                      onTap: () async {
                        await flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
                                AndroidFlutterLocalNotificationsPlugin>()
                            ?.requestNotificationsPermission();
                        
                        await flutterLocalNotificationsPlugin.show(
                          id: 888,
                          title: 'Тест Sub Manager',
                          body: 'Если вы видите это сообщение, уведомления работают!',
                          notificationDetails: const NotificationDetails(
                            android: AndroidNotificationDetails(
                              'sub_reminder',
                              'Напоминания о подписках',
                              importance: Importance.high,
                              priority: Priority.high,
                            ),
                          ),
                        );
                        if (mounted) Navigator.pop(context);
                      },
                    ),
                    const Divider(color: Colors.grey),
                    ListTile(
                      leading: const Icon(Icons.logout, color: Colors.grey),
                      title: Text('Выйти из аккаунта', style: TextStyle(color: textColor)),
                      onTap: widget.onLogout,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.withOpacity(0.1),
                    foregroundColor: Colors.red,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  icon: const Icon(Icons.delete_forever),
                  label: const Text('Удалить аккаунт'),
                  onPressed: _deleteAccount,
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
          : RefreshIndicator(
              onRefresh: _loadSubscriptions,
              color: Theme.of(context).colorScheme.primary,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildSummaryCard(),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text('Активные сервисы', style: TextStyle(fontSize: 16, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
                  ),
                  if (_subscriptions.isEmpty)
                    Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('Список пуст', style: TextStyle(color: Colors.grey.shade600))))
                  else
                    ..._subscriptions.map((sub) => _buildCard(sub)).toList(),
                  const SizedBox(height: 80),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddDialog,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildSummaryCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF21A038).withOpacity(0.3), width: 1),
        boxShadow: isDark ? [] : [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Общие расходы / мес', style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_totalAmount.toStringAsFixed(2)} ₽',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 32, fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF21A038).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_subscriptions.length} сервисов',
                  style: const TextStyle(color: Color(0xFF21A038), fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCard(Subscription sub) {
    final urgency = _getUrgencyStatus(sub.nextPaymentDate);
    final isUrgent = urgency['text'].isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final usageBadge = _getUsageBadge(sub.usageStatus);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: urgency['border'], width: isUrgent ? 1.5 : 1),
        boxShadow: isDark ? [] : [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 5)],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: isUrgent ? urgency['color'].withOpacity(0.15) : const Color(0xFF21A038).withOpacity(0.15),
              child: Text(
                sub.name[0].toUpperCase(),
                style: TextStyle(
                  color: isUrgent ? urgency['color'] : const Color(0xFF21A038),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(sub.name, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.event, size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(sub.nextPaymentDate, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Бейдж полезности
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: usageBadge['color'].withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      usageBadge['text'],
                      style: TextStyle(color: usageBadge['color'], fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (isUrgent) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: urgency['color'].withOpacity(0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        urgency['text'],
                        style: TextStyle(color: urgency['color'], fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${sub.price.toStringAsFixed(2)} ₽',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  color: Colors.grey.shade600,
                  onPressed: () => _deleteSubscription(sub.id),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}