import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'notification_service.dart';

class SplitRecord {
  final String id;
  final String title;
  final String friendName;
  final String friendPhone;
  final double totalAmount;
  final double friendShare;
  final String splitMode;
  final int totalPeople;
  final bool isSettled;
  final DateTime date;

  SplitRecord({
    required this.id,
    required this.title,
    required this.friendName,
    required this.friendPhone,
    required this.totalAmount,
    required this.friendShare,
    required this.splitMode,
    required this.totalPeople,
    required this.isSettled,
    required this.date,
  });

  int get notificationId => ('split_$id').hashCode & 0x7FFFFFFF;
}

class _FriendEntry {
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController phoneCtrl = TextEditingController();
  final TextEditingController customValueCtrl = TextEditingController();

  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
    customValueCtrl.dispose();
  }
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
          friendPhone: data['friendPhone'] as String? ?? '',
          totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
          friendShare: (data['friendShare'] as num?)?.toDouble() ?? 0.0,
          splitMode: data['splitMode'] as String? ?? 'Equal',
          totalPeople: (data['totalPeople'] as num?)?.toInt() ?? 2,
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

  Future<void> _notifyFriendOnWhatsApp(SplitRecord item) async {
    final message =
        'Hi ${item.friendName}! Friendly reminder from RupeeFlow:\n'
        'Your share for "${item.title}" (Total ₹${item.totalAmount.toStringAsFixed(0)}) '
        'is ₹${item.friendShare.toStringAsFixed(2)}.\n'
        'Track splits on RupeeFlow: https://amaravathi17.github.io/RupeeFlow/';

    await Clipboard.setData(ClipboardData(text: message));

    final cleanPhone = item.friendPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final formattedPhone = cleanPhone.length == 10 ? '91$cleanPhone' : cleanPhone;
    final encodedText = Uri.encodeComponent(message);

    final uri = formattedPhone.isNotEmpty
        ? Uri.parse('https://wa.me/$formattedPhone?text=$encodedText')
        : Uri.parse('https://wa.me/?text=$encodedText');

    bool launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      launched = false;
    }

    if (!launched && mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Remind ${item.friendName}'),
          content: SelectableText(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: message));
                if (ctx.mounted) Navigator.pop(ctx);
                _showMsg('Reminder message copied!');
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy Text'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _scheduleFollowUpSafe(SplitRecord item) async {
    if (kIsWeb || item.isSettled) return;
    try {
      await NotificationService.scheduleBillReminder(
        id: item.notificationId,
        title:
            'Collect ₹${item.friendShare.toStringAsFixed(0)} from ${item.friendName} (${item.title})',
        amount: item.friendShare,
        dueDate: DateTime.now().add(const Duration(days: 2)),
      );
    } catch (e) {
      debugPrint('Split reminder skipped: $e');
    }
  }

  Future<void> _cancelFollowUpSafe(int id) async {
    if (kIsWeb) return;
    try {
      await NotificationService.cancelReminder(id);
    } catch (_) {}
  }

  Future<void> _addSplitDialog() async {
    final titleCtrl = TextEditingController();
    final totalCtrl = TextEditingController();
    final myCustomCtrl = TextEditingController();
    final List<_FriendEntry> friends = [_FriendEntry()];

    String splitMode = 'Equal';
    String category = 'Food';
    bool logMyShare = true;
    bool remindMeToCollect = true;

    double computeMyShare(double totalAmount) {
      final peopleCount = 1 + friends.length;
      if (splitMode == 'Equal') {
        return totalAmount > 0 ? totalAmount / peopleCount : 0.0;
      } else if (splitMode == 'Exact') {
        return double.tryParse(myCustomCtrl.text.trim()) ?? 0.0;
      } else {
        final pct = double.tryParse(myCustomCtrl.text.trim()) ?? 0.0;
        return totalAmount * (pct / 100.0);
      }
    }

    double computeFriendShare(_FriendEntry f, double totalAmount) {
      final peopleCount = 1 + friends.length;
      if (splitMode == 'Equal') {
        return totalAmount > 0 ? totalAmount / peopleCount : 0.0;
      } else if (splitMode == 'Exact') {
        return double.tryParse(f.customValueCtrl.text.trim()) ?? 0.0;
      } else {
        final pct = double.tryParse(f.customValueCtrl.text.trim()) ?? 0.0;
        return totalAmount * (pct / 100.0);
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final totalAmount = double.tryParse(totalCtrl.text.trim()) ?? 0.0;
            final myShare = computeMyShare(totalAmount);
            final friendsTotalShare = friends.fold<double>(
              0.0,
              (sum, f) => sum + computeFriendShare(f, totalAmount),
            );
            final allocatedTotal = myShare + friendsTotalShare;

            double allocatedPercent = 0.0;
            if (splitMode == 'Percent') {
              allocatedPercent = (double.tryParse(myCustomCtrl.text.trim()) ?? 0.0) +
                  friends.fold<double>(
                    0.0,
                    (sum, f) =>
                        sum + (double.tryParse(f.customValueCtrl.text.trim()) ?? 0.0),
                  );
            }

            final isExactBalanced = splitMode != 'Exact' ||
                (totalAmount > 0 && (allocatedTotal - totalAmount).abs() < 0.05);
            final isPercentBalanced =
                splitMode != 'Percent' || (allocatedPercent - 100.0).abs() < 0.05;

            return AlertDialog(
              scrollable: true,
              title: const Text('Split an Expense'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Expense Description (e.g., Dinner, Trip Cab)',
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
                    const SizedBox(height: 14),
                    const Text(
                      'Split Type',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'Equal', label: Text('Equal')),
                        ButtonSegment(value: 'Exact', label: Text('Exact ₹')),
                        ButtonSegment(value: 'Percent', label: Text('%')),
                      ],
                      selected: {splitMode},
                      onSelectionChanged: (selection) {
                        setDialogState(() {
                          splitMode = selection.first;
                        });
                      },
                    ),
                    const SizedBox(height: 14),

                    // Your Share Row
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D9488).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF0D9488).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 14,
                            backgroundColor: Color(0xFF0F766E),
                            child: Icon(Icons.person, size: 16, color: Colors.white),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'You (Your Share)',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                          if (splitMode == 'Equal')
                            Text(
                              '₹${myShare.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F766E),
                              ),
                            )
                          else
                            SizedBox(
                              width: 96,
                              child: TextField(
                                controller: myCustomCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (_) => setDialogState(() {}),
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: splitMode == 'Exact' ? '₹' : '%',
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Friends List Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Friends (${friends.length})',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            setDialogState(() => friends.add(_FriendEntry()));
                          },
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                          label: const Text('Add Friend'),
                        ),
                      ],
                    ),

                    // Friend Rows
                    ...List.generate(friends.length, (idx) {
                      final entry = friends[idx];
                      final fShare = computeFriendShare(entry, totalAmount);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: entry.nameCtrl,
                                    textCapitalization: TextCapitalization.words,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: 'Friend ${idx + 1} Name',
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (splitMode == 'Equal')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '₹${fShare.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: Color(0xFFEA580C),
                                      ),
                                    ),
                                  )
                                else
                                  SizedBox(
                                    width: 84,
                                    child: TextField(
                                      controller: entry.customValueCtrl,
                                      keyboardType: const TextInputType.numberWithOptions(
                                          decimal: true),
                                      onChanged: (_) => setDialogState(() {}),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        labelText: splitMode == 'Exact' ? '₹' : '%',
                                        border: const OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                if (friends.length > 1)
                                  IconButton(
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.only(left: 4),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      color: Colors.redAccent,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setDialogState(() {
                                        final removed = friends.removeAt(idx);
                                        removed.dispose();
                                      });
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: entry.phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                isDense: true,
                                prefixIcon: Icon(Icons.phone_outlined, size: 18),
                                labelText: 'WhatsApp Number (Optional)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    // Live Validation / Summary Banner
                    if (totalAmount > 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (isExactBalanced && isPercentBalanced)
                              ? const Color(0xFF16A34A).withValues(alpha: 0.1)
                              : const Color(0xFFE11D48).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          splitMode == 'Equal'
                              ? 'Split equally among ${1 + friends.length} people • Friends owe ₹${friendsTotalShare.toStringAsFixed(2)}'
                              : splitMode == 'Exact'
                                  ? 'Assigned: ₹${allocatedTotal.toStringAsFixed(2)} / ₹${totalAmount.toStringAsFixed(2)}'
                                  : 'Assigned: ${allocatedPercent.toStringAsFixed(1)}% / 100% (You: ₹${myShare.toStringAsFixed(0)})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: (isExactBalanced && isPercentBalanced)
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFE11D48),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Remind me in 2 days to collect'),
                      value: remindMeToCollect,
                      onChanged: (v) => setDialogState(() => remindMeToCollect = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Log my share to Expenses'),
                      value: logMyShare,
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
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    final amt = double.tryParse(totalCtrl.text.trim()) ?? 0.0;
                    if (title.isEmpty || !amt.isFinite || amt <= 0) {
                      _showMsg('Enter a valid description and total amount');
                      return;
                    }
                    for (final f in friends) {
                      if (f.nameCtrl.text.trim().isEmpty) {
                        _showMsg('Please enter names for all friends');
                        return;
                      }
                    }
                    if (!isExactBalanced) {
                      _showMsg(
                        'Exact shares (₹${allocatedTotal.toStringAsFixed(2)}) must equal total (₹${amt.toStringAsFixed(2)})',
                      );
                      return;
                    }
                    if (!isPercentBalanced) {
                      _showMsg(
                        'Percentages (${allocatedPercent.toStringAsFixed(1)}%) must add up to 100%',
                      );
                      return;
                    }
                    Navigator.pop(dialogCtx, true);
                  },
                  child: const Text('Save Split'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      final title = titleCtrl.text.trim();
      final totalAmount = double.parse(totalCtrl.text.trim());
      final myShare = computeMyShare(totalAmount);
      final totalPeople = 1 + friends.length;
      final now = DateTime.now();

      try {
        for (final f in friends) {
          final friendShare = computeFriendShare(f, totalAmount);
          if (friendShare > 0) {
            final doc = await _splitsRef.add({
              'title': title,
              'friendName': f.nameCtrl.text.trim(),
              'friendPhone': f.phoneCtrl.text.trim(),
              'totalAmount': totalAmount,
              'friendShare': friendShare,
              'splitMode': splitMode,
              'totalPeople': totalPeople,
              'isSettled': false,
              'createdAt': Timestamp.fromDate(now),
            });

            if (remindMeToCollect) {
              await _scheduleFollowUpSafe(
                SplitRecord(
                  id: doc.id,
                  title: title,
                  friendName: f.nameCtrl.text.trim(),
                  friendPhone: f.phoneCtrl.text.trim(),
                  totalAmount: totalAmount,
                  friendShare: friendShare,
                  splitMode: splitMode,
                  totalPeople: totalPeople,
                  isSettled: false,
                  date: now,
                ),
              );
            }
          }
        }

        if (logMyShare && myShare > 0) {
          await _expensesRef.add({
            'title': '$title (My Split Share)',
            'category': category,
            'amount': myShare,
            'createdAt': Timestamp.fromDate(now),
          });
        }

        await _loadSplits();
        _showMsg(
          logMyShare && myShare > 0
              ? 'Split saved across $totalPeople people & ₹${myShare.toStringAsFixed(0)} logged'
              : 'Split saved across $totalPeople people',
        );
      } catch (e) {
        _showMsg('Failed to save split: $e');
      }
    }

    for (final f in friends) {
      f.dispose();
    }
  }

  Future<void> _toggleSettled(SplitRecord item) async {
    final nextSettled = !item.isSettled;
    try {
      await _splitsRef.doc(item.id).update({'isSettled': nextSettled});
      if (nextSettled) {
        await _cancelFollowUpSafe(item.notificationId);
      } else {
        await _scheduleFollowUpSafe(item);
      }
      await _loadSplits();
      _showMsg(nextSettled ? 'Marked as Settled!' : 'Marked as Pending');
    } catch (e) {
      _showMsg('Could not update status: $e');
    }
  }

  Future<void> _deleteSplit(SplitRecord item) async {
    try {
      await _splitsRef.doc(item.id).delete();
      await _cancelFollowUpSafe(item.notificationId);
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
                                  '${item.splitMode} (${item.totalPeople} ppl) • Owes ₹${item.friendShare.toStringAsFixed(0)} of ₹${item.totalAmount.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!item.isSettled)
                            IconButton(
                              tooltip: 'Send WhatsApp Reminder',
                              icon: const Icon(
                                Icons.send_rounded,
                                color: Color(0xFF16A34A),
                                size: 20,
                              ),
                              onPressed: () => _notifyFriendOnWhatsApp(item),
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