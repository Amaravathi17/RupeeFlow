import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'bill_reminder_screen.dart';
import 'split_expense_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'receipt_scanner_service.dart';
import 'profile_image_service.dart';
import 'app_lock_wrapper.dart';
import 'notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

    // Initialize notifications
    await NotificationService.init();

    // Firestore Offline Persistence & Unlimited Local Cache
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (e) {
    debugPrint('Web / platform init skipped: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ThemeMode _themeMode = ThemeMode.light;

  void updateTheme(ThemeMode mode) {
    setState(() => _themeMode = mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0D9488),
        useMaterial3: true,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF0D9488),
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: AuthGate(onThemeChanged: updateTheme),
    );
  }
}

class AuthGate extends StatelessWidget {
  final ValueChanged<ThemeMode> onThemeChanged;

  const AuthGate({super.key, required this.onThemeChanged});

  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isEmpty) {
      return const AuthPage();
    }
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData) {
          return AppLockWrapper(
            child: HomePage(onThemeChanged: onThemeChanged),
          );
        }
        return const AuthPage();
      },
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  bool isLogin = true;
  bool isLoading = false;
  bool obscurePassword = true;

  Future<void> submit() async {
    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirmPassword = confirmPasswordController.text;

    if (email.isEmpty || password.isEmpty) {
      showMessage('Please enter email and password.');
      return;
    }
    if (!isLogin && password != confirmPassword) {
      showMessage('Passwords do not match.');
      return;
    }
    if (password.length < 6) {
      showMessage('Password must be at least 6 characters.');
      return;
    }

    if (Firebase.apps.isEmpty) {
      showMessage('Firebase is not configured for Web preview.');
      return;
    }

    setState(() => isLoading = true);
    try {
      if (isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      }
    } on FirebaseAuthException catch (error) {
      String message;
      switch (error.code) {
        case 'email-already-in-use':
          message = 'This email is already registered. Please log in.';
          break;
        case 'invalid-email':
          message = 'Please enter a valid email address.';
          break;
        case 'weak-password':
          message = 'Choose a stronger password.';
          break;
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          message = 'Incorrect email or password.';
          break;
        case 'network-request-failed':
          message = 'Network error. Check your internet connection.';
          break;
        default:
          message = error.message ?? 'Authentication failed.';
      }
      showMessage(message);
    } catch (error) {
      showMessage('Something went wrong: $error');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.account_balance_wallet,
                      size: 64,
                      color: Colors.teal,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isLogin ? 'Welcome Back' : 'Create Account',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isLogin
                          ? 'Login to your Expense Tracker'
                          : 'Sign up to start tracking your money',
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => obscurePassword = !obscurePassword,
                          ),
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                        ),
                      ),
                    ),
                    if (!isLogin) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: confirmPasswordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm Password',
                          prefixIcon: Icon(Icons.lock_reset),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: isLoading ? null : submit,
                        child: isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(isLogin ? 'Login' : 'Sign Up'),
                      ),
                    ),
                    TextButton(
                      onPressed: isLoading
                          ? null
                          : () => setState(() {
                              isLogin = !isLogin;
                              confirmPasswordController.clear();
                            }),
                      child: Text(
                        isLogin
                            ? "Don't have an account? Sign up"
                            : 'Already have an account? Login',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Expense {
  String id;
  String title;
  String category;
  double amount;
  DateTime date;

  Expense({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
  });
}

class Income {
  String id;
  String title;
  double amount;
  DateTime date;

  Income({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
  });
}

class SavingsGoal {
  String id;
  String title;
  double targetAmount;
  double savedAmount;

  SavingsGoal({
    required this.id,
    required this.title,
    required this.targetAmount,
    required this.savedAmount,
  });
}

IconData getCategoryIcon(String category) {
  switch (category) {
    case 'Food':
      return Icons.restaurant_rounded;
    case 'Travel':
      return Icons.directions_car_rounded;
    case 'Shopping':
      return Icons.shopping_bag_rounded;
    case 'Bills':
      return Icons.receipt_long_rounded;
    case 'Savings':
      return Icons.savings_rounded;
    default:
      return Icons.category_rounded;
  }
}

class HomePage extends StatefulWidget {
  final ValueChanged<ThemeMode> onThemeChanged;

  const HomePage({super.key, required this.onThemeChanged});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const String _budgetStorageKey = 'rupeeflow_monthly_budget';

  final List<Expense> expenses = [];
  final List<Income> incomes = [];
  final List<SavingsGoal> savingsGoals = [];

  final titleController = TextEditingController();
  final amountController = TextEditingController();

  int _currentTabIndex = 0;
  bool isLoading = true;
  DateTime _selectedDate = DateTime.now();
  Uint8List? _profileImageBytes;
  double _monthlyBudget = 0.0;
  String _displayName = '';

  String get _userNameStorageKey => 'rupeeflow_user_name_${currentUser.uid}';

  String get _resolvedUserName {
    if (_displayName.trim().isNotEmpty) return _displayName.trim();
    final firebaseName = currentUser.displayName;
    if (firebaseName != null && firebaseName.trim().isNotEmpty) {
      return firebaseName.trim();
    }
    return currentUser.email?.split('@').first ?? 'User';
  }

  void _goToPreviousMonth() {
    setState(() {
      _selectedDate = DateTime(_selectedDate.year, _selectedDate.month - 1);
    });
  }

  void _goToNextMonth() {
    setState(() {
      _selectedDate = DateTime(_selectedDate.year, _selectedDate.month + 1);
    });
  }

  String _getMonthYearString(DateTime date) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  DateTime _getEntryDateForSelectedMonth() {
    final now = DateTime.now();
    if (_selectedDate.year == now.year && _selectedDate.month == now.month) {
      return now;
    }
    return DateTime(_selectedDate.year, _selectedDate.month, 1, now.hour, now.minute);
  }

  DateTime _parseFirestoreDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime(2000);
    return DateTime(2000);
  }

  User get currentUser => FirebaseAuth.instance.currentUser!;

  CollectionReference get expenseCollection => FirebaseFirestore.instance
      .collection('users')
      .doc(currentUser.uid)
      .collection('expenses');

  CollectionReference get incomeCollection => FirebaseFirestore.instance
      .collection('users')
      .doc(currentUser.uid)
      .collection('incomes');

  CollectionReference get savingsGoalCollection => FirebaseFirestore.instance
      .collection('users')
      .doc(currentUser.uid)
      .collection('savings_goals');

  final Map<String, Color> colors = {
    'Food': const Color(0xFFF97316),
    'Travel': const Color(0xFF3B82F6),
    'Shopping': const Color(0xFFA855F7),
    'Bills': const Color(0xFFEF4444),
    'Other': const Color(0xFF14B8A6),
  };

  @override
  void initState() {
    super.initState();
    _loadLocalPreferences();
    loadTransactions();
  }

  Future<void> _loadLocalPreferences() async {
    final imageBytes = await ProfileImageService.loadProfileImage();
    final prefs = await SharedPreferences.getInstance();
    final savedBudget = prefs.getDouble(_budgetStorageKey) ?? 0.0;
    final savedName = prefs.getString(_userNameStorageKey) ?? '';
    if (!mounted) return;
    setState(() {
      _profileImageBytes = imageBytes;
      _monthlyBudget = savedBudget;
      _displayName = savedName;
    });
  }

  Future<void> _editUserName() async {
    final nameController = TextEditingController(text: _resolvedUserName);

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit Your Name'),
          content: TextField(
            controller: nameController,
            textCapitalization: TextCapitalization.words,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Display Name',
              prefixIcon: Icon(Icons.person_outline_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final trimmed = nameController.text.trim();
                if (trimmed.isEmpty) {
                  showMessage('Please enter a valid name');
                  return;
                }
                Navigator.pop(dialogContext, trimmed);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (newName != null && newName.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userNameStorageKey, newName);
      try {
        await currentUser.updateDisplayName(newName);
      } catch (_) {}
      if (!mounted) return;
      setState(() => _displayName = newName);
      showMessage('Name updated to $newName');
    }
  }

  Future<void> _showProfilePhotoOptions() async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              const Text(
                'Profile Photo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: Colors.teal),
                title: const Text('Choose from Gallery'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final bytes = await ProfileImageService.pickAndSaveProfileImage(
                    source: ImageSource.gallery,
                  );
                  if (bytes != null && mounted) {
                    setState(() => _profileImageBytes = bytes);
                    showMessage('Profile photo updated');
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: Colors.teal),
                title: const Text('Take a Photo'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final bytes = await ProfileImageService.pickAndSaveProfileImage(
                    source: ImageSource.camera,
                  );
                  if (bytes != null && mounted) {
                    setState(() => _profileImageBytes = bytes);
                    showMessage('Profile photo updated');
                  }
                },
              ),
              if (_profileImageBytes != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  title: const Text(
                    'Remove Photo',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await ProfileImageService.clearProfileImage();
                    if (mounted) {
                      setState(() => _profileImageBytes = null);
                      showMessage('Profile photo removed');
                    }
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editMonthlyBudget() async {
    amountController.text = _monthlyBudget > 0 ? _monthlyBudget.toStringAsFixed(0) : '';

    final newBudget = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Set Monthly Budget'),
          content: TextField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monthly Spending Limit (₹)',
              prefixIcon: Icon(Icons.account_balance_wallet_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final val = double.tryParse(amountController.text.trim());
                if (val == null || !val.isFinite || val <= 0) {
                  showMessage('Enter a valid budget greater than zero');
                  return;
                }
                Navigator.pop(dialogContext, val);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    amountController.clear();
    if (newBudget != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_budgetStorageKey, newBudget);
      if (!mounted) return;
      setState(() => _monthlyBudget = newBudget);
      showMessage('Monthly budget updated');
    }
  }

  Future<void> loadTransactions() async {
    try {
      final expenseSnapshot = await expenseCollection.get();
      final incomeSnapshot = await incomeCollection.get();
      final savingsSnapshot = await savingsGoalCollection.get();

      final loadedExpenses = expenseSnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Expense(
          id: doc.id,
          title: data['title'] as String? ?? '',
          category: data['category'] as String? ?? 'Other',
          amount: (data['amount'] as num?)?.toDouble() ?? 0,
          date: _parseFirestoreDate(data['createdAt'] ?? data['date']),
        );
      }).toList();

      final loadedIncomes = incomeSnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Income(
          id: doc.id,
          title: data['title'] as String? ?? '',
          amount: (data['amount'] as num?)?.toDouble() ?? 0,
          date: _parseFirestoreDate(data['createdAt'] ?? data['date']),
        );
      }).toList();

      final loadedSavingsGoals = savingsSnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return SavingsGoal(
          id: doc.id,
          title: data['title'] as String? ?? '',
          targetAmount: (data['targetAmount'] as num?)?.toDouble() ?? 0,
          savedAmount: (data['savedAmount'] as num?)?.toDouble() ?? 0,
        );
      }).toList();

      if (!mounted) return;

      setState(() {
        expenses
          ..clear()
          ..addAll(loadedExpenses);

        incomes
          ..clear()
          ..addAll(loadedIncomes);

        savingsGoals
          ..clear()
          ..addAll(loadedSavingsGoals);

        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => isLoading = false);
      showMessage('Could not load your records: $error');
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }

  List<Expense> get monthlyExpenses {
    return expenses.where((e) {
      return e.date.year == _selectedDate.year && e.date.month == _selectedDate.month;
    }).toList();
  }

  List<Income> get monthlyIncomes {
    return incomes.where((i) {
      return i.date.year == _selectedDate.year && i.date.month == _selectedDate.month;
    }).toList();
  }

  // 1. Selected month regular expenses (excluding 'Savings' transfers)
  double get total {
    return monthlyExpenses
        .where((e) => e.category != 'Savings')
        .fold(0.0, (prev, expense) => prev + expense.amount);
  }

  // 2. Selected month income
  double get totalIncome {
    return monthlyIncomes.fold(0.0, (prev, income) => prev + income.amount);
  }

  // 3. Selected month savings deposits (logged as 'Savings' in monthlyExpenses)
  double get totalSavings {
    return monthlyExpenses
        .where((e) => e.category == 'Savings')
        .fold(0.0, (prev, expense) => prev + expense.amount);
  }

  // 4. All-time cumulative savings across all goals (visible in Savings Goals header)
  double get allTimeSavings {
    return savingsGoals.fold(
      0.0,
      (prev, goal) => prev + goal.savedAmount,
    );
  }

  // 5. Carry-forward balance from all previous months
  double get carryForwardBalance {
    final startOfSelectedMonth =
        DateTime(_selectedDate.year, _selectedDate.month, 1);

    final pastIncome = incomes
        .where((i) => i.date.isBefore(startOfSelectedMonth))
        .fold(0.0, (prev, i) => prev + i.amount);

    final pastOutflow = expenses
        .where((e) => e.date.isBefore(startOfSelectedMonth))
        .fold(0.0, (prev, e) => prev + e.amount);

    return pastIncome - pastOutflow;
  }

  // 6. Final Available Balance = Last Month Carry-Forward + This Month Income - This Month Expenses - This Month Saved
  double get balance =>
      carryForwardBalance + totalIncome - total - totalSavings;

  Future<void> refreshDashboard() async {
    if (!mounted) return;
    setState(() => isLoading = true);
    await loadTransactions();
    if (!mounted) return;
    showMessage('Dashboard refreshed');
  }

  Future<void> addIncome() async {
    titleController.clear();
    amountController.clear();
    DateTime pickedDate = _getEntryDateForSelectedMonth();

    final result = await showDialog<Income>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              scrollable: true,
              title: const Text('Add Income'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Income Source'),
                  ),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today_rounded, color: Colors.teal),
                    title: Text(
                      'Date: ${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final chosen = await showDatePicker(
                          context: dialogContext,
                          initialDate: pickedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (chosen != null) {
                          setDialogState(() => pickedDate = chosen);
                        }
                      },
                      child: const Text('Change'),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = titleController.text.trim();
                    final amount = double.tryParse(amountController.text.trim());
                    if (name.isEmpty || amount == null || !amount.isFinite || amount <= 0) {
                      showMessage('Enter valid details');
                      return;
                    }
                    Navigator.pop(
                      dialogContext,
                      Income(id: '', title: name, amount: amount, date: pickedDate),
                    );
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (result != null) {
      try {
        final doc = await incomeCollection.add({
          'title': result.title,
          'amount': result.amount,
          'createdAt': Timestamp.fromDate(result.date),
        });
        if (!mounted) return;
        setState(
          () => incomes.add(
            Income(
              id: doc.id,
              title: result.title,
              amount: result.amount,
              date: result.date,
            ),
          ),
        );
      } catch (error) {
        showMessage('Could not save income: $error');
      }
    }
    titleController.clear();
    amountController.clear();
  }

  Future<void> editIncome(Income income) async {
    titleController.text = income.title;
    amountController.text = income.amount.toString();
    DateTime pickedDate = income.date;

    final updatedIncome = await showDialog<Income>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              scrollable: true,
              title: const Text('Edit Income'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Income Source'),
                  ),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today_rounded, color: Colors.teal),
                    title: Text(
                      'Date: ${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final chosen = await showDatePicker(
                          context: dialogContext,
                          initialDate: pickedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (chosen != null) {
                          setDialogState(() => pickedDate = chosen);
                        }
                      },
                      child: const Text('Change'),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = titleController.text.trim();
                    final amount = double.tryParse(amountController.text.trim());
                    if (name.isEmpty || amount == null || !amount.isFinite || amount <= 0) {
                      showMessage('Enter valid details');
                      return;
                    }
                    Navigator.pop(
                      dialogContext,
                      Income(id: income.id, title: name, amount: amount, date: pickedDate),
                    );
                  },
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (updatedIncome != null) {
      try {
        await incomeCollection.doc(income.id).update({
          'title': updatedIncome.title,
          'amount': updatedIncome.amount,
          'createdAt': Timestamp.fromDate(updatedIncome.date),
        });
        if (!mounted) return;
        setState(() {
          income.title = updatedIncome.title;
          income.amount = updatedIncome.amount;
          income.date = updatedIncome.date;
        });
      } catch (error) {
        showMessage('Could not update income: $error');
      }
    }
    titleController.clear();
    amountController.clear();
  }

  Future<void> deleteIncome(Income income) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Income?'),
        content: Text('Are you sure you want to delete "${income.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      try {
        await incomeCollection.doc(income.id).delete();
        if (!mounted) return;
        setState(() => incomes.remove(income));
      } catch (error) {
        showMessage('Could not delete income: $error');
      }
    }
  }

  Future<void> addExpense() async {
    titleController.clear();
    amountController.clear();
    String selectedCategory = 'Food';
    DateTime pickedDate = _getEntryDateForSelectedMonth();

    void applyScannedReceipt(
      ScannedReceipt? scanned,
      void Function(void Function()) setDialogState,
    ) {
      if (scanned == null) return;
      setDialogState(() {
        if (scanned.merchant != null && scanned.merchant!.isNotEmpty) {
          titleController.text = scanned.merchant!;
        }
        if (scanned.totalAmount != null) {
          amountController.text = scanned.totalAmount!.toStringAsFixed(2);
        }
        if (scanned.category != null && colors.containsKey(scanned.category)) {
          selectedCategory = scanned.category!;
        }
      });
    }

    final result = await showDialog<Expense>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              scrollable: true,
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Add Expense'),
                  IconButton(
                    tooltip: 'Scan Receipt Camera',
                    icon: const Icon(Icons.document_scanner_rounded, color: Colors.teal),
                    onPressed: () async {
                      final scanned =
                          await ReceiptScannerService.scanReceipt(ImageSource.camera);
                      applyScannedReceipt(scanned, setDialogState);
                    },
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final scanned =
                            await ReceiptScannerService.scanReceipt(ImageSource.gallery);
                        applyScannedReceipt(scanned, setDialogState);
                      },
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Autofill from Receipt Image'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: 'Expense Name / Merchant'),
                    ),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount (₹)'),
                    ),
                    const SizedBox(height: 15),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: colors.keys.map((item) {
                        final color = colors[item] ?? Colors.teal;
                        return DropdownMenuItem(
                          value: item,
                          child: Row(
                            children: [
                              Icon(getCategoryIcon(item), size: 18, color: color),
                              const SizedBox(width: 8),
                              Text(item),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedCategory = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_rounded, color: Colors.teal),
                      title: Text(
                        'Date: ${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          final chosen = await showDatePicker(
                            context: dialogContext,
                            initialDate: pickedDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (chosen != null) {
                            setDialogState(() => pickedDate = chosen);
                          }
                        },
                        child: const Text('Change'),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = titleController.text.trim();
                    final amount = double.tryParse(amountController.text.trim());
                    if (name.isEmpty || amount == null || !amount.isFinite || amount <= 0) {
                      showMessage('Enter valid details');
                      return;
                    }
                    Navigator.pop(
                      dialogContext,
                      Expense(
                        id: '',
                        title: name,
                        category: selectedCategory,
                        amount: amount,
                        date: pickedDate,
                      ),
                    );
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (result != null) {
      try {
        final doc = await expenseCollection.add({
          'title': result.title,
          'category': result.category,
          'amount': result.amount,
          'createdAt': Timestamp.fromDate(result.date),
        });
        if (!mounted) return;
        setState(
          () => expenses.add(
            Expense(
              id: doc.id,
              title: result.title,
              category: result.category,
              amount: result.amount,
              date: result.date,
            ),
          ),
        );
      } catch (error) {
        showMessage('Could not save expense: $error');
      }
    }
    titleController.clear();
    amountController.clear();
  }

  Future<void> editExpense(Expense expense) async {
    titleController.text = expense.title;
    amountController.text = expense.amount.toString();
    String selectedCategory = colors.containsKey(expense.category) ? expense.category : 'Other';
    DateTime pickedDate = expense.date;

    final updatedExpense = await showDialog<Expense>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              scrollable: true,
              title: const Text('Edit Expense'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: 'Expense Name'),
                    ),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount (₹)'),
                    ),
                    const SizedBox(height: 15),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: colors.keys.map((item) {
                        final color = colors[item] ?? Colors.teal;
                        return DropdownMenuItem(
                          value: item,
                          child: Row(
                            children: [
                              Icon(getCategoryIcon(item), size: 18, color: color),
                              const SizedBox(width: 8),
                              Text(item),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedCategory = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_rounded, color: Colors.teal),
                      title: Text(
                        'Date: ${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          final chosen = await showDatePicker(
                            context: dialogContext,
                            initialDate: pickedDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (chosen != null) {
                            setDialogState(() => pickedDate = chosen);
                          }
                        },
                        child: const Text('Change'),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = titleController.text.trim();
                    final amount = double.tryParse(amountController.text.trim());
                    if (name.isEmpty || amount == null || !amount.isFinite || amount <= 0) {
                      showMessage('Enter valid details');
                      return;
                    }
                    Navigator.pop(
                      dialogContext,
                      Expense(
                        id: expense.id,
                        title: name,
                        category: selectedCategory,
                        amount: amount,
                        date: pickedDate,
                      ),
                    );
                  },
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (updatedExpense != null) {
      try {
        await expenseCollection.doc(expense.id).update({
          'title': updatedExpense.title,
          'category': updatedExpense.category,
          'amount': updatedExpense.amount,
          'createdAt': Timestamp.fromDate(updatedExpense.date),
        });
        if (!mounted) return;
        setState(() {
          expense.title = updatedExpense.title;
          expense.category = updatedExpense.category;
          expense.amount = updatedExpense.amount;
          expense.date = updatedExpense.date;
        });
      } catch (error) {
        showMessage('Could not update expense: $error');
      }
    }
    titleController.clear();
    amountController.clear();
  }

  Future<void> deleteExpense(Expense expense) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: Text('Are you sure you want to delete "${expense.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      try {
        await expenseCollection.doc(expense.id).delete();

        // If this was a Savings deposit entry, also roll back the matching goal's savedAmount
        if (expense.category == 'Savings' && expense.title.startsWith('Saved: ')) {
          final goalName = expense.title.replaceFirst('Saved: ', '').trim();
          final idx = savingsGoals.indexWhere((g) => g.title == goalName);
          if (idx != -1) {
            final goal = savingsGoals[idx];
            final updatedSaved = (goal.savedAmount - expense.amount).clamp(0.0, double.infinity);
            await savingsGoalCollection.doc(goal.id).update({'savedAmount': updatedSaved});
            goal.savedAmount = updatedSaved;
          }
        }

        if (!mounted) return;
        setState(() => expenses.remove(expense));
      } catch (error) {
        showMessage('Could not delete transaction: $error');
      }
    }
  }

  Future<void> addSavingsGoal() async {
    titleController.clear();
    amountController.clear();

    final result = await showDialog<SavingsGoal>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Savings Goal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Goal Name'),
              ),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Target Amount (₹)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final name = titleController.text.trim();
                final amount = double.tryParse(amountController.text.trim());

                if (name.isEmpty) {
                  showMessage('Please enter a goal name');
                  return;
                }
                if (amount == null || !amount.isFinite || amount <= 0) {
                  showMessage('Target amount must be greater than zero');
                  return;
                }

                Navigator.pop(
                  dialogContext,
                  SavingsGoal(
                    id: '',
                    title: name,
                    targetAmount: amount,
                    savedAmount: 0,
                  ),
                );
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;

    if (result != null) {
      try {
        final doc = await savingsGoalCollection.add({
          'title': result.title,
          'targetAmount': result.targetAmount,
          'savedAmount': result.savedAmount,
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (!mounted) return;

        setState(() {
          savingsGoals.add(
            SavingsGoal(
              id: doc.id,
              title: result.title,
              targetAmount: result.targetAmount,
              savedAmount: result.savedAmount,
            ),
          );
        });

        showMessage('Savings goal added successfully!');
      } catch (error) {
        if (!mounted) return;
        showMessage('Could not save savings goal: $error');
      }
    }

    titleController.clear();
    amountController.clear();
  }

  Future<void> addMoneyToGoal(SavingsGoal goal) async {
    amountController.clear();

    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('Deposit to ${goal.title}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Will be listed under ${_getMonthYearString(_selectedDate)} transactions',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Enter Amount (₹)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = double.tryParse(amountController.text.trim());

                if (value == null || !value.isFinite || value <= 0) {
                  showMessage('Enter an amount greater than zero');
                  return;
                }

                final remainingForGoal =
                    (goal.targetAmount - goal.savedAmount).clamp(0.0, double.infinity);

                if (remainingForGoal <= 0) {
                  showMessage('This savings goal is already completed');
                  return;
                }

                if (value > remainingForGoal) {
                  showMessage(
                    'You can add up to ₹${remainingForGoal.toStringAsFixed(2)} for this goal',
                  );
                  return;
                }

                if (value > balance) {
                  showMessage(
                    'Insufficient remaining balance. Available: ₹${balance.toStringAsFixed(2)}',
                  );
                  return;
                }

                Navigator.pop(dialogContext, value);
              },
              child: const Text('Deposit'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;

    if (amount != null) {
      try {
        if (amount > balance) {
          showMessage('Your available balance has changed. Please try again.');
          return;
        }

        final remainingForGoal =
            (goal.targetAmount - goal.savedAmount).clamp(0.0, double.infinity);

        if (amount > remainingForGoal) {
          showMessage('This amount is higher than the goal amount remaining.');
          return;
        }

        final newSavedAmount = goal.savedAmount + amount;
        final depositDate = _getEntryDateForSelectedMonth();

        await savingsGoalCollection.doc(goal.id).update({
          'savedAmount': newSavedAmount,
        });

        // Also record this deposit in the selected month's transactions as 'Savings'
        final expDoc = await expenseCollection.add({
          'title': 'Saved: ${goal.title}',
          'category': 'Savings',
          'amount': amount,
          'createdAt': Timestamp.fromDate(depositDate),
        });

        if (!mounted) return;

        setState(() {
          goal.savedAmount = newSavedAmount;
          expenses.add(
            Expense(
              id: expDoc.id,
              title: 'Saved: ${goal.title}',
              category: 'Savings',
              amount: amount,
              date: depositDate,
            ),
          );
        });

        showMessage('Saved ₹${amount.toStringAsFixed(0)} to ${goal.title}!');
      } catch (error) {
        if (!mounted) return;
        showMessage('Could not add money: $error');
      }
    }

    amountController.clear();
  }

  Future<void> editSavingsGoal(SavingsGoal goal) async {
    titleController.text = goal.title;
    amountController.text = goal.targetAmount.toString();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Savings Goal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Goal Name'),
            ),
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Target Amount'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result != true) return;

    final name = titleController.text.trim();
    final target = double.tryParse(amountController.text.trim());

    if (name.isEmpty) {
      showMessage('Please enter a goal name');
      return;
    }

    if (target == null || !target.isFinite || target <= 0) {
      showMessage('Target amount must be greater than zero');
      return;
    }

    if (target < goal.savedAmount) {
      showMessage(
        'Target amount cannot be less than the amount already saved (₹${goal.savedAmount.toStringAsFixed(2)})',
      );
      return;
    }

    try {
      await savingsGoalCollection.doc(goal.id).update({
        'title': name,
        'targetAmount': target,
      });

      if (!mounted) return;
      setState(() {
        goal.title = name;
        goal.targetAmount = target;
      });

      showMessage('Savings goal updated');
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  Future<void> deleteSavingsGoal(SavingsGoal goal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Savings Goal'),
        content: Text('Are you sure you want to delete "${goal.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await savingsGoalCollection.doc(goal.id).delete();

      if (!mounted) return;
      setState(() {
        savingsGoals.removeWhere((item) => item.id == goal.id);
      });

      showMessage('Savings goal deleted');
    } catch (e) {
      showMessage('Error: $e');
    }
  }

  void _openAllTransactions() {
    final allColors = <String, Color>{
      ...colors,
      'Savings': const Color(0xFF0284C7),
    };
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AllTransactionsScreen(
          monthLabel: _getMonthYearString(_selectedDate),
          expenses: monthlyExpenses,
          colors: allColors,
          onEdit: (expense) async {
            if (expense.category == 'Savings') {
              showMessage('Savings deposits can be managed from Savings Goals');
              return;
            }
            await editExpense(expense);
          },
          onDelete: (expense) async {
            await deleteExpense(expense);
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    titleController.dispose();
    amountController.dispose();
    super.dispose();
  }

  Widget _buildProfileAvatar({double radius = 18}) {
    return GestureDetector(
      onTap: _showProfilePhotoOptions,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF0D9488), width: 2),
        ),
        child: CircleAvatar(
          radius: radius,
          backgroundColor: const Color(0xFF0D9488).withValues(alpha: 0.15),
          backgroundImage:
              _profileImageBytes != null ? MemoryImage(_profileImageBytes!) : null,
          child: _profileImageBytes == null
              ? Icon(Icons.person_rounded, size: radius + 2, color: const Color(0xFF0F766E))
              : null,
        ),
      ),
    );
  }

  Widget _buildHomeBody(
    bool isDark,
    List<Expense> currentMonthlyExpenses,
    List<Income> currentMonthlyIncomes,
    Map<String, double> categoryTotals,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 92),
      children: [
        // 0. Month Navigation Switcher
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1A1F24) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF0D9488).withValues(alpha: isDark ? 0.25 : 0.18),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded, color: Color(0xFF0D9488)),
                onPressed: _goToPreviousMonth,
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF0D9488).withValues(alpha: 0.16),
                      const Color(0xFF14B8A6).withValues(alpha: 0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_rounded, size: 16, color: Color(0xFF0D9488)),
                    const SizedBox(width: 8),
                    Text(
                      _getMonthYearString(_selectedDate),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded, color: Color(0xFF0D9488)),
                onPressed: _goToNextMonth,
              ),
            ],
          ),
        ),

        // 1. Financial Wallet Card (with Last Month Carry-Forward Pill)
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF0D9488), Color(0xFF2DD4BF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0D9488).withValues(alpha: 0.32),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total Balance',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Prev Bal: ${carryForwardBalance >= 0 ? '+' : ''}₹${carryForwardBalance.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '₹${balance.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildBalanceSubItem(
                      icon: Icons.arrow_downward_rounded,
                      color: const Color(0xFF86EFAC),
                      title: 'Income',
                      amount: totalIncome,
                    ),
                    Container(width: 1, height: 30, color: Colors.white24),
                    _buildBalanceSubItem(
                      icon: Icons.arrow_upward_rounded,
                      color: const Color(0xFFFDBA74),
                      title: 'Expenses',
                      amount: total,
                    ),
                    Container(width: 1, height: 30, color: Colors.white24),
                    _buildBalanceSubItem(
                      icon: Icons.savings_outlined,
                      color: const Color(0xFF7DD3FC),
                      title: 'Saved (Mo)',
                      amount: totalSavings,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 1b. Monthly Budget Progress Card
        _buildMonthlyBudgetCard(isDark),

        const SizedBox(height: 16),

        // 2. Colorful Quick Action Pills
        Row(
          children: [
            Expanded(
              child: _buildActionPill(
                label: 'Income',
                icon: Icons.add_circle_outline_rounded,
                color: const Color(0xFF16A34A),
                onTap: addIncome,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildActionPill(
                label: 'Expense',
                icon: Icons.remove_circle_outline_rounded,
                color: const Color(0xFFE11D48),
                onTap: addExpense,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildActionPill(
                label: 'Goal',
                icon: Icons.savings_outlined,
                color: const Color(0xFFD97706),
                onTap: addSavingsGoal,
              ),
            ),
          ],
        ),

        const SizedBox(height: 28),

        // 3. Analytics Chart + Color Legend
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Spending Breakdown',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '₹${total.toStringAsFixed(0)} spent',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F766E),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1A1F24) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF0D9488).withValues(alpha: isDark ? 0.2 : 0.12),
            ),
          ),
          child: categoryTotals.isEmpty
              ? SizedBox(
                  height: 160,
                  child: Center(
                    child: Text(
                      'No expenses in ${_getMonthYearString(_selectedDate)}',
                      style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
                    ),
                  ),
                )
              : Column(
                  children: [
                    SizedBox(
                      height: 190,
                      child: PieChart(
                        PieChartData(
                          sectionsSpace: 3,
                          centerSpaceRadius: 42,
                          sections: categoryTotals.entries.map((entry) {
                            final pct = total > 0 ? (entry.value / total * 100) : 0;
                            return PieChartSectionData(
                              value: entry.value,
                              color: colors[entry.key] ?? Colors.teal,
                              title: '${pct.toStringAsFixed(0)}%',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                              radius: 48,
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: categoryTotals.entries.map((entry) {
                        final catColor = colors[entry.key] ?? Colors.teal;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: catColor.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(radius: 4, backgroundColor: catColor),
                              const SizedBox(width: 6),
                              Text(
                                '${entry.key}: ₹${entry.value.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : catColor.withValues(alpha: 0.95),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
        ),

        const SizedBox(height: 28),

        // 4. Savings Goals (with All-Time Total Saved pill)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Text(
                  'Savings Goals',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (allTimeSavings > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Total: ₹${allTimeSavings.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            GestureDetector(
              onTap: addSavingsGoal,
              child: const Text(
                '+ New Goal',
                style: TextStyle(color: Color(0xFF0F766E), fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (savingsGoals.isEmpty)
          _buildEmptyPlaceholder('No savings goals set yet', isDark)
        else
          ...savingsGoals.map((goal) => _buildModernGoalCard(goal, isDark)),

        const SizedBox(height: 28),

        // 5. Monthly Income
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Monthly Income',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              '${currentMonthlyIncomes.length} Sources',
              style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (currentMonthlyIncomes.isEmpty)
          _buildEmptyPlaceholder('No income logged in ${_getMonthYearString(_selectedDate)}', isDark)
        else
          ...currentMonthlyIncomes.reversed.map((income) => _buildModernIncomeTile(income, isDark)),

        const SizedBox(height: 28),

        // 6. Recent Transactions (includes both Expenses & Monthly Savings Deposits)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent Transactions',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (currentMonthlyExpenses.isNotEmpty)
              GestureDetector(
                onTap: _openAllTransactions,
                child: Text(
                  'See All (${currentMonthlyExpenses.length})',
                  style: const TextStyle(
                    color: Color(0xFF0F766E),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              )
            else
              Text(
                '0 Records',
                style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 13),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (currentMonthlyExpenses.isEmpty)
          _buildEmptyPlaceholder('No transactions logged in ${_getMonthYearString(_selectedDate)}', isDark)
        else
          ...currentMonthlyExpenses.reversed
              .take(6)
              .map((expense) => _buildModernExpenseTile(expense, isDark)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final currentMonthlyExpenses = monthlyExpenses;
    final currentMonthlyIncomes = monthlyIncomes;

    final Map<String, double> categoryTotals = {};
    for (var expense in currentMonthlyExpenses) {
      if (expense.category == 'Savings') continue;
      categoryTotals[expense.category] =
          (categoryTotals[expense.category] ?? 0) + expense.amount;
    }

    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final pages = <Widget>[
      _buildHomeBody(
        isDark,
        currentMonthlyExpenses,
        currentMonthlyIncomes,
        categoryTotals,
      ),
      const BillReminderScreen(),
      const SplitExpenseScreen(),
      ReportsScreen(
        totalIncome: totalIncome,
        totalExpense: total,
        expenses: currentMonthlyExpenses.where((e) => e.category != 'Savings').toList(),
      ),
      SettingsScreen(
        onThemeChanged: widget.onThemeChanged,
      ),
    ];

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111518) : const Color(0xFFF2F7F6),
      appBar: _currentTabIndex == 0
          ? AppBar(
              elevation: 0,
              backgroundColor: Colors.transparent,
              title: Row(
                children: [
                  _buildProfileAvatar(radius: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: _editUserName,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Welcome back,',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey[600],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    _resolvedUserName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.edit_rounded,
                                  size: 16,
                                  color: Color(0xFF0D9488),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF0D9488)),
                  onPressed: isLoading ? null : refreshDashboard,
                ),
                IconButton(
                  tooltip: 'Logout',
                  icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                  onPressed: signOut,
                ),
              ],
            )
          : null,
      body: pages[_currentTabIndex],
      floatingActionButton: _currentTabIndex == 0
          ? FloatingActionButton.extended(
              tooltip: 'Quick Add Expense',
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              onPressed: addExpense,
              icon: const Icon(Icons.add_rounded, size: 24),
              label: const Text('Add Expense', style: TextStyle(fontWeight: FontWeight.bold)),
            )
          : null,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            indicatorColor: Colors.white.withValues(alpha: 0.22),
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              return TextStyle(
                fontSize: 12,
                fontWeight: states.contains(WidgetState.selected)
                    ? FontWeight.bold
                    : FontWeight.w500,
                color: Colors.white,
              );
            }),
            iconTheme: WidgetStateProperty.all(
              const IconThemeData(color: Colors.white),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _currentTabIndex,
            onDestinationSelected: (index) {
              setState(() => _currentTabIndex = index);
              if (index == 0) {
                loadTransactions();
              }
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: 'Bills',
              ),
              NavigationDestination(
                icon: Icon(Icons.group_outlined),
                selectedIcon: Icon(Icons.group_rounded),
                label: 'Split',
              ),
              NavigationDestination(
                icon: Icon(Icons.picture_as_pdf_outlined),
                selectedIcon: Icon(Icons.picture_as_pdf_rounded),
                label: 'Reports',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthlyBudgetCard(bool isDark) {
    final hasBudget = _monthlyBudget > 0;
    final ratio = hasBudget ? (total / _monthlyBudget).clamp(0.0, 1.0) : 0.0;
    final isOver = hasBudget && total > _monthlyBudget;
    final remaining = _monthlyBudget - total;

    Color accentColor = const Color(0xFF0D9488);
    if (isOver) {
      accentColor = const Color(0xFFE11D48);
    } else if (ratio >= 0.8) {
      accentColor = const Color(0xFFF59E0B);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1A1F24)
            : accentColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.3 : 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: accentColor.withValues(alpha: 0.15),
                    child: Icon(Icons.pie_chart_outline_rounded, size: 16, color: accentColor),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Monthly Budget',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ],
              ),
              InkWell(
                onTap: _editMonthlyBudget,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        hasBudget ? Icons.edit_outlined : Icons.add_rounded,
                        size: 14,
                        color: accentColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        hasBudget ? 'Edit' : 'Set Limit',
                        style: TextStyle(
                          color: accentColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasBudget)
            Text(
              'Tap "Set Limit" to track your monthly spending cap.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '₹${total.toStringAsFixed(0)} / ₹${_monthlyBudget.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.grey[300] : Colors.grey[800],
                  ),
                ),
                Text(
                  isOver
                      ? 'Over by ₹${(-remaining).toStringAsFixed(0)}'
                      : '₹${remaining.toStringAsFixed(0)} left',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: isDark ? Colors.white10 : accentColor.withValues(alpha: 0.15),
                color: accentColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBalanceSubItem({
    required IconData icon,
    required Color color,
    required String title,
    required double amount,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '₹${amount.toStringAsFixed(0)}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildActionPill({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.35 : 0.28),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernGoalCard(SavingsGoal goal, bool isDark) {
    final progress = (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0);
    final isCompleted = goal.savedAmount >= goal.targetAmount;
    final goalColor = isCompleted ? const Color(0xFF16A34A) : const Color(0xFFD97706);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1F24) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: goalColor.withValues(alpha: isDark ? 0.25 : 0.20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: goalColor.withValues(alpha: 0.14),
                    child: Icon(
                      isCompleted ? Icons.check_circle_rounded : Icons.flag_rounded,
                      size: 16,
                      color: goalColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    goal.title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    constraints: const BoxConstraints(),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.blue),
                    onPressed: () => editSavingsGoal(goal),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    constraints: const BoxConstraints(),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                    onPressed: () => deleteSavingsGoal(goal),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '₹${goal.savedAmount.toStringAsFixed(0)} / ₹${goal.targetAmount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              Text(
                '${(progress * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: goalColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: isDark ? Colors.white10 : goalColor.withValues(alpha: 0.14),
              color: goalColor,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: (isCompleted || balance <= 0) ? null : () => addMoneyToGoal(goal),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(isCompleted ? 'Goal Reached' : 'Deposit Money'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernIncomeTile(Income income, bool isDark) {
    const incomeColor = Color(0xFF16A34A);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1F24) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: incomeColor.withValues(alpha: isDark ? 0.25 : 0.18),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: incomeColor.withValues(alpha: 0.14),
            child: const Icon(
              Icons.arrow_downward_rounded,
              color: incomeColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  income.title,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                Text(
                  'Income • ${income.date.day}/${income.date.month}/${income.date.year}',
                  style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '+₹${income.amount.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: incomeColor,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => editIncome(income),
                    child: const Icon(Icons.edit_outlined, size: 16, color: Colors.blue),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => deleteIncome(income),
                    child: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModernExpenseTile(Expense expense, bool isDark) {
    final isSavingEntry = expense.category == 'Savings';
    final categoryColor = isSavingEntry
        ? const Color(0xFF0284C7)
        : (colors[expense.category] ?? Colors.teal);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1F24) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: categoryColor.withValues(alpha: isDark ? 0.25 : 0.18),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: categoryColor.withValues(alpha: 0.15),
            child: Icon(
              getCategoryIcon(expense.category),
              color: categoryColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.title,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                Text(
                  '${expense.category} • ${expense.date.day}/${expense.date.month}/${expense.date.year}',
                  style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '-₹${expense.amount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isSavingEntry
                      ? const Color(0xFF0284C7)
                      : const Color(0xFFE11D48),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isSavingEntry) ...[
                    GestureDetector(
                      onTap: () => editExpense(expense),
                      child: const Icon(Icons.edit_outlined, size: 16, color: Colors.blue),
                    ),
                    const SizedBox(width: 8),
                  ],
                  GestureDetector(
                    onTap: () => deleteExpense(expense),
                    child: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyPlaceholder(String text, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1F24) : Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: TextStyle(color: isDark ? Colors.grey[500] : Colors.grey[600], fontSize: 13),
      ),
    );
  }
}

class AllTransactionsScreen extends StatefulWidget {
  final String monthLabel;
  final List<Expense> expenses;
  final Map<String, Color> colors;
  final Future<void> Function(Expense) onEdit;
  final Future<void> Function(Expense) onDelete;

  const AllTransactionsScreen({
    super.key,
    required this.monthLabel,
    required this.expenses,
    required this.colors,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<AllTransactionsScreen> createState() => _AllTransactionsScreenState();
}

class _AllTransactionsScreenState extends State<AllTransactionsScreen> {
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categories = ['All', ...widget.colors.keys];

    final filtered = widget.expenses.reversed.where((expense) {
      final matchesCategory =
          _selectedCategory == 'All' || expense.category == _selectedCategory;
      final matchesQuery = expense.title
          .toLowerCase()
          .contains(_searchQuery.trim().toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111518) : const Color(0xFFF2F7F6),
      appBar: AppBar(
        title: Text('${widget.monthLabel} Transactions'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search expenses...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: isDark ? const Color(0xFF1A1F24) : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final selected = _selectedCategory == cat;
                final chipColor = widget.colors[cat] ?? const Color(0xFF0D9488);
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  selectedColor: chipColor.withValues(alpha: 0.2),
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching transactions found',
                      style: TextStyle(
                        color: isDark ? Colors.grey[500] : Colors.grey[600],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final expense = filtered[index];
                      final isSavingEntry = expense.category == 'Savings';
                      final categoryColor =
                          widget.colors[expense.category] ?? Colors.teal;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1A1F24) : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: categoryColor.withValues(alpha: isDark ? 0.25 : 0.18),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor:
                                  categoryColor.withValues(alpha: 0.15),
                              child: Icon(
                                getCategoryIcon(expense.category),
                                color: categoryColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    expense.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    '${expense.category} • ${expense.date.day}/${expense.date.month}/${expense.date.year}',
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '-₹${expense.amount.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: isSavingEntry
                                        ? const Color(0xFF0284C7)
                                        : const Color(0xFFE11D48),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (!isSavingEntry) ...[
                                      GestureDetector(
                                        onTap: () async {
                                          await widget.onEdit(expense);
                                          if (mounted) setState(() {});
                                        },
                                        child: const Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                          color: Colors.blue,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    GestureDetector(
                                      onTap: () async {
                                        await widget.onDelete(expense);
                                        if (mounted) setState(() {});
                                      },
                                      child: const Icon(
                                        Icons.delete_outline,
                                        size: 16,
                                        color: Colors.redAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}