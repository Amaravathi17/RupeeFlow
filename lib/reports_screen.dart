import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'main.dart';

class ReportsScreen extends StatelessWidget {
  final double totalIncome;
  final double totalExpense;
  final List<Expense> expenses;

  const ReportsScreen({
    super.key,
    required this.totalIncome,
    required this.totalExpense,
    required this.expenses,
  });

  String _buildCsvContent() {
    final buffer = StringBuffer();
    buffer.writeln('Date,Title,Category,Amount');
    for (final e in expenses) {
      final dateStr = '${e.date.year}-${e.date.month.toString().padLeft(2, '0')}-${e.date.day.toString().padLeft(2, '0')}';
      final safeTitle = e.title.replaceAll(',', ' ');
      buffer.writeln('$dateStr,$safeTitle,${e.category},${e.amount.toStringAsFixed(2)}');
    }
    buffer.writeln('');
    buffer.writeln('Summary,Total Income,,${totalIncome.toStringAsFixed(2)}');
    buffer.writeln('Summary,Total Expense,,${totalExpense.toStringAsFixed(2)}');
    buffer.writeln('Summary,Net Savings,,${(totalIncome - totalExpense).toStringAsFixed(2)}');
    return buffer.toString();
  }

  Future<void> _exportCsv(BuildContext context) async {
    final csv = _buildCsvContent();
    await Clipboard.setData(ClipboardData(text: csv));
    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A)),
                SizedBox(width: 8),
                Text(
                  'CSV Copied to Clipboard!',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Paste directly into Excel, Google Sheets, or any .csv file:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.teal.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  csv,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final netBalance = totalIncome - totalExpense;
    final savingsRate = totalIncome > 0
        ? ((netBalance / totalIncome) * 100).clamp(0.0, 100.0)
        : 0.0;

    final categories = ['Food', 'Travel', 'Shopping', 'Bills', 'Other'];
    final catColors = <String, Color>{
      'Food': const Color(0xFFF97316),
      'Travel': const Color(0xFF3B82F6),
      'Shopping': const Color(0xFFA855F7),
      'Bills': const Color(0xFFEF4444),
      'Other': const Color(0xFF14B8A6),
    };

    final Map<String, double> totals = {for (final c in categories) c: 0.0};
    for (final e in expenses) {
      totals[e.category] = (totals[e.category] ?? 0.0) + e.amount;
    }

    final maxSpend = totals.values.fold(0.0, (m, v) => v > m ? v : m);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111518) : const Color(0xFFF2F7F6),
      appBar: AppBar(
        title: const Text('Financial Reports', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
              ),
              onPressed: () => _exportCsv(context),
              icon: const Icon(Icons.table_chart_rounded, size: 18),
              label: const Text('Export CSV'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        children: [
          // Summary Banner
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Monthly Cashflow Summary',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _summaryCol('Income', '₹${totalIncome.toStringAsFixed(0)}'),
                    _summaryCol('Spent', '₹${totalExpense.toStringAsFixed(0)}'),
                    _summaryCol('Savings Rate', '${savingsRate.toStringAsFixed(0)}%'),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),
          const Text(
            'Category Comparison Chart',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          Container(
            height: 230,
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A1F24) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF0D9488).withValues(alpha: 0.18),
              ),
            ),
            child: maxSpend <= 0
                ? const Center(child: Text('No expense data for this month yet'))
                : BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: maxSpend * 1.2,
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= categories.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  categories[idx],
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(categories.length, (idx) {
                        final cat = categories[idx];
                        return BarChartGroupData(
                          x: idx,
                          barRods: [
                            BarChartRodData(
                              toY: totals[cat] ?? 0,
                              color: catColors[cat] ?? Colors.teal,
                              width: 22,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
          ),

          const SizedBox(height: 22),
          const Text(
            'Category Breakdown Table',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          ...categories.map((cat) {
            final amt = totals[cat] ?? 0.0;
            final pct = totalExpense > 0 ? (amt / totalExpense) * 100 : 0.0;
            final color = catColors[cat] ?? Colors.teal;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A1F24) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.2)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      CircleAvatar(radius: 6, backgroundColor: color),
                      const SizedBox(width: 10),
                      Text(cat, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  Text(
                    '₹${amt.toStringAsFixed(0)} (${pct.toStringAsFixed(0)}%)',
                    style: TextStyle(fontWeight: FontWeight.bold, color: color),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _summaryCol(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          val,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}