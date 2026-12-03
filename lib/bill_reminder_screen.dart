import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'notification_service.dart';

class BillReminderScreen extends StatefulWidget {
  const BillReminderScreen({super.key});

  @override
  State<BillReminderScreen> createState() => _BillReminderScreenState();
}

class _BillReminderScreenState extends State<BillReminderScreen> {
  final User? user = FirebaseAuth.instance.currentUser;

  CollectionReference get _billsCollection => FirebaseFirestore.instance
      .collection('users')
      .doc(user!.uid)
      .collection('bills');

  void _showAddBillDialog() {
    final titleController = TextEditingController();
    final amountController = TextEditingController();
    String category = 'Utilities';
    DateTime selectedDate = DateTime.now().add(const Duration(days: 3));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              top: 24,
              left: 20,
              right: 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Add Bill / Subscription',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: 'Bill Name (e.g., Electricity, Netflix)',
                    prefixIcon: const Icon(Icons.receipt_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount (₹)',
                    prefixIcon: const Icon(Icons.currency_rupee),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: InputDecoration(
                    labelText: 'Category',
                    prefixIcon: const Icon(Icons.category_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: ['Utilities', 'Subscription', 'Rent', 'Credit Card', 'Insurance', 'Other']
                      .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => category = val);
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_rounded, color: Colors.teal),
                  title: const Text('Due Date', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${selectedDate.day}/${selectedDate.month}/${selectedDate.year}'),
                  trailing: TextButton(
                    child: const Text('Change'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setModalState(() => selectedDate = picked);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () async {
                    final title = titleController.text.trim();
                    final amount = double.tryParse(amountController.text.trim()) ?? 0.0;
                    if (title.isEmpty || amount <= 0) return;

                    // 1. Save doc to Firestore
                    final newDoc = await _billsCollection.add({
                      'title': title,
                      'amount': amount,
                      'category': category,
                      'dueDate': Timestamp.fromDate(selectedDate),
                      'isPaid': false,
                      'createdAt': FieldValue.serverTimestamp(),
                    });

                    // 2. Schedule exact notification alarm
                    await NotificationService.scheduleBillReminder(
                      id: newDoc.id.hashCode,
                      title: title,
                      amount: amount,
                      dueDate: selectedDate,
                    );

                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save & Set Reminder'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _togglePaidStatus(DocumentSnapshot doc, bool currentStatus) async {
    final data = doc.data() as Map<String, dynamic>;
    final newStatus = !currentStatus;

    await doc.reference.update({'isPaid': newStatus});

    if (newStatus) {
      // Bill marked as paid: cancel upcoming notification
      await NotificationService.cancelReminder(doc.id.hashCode);
    } else {
      // Re-scheduled if marked unpaid again
      final dueDate = (data['dueDate'] as Timestamp).toDate();
      final amount = (data['amount'] as num).toDouble();
      final title = data['title'] as String;

      await NotificationService.scheduleBillReminder(
        id: doc.id.hashCode,
        title: title,
        amount: amount,
        dueDate: dueDate,
      );
    }
  }

  Future<void> _deleteBill(DocumentSnapshot doc) async {
    await NotificationService.cancelReminder(doc.id.hashCode);
    await doc.reference.delete();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bills & Reminders', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddBillDialog,
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Add Reminder'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _billsCollection.orderBy('dueDate').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_off_outlined,
                      size: 64,
                      color: isDark ? Colors.grey[600] : Colors.grey[400],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No upcoming bills',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Add electricity, rent, or OTT subscriptions to receive timely reminder alarms.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 13),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final title = data['title'] ?? 'Bill';
              final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
              final category = data['category'] ?? 'Utilities';
              final isPaid = data['isPaid'] ?? false;
              final dueDate = (data['dueDate'] as Timestamp?)?.toDate() ?? DateTime.now();

              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final billDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
              final difference = billDay.difference(today).inDays;

              String statusText;
              Color statusColor;

              if (isPaid) {
                statusText = 'Paid';
                statusColor = Colors.green;
              } else if (difference < 0) {
                statusText = 'Overdue by ${-difference}d';
                statusColor = Colors.redAccent;
              } else if (difference == 0) {
                statusText = 'Due Today';
                statusColor = Colors.orange;
              } else {
                statusText = 'Due in ${difference}d';
                statusColor = Colors.teal;
              }

              return Dismissible(
                key: Key(doc.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (_) => _deleteBill(doc),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          isPaid ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          color: isPaid ? Colors.green : Colors.grey,
                          size: 26,
                        ),
                        onPressed: () => _togglePaidStatus(doc, isPaid),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                decoration: isPaid ? TextDecoration.lineThrough : null,
                                color: isPaid
                                    ? Colors.grey
                                    : (isDark ? Colors.white : Colors.black87),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$category • ${dueDate.day}/${dueDate.month}/${dueDate.year}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₹${amount.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isPaid ? Colors.grey : (isDark ? Colors.white : Colors.black),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}