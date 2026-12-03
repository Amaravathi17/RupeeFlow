import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class SplitExpenseScreen extends StatefulWidget {
  const SplitExpenseScreen({super.key});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  final _billTitleController = TextEditingController();
  final _totalAmountController = TextEditingController();
  final _myUpiController = TextEditingController();
  final _friendNameController = TextEditingController();

  final List<String> _friends = ['You'];

  void _addFriend() {
    final name = _friendNameController.text.trim();
    if (name.isNotEmpty && !_friends.contains(name)) {
      setState(() {
        _friends.add(name);
        _friendNameController.clear();
      });
    }
  }

  void _removeFriend(int index) {
    if (index == 0) return; // 'You' cannot be removed
    setState(() {
      _friends.removeAt(index);
    });
  }

  double get _splitAmount {
    final total = double.tryParse(_totalAmountController.text.trim()) ?? 0.0;
    if (_friends.isEmpty || total <= 0) return 0.0;
    return total / _friends.length;
  }

  Future<void> _shareOnWhatsApp(String friendName, double amount) async {
    final billTitle = _billTitleController.text.trim().isEmpty
        ? 'Bill'
        : _billTitleController.text.trim();
    final upiId = _myUpiController.text.trim();

    String message =
        "Hey $friendName! Your share for *$billTitle* is *₹${amount.toStringAsFixed(0)}*.\n";

    if (upiId.isNotEmpty) {
      message += "You can pay me via UPI: *$upiId*";
    }

    final url = Uri.parse("https://wa.me/?text=${Uri.encodeComponent(message)}");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp')),
        );
      }
    }
  }

  @override
  void dispose() {
    _billTitleController.dispose();
    _totalAmountController.dispose();
    _myUpiController.dispose();
    _friendNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final splitVal = _splitAmount;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF7F9FB),
      appBar: AppBar(
        title: const Text('Split Expenses', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Bill Details Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bill Information',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _billTitleController,
                  decoration: InputDecoration(
                    labelText: 'Bill Title (e.g. Dinner, Movie, Groceries)',
                    prefixIcon: const Icon(Icons.receipt_long_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _totalAmountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Total Amount (₹)',
                    prefixIcon: const Icon(Icons.currency_rupee),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _myUpiController,
                  decoration: InputDecoration(
                    labelText: 'Your UPI ID (Optional - for payment link)',
                    prefixIcon: const Icon(Icons.payment_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 2. Friends / Members List Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Group Members',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${_friends.length} People',
                      style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.teal),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _friendNameController,
                        decoration: InputDecoration(
                          labelText: 'Add Friend Name',
                          prefixIcon: const Icon(Icons.person_add_alt_1_rounded),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onSubmitted: (_) => _addFriend(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _addFriend,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      ),
                      child: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_friends.length, (idx) {
                    final name = _friends[idx];
                    return Chip(
                      avatar: CircleAvatar(
                        backgroundColor: Colors.teal.withValues(alpha: 0.2),
                        child: Text(name[0].toUpperCase(), style: const TextStyle(fontSize: 12)),
                      ),
                      label: Text(name),
                      deleteIcon: idx == 0 ? null : const Icon(Icons.close, size: 16),
                      onDeleted: idx == 0 ? null : () => _removeFriend(idx),
                    );
                  }),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 3. Split Summary & Share Actions
          if (splitVal > 0) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0F766E), Color(0xFF14B8A6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Each Person Pays', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      SizedBox(height: 4),
                      Text('Equal Split', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  Text(
                    '₹${splitVal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Share Reminder to Friends',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ..._friends.where((name) => name != 'You').map((friend) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
                  ),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.teal.withValues(alpha: 0.15),
                    child: Text(friend[0].toUpperCase(), style: const TextStyle(color: Colors.teal)),
                  ),
                  title: Text(friend, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Owes ₹${splitVal.toStringAsFixed(0)}'),
                  trailing: FilledButton.tonalIcon(
                    onPressed: () => _shareOnWhatsApp(friend, splitVal),
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: const Text('WhatsApp'),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}