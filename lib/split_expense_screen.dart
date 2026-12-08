import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class SplitRecord {
  final String id;
  final String title;
  final String friendName;
  final double totalAmount;
  final double friendShare;
  final bool isSettled;
  final DateTime date;

  SplitRecord({
    required this.id,
    required this.title,
    required this.friendName,
    required this.totalAmount,
    required this.friendShare,
    required this.isSettled,
    required this.date,
  });
}

class SplitExpenseScreen extends StatefulWidget {
  const SplitExpenseScreen({super.key});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  final List<SplitRecord> _splits = [];
  bool _isLoading = true;
  String _filter = 'All';

  User get _user => FirebaseAuth.instance.currentUser!;

  CollectionReference get _splitsRef => FirebaseFirestore.instance
      .collection('users')
      .doc(_user.uid)
      .collection('splits');

  CollectionReference get _expensesRef => FirebaseFirestore.instance
      .collection('users')
      .doc(_user.uid)
      .collection('expenses');

  @override
  void initState() {
    super.initState();
    _loadSplits();
  }

  DateTime _parseDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    return DateTime.now();
  }

  Future<void> _loadSplits() async {
    try {
      final snap = await _splitsRef.get();
      final loaded = snap.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return SplitRecord(
          id: doc.id,
          title: data['title'] as String? ?? 'Split Bill',
          friendName: data['friendName'] as String? ?? 'Friend',
          totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
          friendShare: (data['friendShare'] as num?)?.toDouble() ?? 0.0,
          isSettled: data['isSettled'] as bool? ?? false,
          date: _parseDate(data['createdAt']),
        );
      }).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      if (!mounted) return;
      setState(() {
        _splits
          ..clear()
          ..addAll(loaded);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMsg('Could not load splits: $e');
    }
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addSplitDialog() async {
    final titleCtrl = TextEditingController();
    final friendCtrl = TextEditingController();
    final totalCtrl = TextEditingController();
    String category = 'Food';
    bool logMyShare = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final parsedTotal = double.tryParse(totalCtrl.text.trim()) ?? 0.0;
            final half = parsedTotal > 0 ? parsedTotal / 2 : 0.0;

            return AlertDialog(
              scrollable: true,
              title: const Text('Split an Expense (50/50)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Description (e.g., Dinner, Cab)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: friendCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Friend Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: totalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Total Bill Amount (₹)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (half > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Your share: ₹${half.toStringAsFixed(2)} • Friend owes: ₹${half.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Log my share to Expenses'),
                    value: logMyShare,
                    activeThumbColor: const Color(0xFF0D9488),
                    onChanged: (v) => setDialogState(() => logMyShare = v),
                  ),
                  if (logMyShare)
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      decoration: const InputDecoration(
                        labelText: 'Expense Category',
                        border: OutlineInputBorder(),
                      ),
                      items: ['Food', 'Travel', 'Shopping', 'Bills', 'Other']
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => category = v);
                      },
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
                    final t = titleCtrl.text.trim();
                    final f = friendCtrl.text.trim();
                    final amt = double.tryParse(totalCtrl.text.trim());
                    if (t.isEmpty || f.isEmpty || amt == null || !amt.isFinite || amt <= 0) {
                      _showMsg('Fill in valid split details');
                      return;
                    }
                    Navigator.pop(dialogCtx, true);
                  },
                  child: const Text('Split'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      final title = titleCtrl.text.trim();
      final friend = friendCtrl.text.trim();
      final totalAmount = double.parse(totalCtrl.text.trim());
      final halfShare = totalAmount / 2;

      try {
        await _splitsRef.add({
          'title': title,
          'friendName': friend,
          'totalAmount': totalAmount,
          'friendShare': halfShare,
          'isSettled': false,
          'createdAt': Timestamp.fromDate(DateTime.now()),
        });

        if (logMyShare) {
          await _expensesRef.add({
            'title': '$title (My Split Share)',
            'category': category,
            'amount': halfShare,
            'createdAt': Timestamp.fromDate(DateTime.now()),
          });
        }

        await _loadSplits();
        _showMsg(
          logMyShare
              ? 'Split saved & ₹${halfShare.toStringAsFixed(0)} logged to your expenses'
              : 'Split saved',
        );
      } catch (e) {
        _showMsg('Failed to save split: $e');
      }
    }
  }

  Future<void> _toggleSettled(SplitRecord item) async {
    try {
      await _splitsRef.doc(item.id).update({'isSettled': !item.isSettled});
      await _loadSplits();
      _showMsg(item.isSettled ? 'Marked as Pending' : 'Marked as Settled!');
    } catch (e) {
      _showMsg('Could not update status: $e');
    }
  }

  Future<void> _deleteSplit(SplitRecord item) async {
    try {
      await _splitsRef.doc(item.id).delete();
      await _loadSplits();
      _showMsg('Split deleted');
    } catch (e) {
      _showMsg('Could not delete split: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingTotal = _splits
        .where((s) => !s.isSettled)
        .fold(0.0, (sum, s) => sum + s.friendShare);

    final visibleSplits = _splits.where((s) {
      if (_filter == 'Pending') return !s.isSettled;
      if (_filter == 'Settled') return s.isSettled;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111518) : const Color(0xFFF2F7F6),
      appBar: AppBar(
        title: const Text('Split Expenses', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        onPressed: _addSplitDialog,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('New Split', style: TextStyle(fontWeight: FontWeight.bold)),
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
                            'Pending to Receive',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '₹${pendingTotal.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const Icon(Icons.handshake_rounded, color: Colors.white70, size: 38),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: ['All', 'Pending', 'Settled'].map((tab) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(tab),
                        selected: _filter == tab,
                        selectedColor: const Color(0xFF0D9488).withValues(alpha: 0.2),
                        onSelected: (_) => setState(() => _filter = tab),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                if (visibleSplits.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1A1F24) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text('No split bills in this view.'),
                  )
                else
                  ...visibleSplits.map((item) {
                    final statusColor =
                        item.isSettled ? const Color(0xFF16A34A) : const Color(0xFFF59E0B);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1A1F24) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: statusColor.withValues(alpha: 0.28)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: statusColor.withValues(alpha: 0.14),
                            child: Text(
                              item.friendName.isNotEmpty
                                  ? item.friendName[0].toUpperCase()
                                  : 'F',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item.title} • ${item.friendName}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Total ₹${item.totalAmount.toStringAsFixed(0)} • Share ₹${item.friendShare.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _toggleSettled(item),
                            child: Text(
                              item.isSettled ? 'Settled ✓' : 'Settle',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            onPressed: () => _deleteSplit(item),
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