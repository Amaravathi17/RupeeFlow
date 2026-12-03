import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'main.dart'; // Expense model access panna

class ReportsScreen extends StatefulWidget {
  final double totalIncome;
  final double totalExpense;
  final List<Expense> expenses;

  const ReportsScreen({
    super.key,
    required this.totalIncome,
    required this.totalExpense,
    required this.expenses,
  });

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final Map<String, Color> categoryColors = {
    'Food': Colors.orange,
    'Travel': Colors.blue,
    'Shopping': Colors.purple,
    'Bills': Colors.red,
    'Other': Colors.teal,
  };

  Map<String, double> _calculateCategoryTotals() {
    final Map<String, double> map = {};
    for (var e in widget.expenses) {
      map[e.category] = (map[e.category] ?? 0.0) + e.amount;
    }
    return map;
  }

  Future<void> _generateAndSharePdf() async {
    final pdf = pw.Document();
    final netSavings = widget.totalIncome - widget.totalExpense;
    final now = DateTime.now();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(24),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Expense Tracker Statement',
                          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Generated on: ${now.day}/${now.month}/${now.year}',
                          style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 11),
                        ),
                      ],
                    ),
                    pw.PdfLogo(),
                  ],
                ),
                pw.Divider(thickness: 1, height: 25),

                // Financial Summary Box
                pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _buildPdfStat('Total Income', 'INR ${widget.totalIncome.toStringAsFixed(2)}'),
                      _buildPdfStat('Total Expense', 'INR ${widget.totalExpense.toStringAsFixed(2)}'),
                      _buildPdfStat('Net Savings', 'INR ${netSavings.toStringAsFixed(2)}'),
                    ],
                  ),
                ),
                pw.SizedBox(height: 20),

                pw.Text(
                  'Transaction Item Details',
                  style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 10),

                // Transactions Table
                pw.TableHelper.fromTextArray(
                  headers: ['Date', 'Category', 'Description', 'Amount'],
                  data: widget.expenses.map((e) {
                    return [
                      '${e.date.day}/${e.date.month}/${e.date.year}',
                      e.category,
                      e.title,
                      'INR ${e.amount.toStringAsFixed(2)}',
                    ];
                  }).toList(),
                  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
                  cellHeight: 28,
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerLeft,
                    2: pw.Alignment.centerLeft,
                    3: pw.Alignment.centerRight,
                  },
                ),
              ],
            ),
          );
        },
      ),
    );

    // Share / Print intent
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'Expense_Statement_${now.month}_${now.year}.pdf',
    );
  }

  pw.Widget _buildPdfStat(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
        pw.SizedBox(height: 4),
        pw.Text(value, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final netSavings = widget.totalIncome - widget.totalExpense;
    final savingsRate = widget.totalIncome > 0
        ? ((netSavings / widget.totalIncome) * 100).clamp(0.0, 100.0)
        : 0.0;
    final catTotals = _calculateCategoryTotals();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF7F9FB),
      appBar: AppBar(
        title: const Text('Reports & Analytics', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'Export & Share PDF Statement',
            onPressed: widget.expenses.isEmpty ? null : _generateAndSharePdf,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Metric Cards
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  'Income',
                  '₹${widget.totalIncome.toStringAsFixed(0)}',
                  Icons.arrow_downward_rounded,
                  Colors.green,
                  isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  'Expenses',
                  '₹${widget.totalExpense.toStringAsFixed(0)}',
                  Icons.arrow_upward_rounded,
                  Colors.redAccent,
                  isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  'Net Savings',
                  '₹${netSavings.toStringAsFixed(0)}',
                  Icons.savings_outlined,
                  Colors.teal,
                  isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  'Savings Rate',
                  '${savingsRate.toStringAsFixed(1)}%',
                  Icons.pie_chart_outline_rounded,
                  Colors.blueAccent,
                  isDark,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // 2. Category Bar Chart Breakdown
          const Text(
            'Category Spending Comparison',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
              ),
            ),
            child: SizedBox(
              height: 220,
              child: catTotals.isEmpty
                  ? Center(
                      child: Text(
                        'No expense data to analyze',
                        style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
                      ),
                    )
                  : BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        maxY: (catTotals.values.isEmpty
                                ? 100.0
                                : catTotals.values.reduce((a, b) => a > b ? a : b)) *
                            1.2,
                        barTouchData: BarTouchData(enabled: true),
                        titlesData: FlTitlesData(
                          show: true,
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (value, meta) {
                                final index = value.toInt();
                                if (index < 0 || index >= catTotals.keys.length) {
                                  return const SizedBox.shrink();
                                }
                                final title = catTotals.keys.elementAt(index);
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    title.length > 5 ? '${title.substring(0, 4)}..' : title,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.grey[400] : Colors.grey[700],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        gridData: const FlGridData(show: false),
                        barGroups: catTotals.entries.toList().asMap().entries.map((item) {
                          final idx = item.key;
                          final entry = item.value;
                          return BarChartGroupData(
                            x: idx,
                            barRods: [
                              BarChartRodData(
                                toY: entry.value,
                                color: categoryColors[entry.key] ?? Colors.teal,
                                width: 22,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
            ),
          ),

          const SizedBox(height: 24),

          // 3. Export PDF Action Tile
          FilledButton.icon(
            onPressed: widget.expenses.isEmpty ? null : _generateAndSharePdf,
            icon: const Icon(Icons.picture_as_pdf_rounded),
            label: const Text('Download / Share PDF Statement'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildMetricCard(
    String title,
    String value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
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
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              CircleAvatar(
                radius: 14,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, size: 16, color: color),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}