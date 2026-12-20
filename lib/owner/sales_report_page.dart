import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:stitchfix/firestore_service.dart';
import 'package:stitchfix/helpers.dart';

// One completed request, counted as a sale.
class _Sale {
  final DateTime date;
  final String customer;
  final String service;
  final num amount;

  _Sale(this.date, this.customer, this.service, this.amount);
}

// 1250 -> "1,250.00"
String _commas(num value) {
  final parts = value.toStringAsFixed(2).split(".");
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ",",
  );
  return "$whole.${parts[1]}";
}

String _money(num value) => "₱${_commas(value)}";

// 2026-12-12 (used in the PDF file name)
String _ymd(DateTime d) =>
    "${d.year}-${d.month.toString().padLeft(2, "0")}-${d.day.toString().padLeft(2, "0")}";

// Builds the PDF report. The PDF font has no peso sign, so it prints "PHP".
Future<Uint8List> _buildPdf({
  required String shopName,
  required DateTime from,
  required DateTime to,
  required List<_Sale> sales,
}) async {
  final doc = pw.Document();
  final ordered = [...sales]..sort((a, b) => a.date.compareTo(b.date));
  final num total = ordered.fold<num>(0, (total, s) => total + s.amount);

  pw.Widget cell(String text, {bool bold = false, bool right = false}) {
    return pw.Container(
      alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
      padding: const pw.EdgeInsets.all(5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  final rows = <pw.TableRow>[
    pw.TableRow(
      decoration: pw.BoxDecoration(color: PdfColors.grey300),
      children: [
        cell("Date", bold: true),
        cell("Customer", bold: true),
        cell("Service", bold: true),
        cell("Amount", bold: true, right: true),
      ],
    ),
    ...ordered.map(
      (s) => pw.TableRow(
        children: [
          cell(formatDate(s.date)),
          cell(s.customer),
          cell(s.service),
          cell("PHP ${_commas(s.amount)}", right: true),
        ],
      ),
    ),
    pw.TableRow(
      decoration: pw.BoxDecoration(color: PdfColors.grey200),
      children: [
        cell(""),
        cell(""),
        cell("TOTAL", bold: true),
        cell("PHP ${_commas(total)}", bold: true, right: true),
      ],
    ),
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (pw.Context context) => [
        pw.Text(
          "StitchFix Sales Report",
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        pw.Text(shopName, style: const pw.TextStyle(fontSize: 14)),
        pw.Text(
          "Period: ${formatDate(from)} to ${formatDate(to)}",
          style: const pw.TextStyle(fontSize: 11),
        ),
        pw.Text(
          "Generated: ${formatDate(DateTime.now())}",
          style: const pw.TextStyle(fontSize: 11),
        ),
        pw.SizedBox(height: 14),
        pw.Text(
          "Completed services: ${ordered.length}",
          style: const pw.TextStyle(fontSize: 12),
        ),
        pw.Text(
          "Total sales: PHP ${_commas(total)}",
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 14),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.5),
          columnWidths: {
            0: pw.FlexColumnWidth(2),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(3),
            3: pw.FlexColumnWidth(2),
          },
          children: rows,
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          "Sales are the agreed prices of completed requests (all payments verified).",
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
      ],
    ),
  );

  return doc.save();
}

// Owner: daily / weekly sales and a custom date range, with PDF download.
class SalesReportPage extends StatefulWidget {
  const SalesReportPage({super.key});

  @override
  State<SalesReportPage> createState() => _SalesReportPageState();
}

class _SalesReportPageState extends State<SalesReportPage> {
  final FirestoreService service = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser!.uid;

  late DateTime fromDate;
  late DateTime toDate;
  bool working = false;

  DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  // Monday of this week
  DateTime get weekStart {
    final today = dayStart(DateTime.now());
    return today.subtract(Duration(days: today.weekday - 1));
  }

  @override
  void initState() {
    super.initState();
    fromDate = weekStart;
    toDate = dayStart(DateTime.now());
  }

  // completed bookings -> sales (dated by completion, or by request date)
  List<_Sale> salesFrom(List<QueryDocumentSnapshot> docs) {
    final sales = <_Sale>[];
    for (final doc in docs) {
      final d = doc.data() as Map<String, dynamic>;
      if ((d["status"] ?? "") != "completed") continue;

      final stamp = d["completedAt"] ?? d["createdAt"];
      if (stamp is! Timestamp) continue;

      // the quoted price (fully paid), or the listed price for old requests
      sales.add(
        _Sale(
          stamp.toDate(),
          displayName(d),
          (d["serviceName"] ?? "").toString(),
          bookingTotal(d),
        ),
      );
    }
    sales.sort((a, b) => b.date.compareTo(a.date));
    return sales;
  }

  // sales from one day up to another day (both included)
  List<_Sale> between(List<_Sale> sales, DateTime from, DateTime to) {
    final start = dayStart(from);
    final end = dayStart(to).add(const Duration(days: 1));
    return sales
        .where((s) => !s.date.isBefore(start) && s.date.isBefore(end))
        .toList();
  }

  num total(List<_Sale> list) =>
      list.fold<num>(0, (total, s) => total + s.amount);

  void setRange(DateTime from, DateTime to) {
    setState(() {
      fromDate = from;
      toDate = to;
    });
  }

  Future<void> pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? fromDate : toDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked == null) return;

    setState(() {
      if (isFrom) {
        fromDate = picked;
        if (toDate.isBefore(picked)) toDate = picked;
      } else {
        toDate = picked;
        if (fromDate.isAfter(picked)) fromDate = picked;
      }
    });
  }

  Future<Uint8List> makePdf(List<_Sale> sales) async {
    String shopName = "My Shop";
    final shopDoc = await service.getShopOnce(uid);
    if (shopDoc.exists) {
      shopName = ((shopDoc.data() as Map<String, dynamic>)["name"] ?? shopName)
          .toString();
    }
    return _buildPdf(
      shopName: shopName,
      from: fromDate,
      to: toDate,
      sales: sales,
    );
  }

  String get fileName =>
      "StitchFix_Sales_${_ymd(fromDate)}_to_${_ymd(toDate)}.pdf";

  // Opens the phone's print preview: choose "Save as PDF" to download it.
  Future<void> downloadPdf(List<_Sale> sales) async {
    setState(() => working = true);
    try {
      final bytes = await makePdf(sales);
      await Printing.layoutPdf(
        onLayout: (format) async => bytes,
        name: fileName,
      );
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, "Could not create the PDF: $e");
      }
    }
    if (mounted) setState(() => working = false);
  }

  // Opens the share menu (send the PDF or save it to Files / Drive).
  Future<void> sharePdf(List<_Sale> sales) async {
    setState(() => working = true);
    try {
      final bytes = await makePdf(sales);
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, "Could not share the PDF: $e");
      }
    }
    if (mounted) setState(() => working = false);
  }

  // ------------------------- SMALL WIDGETS -------------------------
  Widget sectionHeader(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget statCard(
    String label,
    num amount,
    int count,
    MaterialColor color,
    IconData icon,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: color.shade700),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: color.shade900),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _money(amount),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: color.shade800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text("$count completed", style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget dateButton(String label, DateTime date, bool isFrom) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      onPressed: () => pickDate(isFrom),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 2),
          Text(
            formatDate(date),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget rangeChip(String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(label),
      backgroundColor: Colors.white,
      side: BorderSide(color: Colors.purple.shade200),
      labelStyle: TextStyle(
        color: Colors.purple.shade800,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      onPressed: onTap,
    );
  }

  // ------------------------- SCREEN -------------------------
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: service.getShopBookings(uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text("Sales Report")),
            body: Center(child: Text("Error: ${snapshot.error}")),
          );
        }
        if (!snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text("Sales Report")),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final allSales = salesFrom(snapshot.data!.docs);
        final today = dayStart(DateTime.now());
        final todaySales = between(allSales, today, today);
        final weekSales = between(allSales, weekStart, today);
        final rangeSales = between(allSales, fromDate, toDate);

        // totals for each day inside the chosen range
        final Map<DateTime, List<_Sale>> byDay = {};
        for (final s in rangeSales) {
          byDay.putIfAbsent(dayStart(s.date), () => []).add(s);
        }
        final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

        return Scaffold(
          appBar: AppBar(title: const Text("Sales Report")),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  statCard(
                    "Today",
                    total(todaySales),
                    todaySales.length,
                    Colors.blue,
                    Icons.today,
                  ),
                  const SizedBox(width: 10),
                  statCard(
                    "This Week",
                    total(weekSales),
                    weekSales.length,
                    Colors.teal,
                    Icons.date_range,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              sectionHeader("Sales by Date Range", Colors.purple.shade400),
              Row(
                children: [
                  Expanded(child: dateButton("From", fromDate, true)),
                  const SizedBox(width: 10),
                  Expanded(child: dateButton("To", toDate, false)),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  rangeChip("Today", () => setRange(today, today)),
                  rangeChip("This Week", () => setRange(weekStart, today)),
                  rangeChip(
                    "This Month",
                    () => setRange(DateTime(today.year, today.month, 1), today),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // total of the range
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF6A1B9A),
                      Color(0xFF9C27B0),
                      Color(0xFFEC407A),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Total sales in this range",
                            style: TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _money(total(rangeSales)),
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        "${rangeSales.length}\ncompleted",
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "Sales are the agreed prices of completed requests. A request is completed once its payments are verified.",
                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
              ),

              // totals per day
              const SizedBox(height: 22),
              sectionHeader("Daily Sales", Colors.teal.shade400),
              if (rangeSales.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    "No completed services in this range.",
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                )
              else
                Card(
                  elevation: 0,
                  color: Colors.white,
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        for (int i = 0; i < days.length; i++) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    "${formatDate(days[i])}  •  ${byDay[days[i]]!.length} service${byDay[days[i]]!.length == 1 ? "" : "s"}",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _money(total(byDay[days[i]]!)),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (i < days.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                ),

              // the completed requests
              if (rangeSales.isNotEmpty) ...[
                const SizedBox(height: 22),
                sectionHeader("Completed Requests", Colors.indigo.shade400),
                ...rangeSales.map((s) {
                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: Colors.green.shade400,
                            width: 5,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.service,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "${s.customer}  •  ${formatDate(s.date)}",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _money(s.amount),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.purple.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
              const SizedBox(height: 16),
            ],
          ),

          // the buttons stay at the bottom so nothing overlaps them
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.purple.withOpacity(0.12),
                  blurRadius: 14,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          icon: working
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.download),
                          label: const Text("Download PDF"),
                          onPressed: (working || rangeSales.isEmpty)
                              ? null
                              : () => downloadPdf(rangeSales),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.share),
                        label: const Text("Share"),
                        onPressed: (working || rangeSales.isEmpty)
                            ? null
                            : () => sharePdf(rangeSales),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}