import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'notification_service.dart';

class BillItem {
  final String id;
  final String title;
  final double amount;
  final DateTime dueDate;
  final bool isRecurring;
  final bool isPaid;

  BillItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.dueDate,
    required this.isRecurring,
    required this.isPaid,
  });

  int get notificationId => id.hashCode & 0x7FFFFFFF;
}

class BillReminderScreen extends StatefulWidget {
  const BillReminderScreen({super.key});

  @override
  State<BillReminderScreen> createState() => _BillReminderScreenState();
}

class _BillReminderScreenState extends State<BillReminderScreen> {
  final List<BillItem> _bills = [];
  bool _isLoading = true;

  User get _user => FirebaseAuth.instance.currentUser!;

  CollectionReference get _billsRef => FirebaseFirestore.instance
      .collection('users')
      .doc(_user.uid)
      .collection('bills');

  CollectionReference get _expensesRef => FirebaseFirestore.instance
      .collection('users')
      .doc(_user.uid)
      .collection('expenses');

  @override
  void initState() {
    super.initState();
    _loadBills();
  }

  DateTime _parseDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }

  Future<void> _scheduleNotificationSafe(BillItem bill) async {
    if (kIsWeb || bill.isPaid) return;
    try {
      await NotificationService.scheduleBillReminder(
        id: bill.notificationId,
        title: bill.title,
        amount: bill.amount,
        dueDate: bill.dueDate,
      );
    } catch (e) {
      debugPrint('Notification schedule skipped: $e');
    }
  }

  Future<void> _cancelNotificationSafe(int id) async {
    if (kIsWeb) return;
    try {
      await NotificationService.cancelReminder(id);
    } catch (e) {
      debugPrint('Notification cancel skipped: $e');
    }
  }

  Future<void> _loadBills() async {
    try {
      final snap = await _billsRef.get();
      final loaded = snap.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return BillItem(
          id: doc.id,
          title: data['title'] as String? ?? 'Bill',
          amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
          dueDate: _parseDate(data['dueDate']),
          isRecurring: data['isRecurring'] as bool? ?? true,
          isPaid: data['isPaid'] as bool? ?? false,
        );
      }).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

      for (final bill in loaded) {
        if (!bill.isPaid) {
          await _scheduleNotificationSafe(bill);
        }
      }

      if (!mounted) return;
      setState(() {
        _bills
          ..clear()
          ..addAll(loaded);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMsg('Could not load bills: $e');
    }
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addBillDialog() async {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    DateTime pickedDate = DateTime.now().add(const Duration(days: 3));
    bool isRecurring = true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              scrollable: true,
              title: const Text('Add Bill / Subscription'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Bill Name (e.g., Wi-Fi, Rent, Electricity)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_rounded, color: Color(0xFF0D9488)),
                    title: Text(
                      'Due: ${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final chosen = await showDatePicker(
                          context: dialogCtx,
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
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Monthly Recurring Bill'),
                    subtitle: const Text('Auto-rolls & reschedules reminder when paid'),
                    value: isRecurring,
                    activeThumbColor: const Color(0xFF0D9488),
                    onChanged: (v) => setDialogState(() => isRecurring = v),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    final amt = double.tryParse(amountCtrl.text.trim());
                    if (title.isEmpty || amt == null || !amt.isFinite || amt <= 0) {
                      _showMsg('Enter valid bill details');
                      return;
                    }
                    Navigator.pop(dialogCtx, true);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true) {
      final title = titleCtrl.text.trim();
      final amount = double.parse(amountCtrl.text.trim());
      try {
        final doc = await _billsRef.add({
          'title': title,
          'amount': amount,
          'dueDate': Timestamp.fromDate(pickedDate),
          'isRecurring': isRecurring,
          'isPaid': false,
        });

        final newBill = BillItem(
          id: doc.id,
          title: title,
          amount: amount,
          dueDate: pickedDate,
          isRecurring: isRecurring,
          isPaid: false,
        );
        await _scheduleNotificationSafe(newBill);

        await _loadBills();
        _showMsg('Bill reminder set for 9:00 AM on ${pickedDate.day}/${pickedDate.month}/${pickedDate.year}');
      } catch (e) {
        _showMsg('Failed to add bill: $e');
      }
    }
  }

  Future<void> _markBillAsPaid(BillItem bill) async {
    try {
      // 1. Auto-log into Home expenses under "Bills"
      await _expensesRef.add({
        'title': '${bill.title} (Bill)',
        'category': 'Bills',
        'amount': bill.amount,
        'createdAt': Timestamp.fromDate(DateTime.now()),
      });

      // 2. Roll recurring bill to next month or mark one-time bill paid
      if (bill.isRecurring) {
        final nextDue = DateTime(
          bill.dueDate.year,
          bill.dueDate.month + 1,
          bill.dueDate.day,
        );
        await _billsRef.doc(bill.id).update({
          'dueDate': Timestamp.fromDate(nextDue),
          'isPaid': false,
        });

        await _scheduleNotificationSafe(
          BillItem(
            id: bill.id,
            title: bill.title,
            amount: bill.amount,
            dueDate: nextDue,
            isRecurring: true,
            isPaid: false,
          ),
        );

        _showMsg(
          'Logged ₹${bill.amount.toStringAsFixed(0)} & rescheduled reminder to ${nextDue.day}/${nextDue.month}/${nextDue.year}',
        );
      } else {
        await _billsRef.doc(bill.id).update({'isPaid': true});
        await _cancelNotificationSafe(bill.notificationId);
        _showMsg('Logged ₹${bill.amount.toStringAsFixed(0)} to Expenses & marked Paid');
      }

      await _loadBills();
    } catch (e) {
      _showMsg('Could not process payment: $e');
    }
  }

  Future<void> _deleteBill(BillItem bill) async {
    try {
      await _billsRef.doc(bill.id).delete();
      await _cancelNotificationSafe(bill.notificationId);
      await _loadBills();
      _showMsg('Bill & reminder deleted');
    } catch (e) {
      _showMsg('Could not delete bill: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final upcomingTotal = _bills
        .where((b) => !b.isPaid)
        .fold(0.0, (sum, b) => sum + b.amount);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111518) : const Color(0xFFF2F7F6),
      appBar: AppBar(
        title: const Text('Bills & Subscriptions', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        onPressed: _addBillDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Bill', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 90),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Upcoming Bills Due',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '₹${upcomingTotal.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const Icon(Icons.notifications_active_rounded, color: Colors.white70, size: 38),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (_bills.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1A1F24) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text('No bills added yet. Tap "+ Add Bill" to start.'),
                  )
                else
                  ..._bills.map((bill) {
                    final isOverdue =
                        !bill.isPaid && bill.dueDate.isBefore(DateTime.now());
                    final accent = bill.isPaid
                        ? const Color(0xFF16A34A)
                        : (isOverdue ? const Color(0xFFE11D48) : const Color(0xFFF97316));

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1A1F24) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: accent.withValues(alpha: 0.28)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: accent.withValues(alpha: 0.14),
                            child: Icon(
                              bill.isRecurring ? Icons.autorenew_rounded : Icons.event_note_rounded,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  bill.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Due ${bill.dueDate.day}/${bill.dueDate.month}/${bill.dueDate.year} • ₹${bill.amount.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!bill.isPaid)
                            FilledButton.tonal(
                              onPressed: () => _markBillAsPaid(bill),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0D9488).withValues(alpha: 0.15),
                                foregroundColor: const Color(0xFF0F766E),
                              ),
                              child: const Text('Pay & Log'),
                            )
                          else
                            const Chip(
                              label: Text('Paid', style: TextStyle(fontSize: 11)),
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            onPressed: () => _deleteBill(bill),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}