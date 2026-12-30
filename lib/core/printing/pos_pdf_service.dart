import 'dart:typed_data';

import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:hustle_pos/features/reports/audit_trail/domain/audit_trail_entry.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Abstraction for receipt output so a future Bluetooth thermal ESC/POS
/// printer can be swapped in alongside PDF printing.
abstract interface class ReceiptPrinter {
  Future<void> printReceipt(CompletedSale sale, BusinessProfile profile);
}

/// Default [ReceiptPrinter] that renders an 80mm PDF receipt and opens the
/// system print / save-PDF sheet.
class PdfReceiptPrinter implements ReceiptPrinter {
  const PdfReceiptPrinter();

  @override
  Future<void> printReceipt(CompletedSale sale, BusinessProfile profile) async {
    await Printing.layoutPdf(
      name: 'Receipt_${sale.receiptNumber}',
      onLayout: (_) => PosPdfService.buildReceiptPdfBytes(sale, profile),
    );
  }
}

/// Builds and prints PDF documents for POS receipts, procurement lists, and
/// audit trails.
abstract final class PosPdfService {
  static Future<void> printProcurementList({
    required List<GroceryProduct> products,
    required String shopName,
    required String filterLabel,
  }) async {
    await Printing.layoutPdf(
      name: 'HustlePOS_Procurement_List',
      onLayout: (_) => buildProcurementListPdfBytes(
        products: products,
        shopName: shopName,
        filterLabel: filterLabel,
      ),
    );
  }

  static Future<Uint8List> buildProcurementListPdfBytes({
    required List<GroceryProduct> products,
    required String shopName,
    required String filterLabel,
  }) async {
    final doc = pw.Document();
    final generatedAt = DateFormat.yMMMd().add_jm().format(DateTime.now());

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    shopName.isEmpty ? 'HustlePOS' : shopName,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Procurement & Stock List',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Filter: $filterLabel',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                  pw.Text(
                    'Items: ${products.length}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                  pw.Text(
                    'Generated: $generatedAt',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.grey200,
            ),
            headers: const [
              'Item',
              'Category',
              'In Stock',
              'Min Level',
              'Last Cost',
              'Buy Qty',
            ],
            data: products.map((p) {
              final itemLabel = p.sku != null && p.sku!.isNotEmpty
                  ? '${p.name} (${p.sku})'
                  : p.name;
              return [
                itemLabel,
                p.category,
                p.stockQty.toStringAsFixed(0),
                p.lowStockThreshold.toStringAsFixed(0),
                p.costUsd > 0 ? '\$${p.costUsd.toStringAsFixed(2)}' : '-',
                '[      ]',
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> printAuditTrail({
    required List<AuditTrailEntry> entries,
    required String shopName,
    required String dateFilterLabel,
    String? typeFilterLabel,
  }) async {
    await Printing.layoutPdf(
      name: 'HustlePOS_Audit_Trail',
      onLayout: (_) => buildAuditTrailPdfBytes(
        entries: entries,
        shopName: shopName,
        dateFilterLabel: dateFilterLabel,
        typeFilterLabel: typeFilterLabel,
      ),
    );
  }

  static Future<Uint8List> buildReceiptPdfBytes(
    CompletedSale sale,
    BusinessProfile profile,
  ) async {
    final doc = pw.Document();
    final isUsd = sale.currency == CurrencyCode.usd;
    final totalText = isUsd
        ? '\$${sale.totalUsd.toStringAsFixed(2)}'
        : 'ZiG ${sale.totalZig.toStringAsFixed(0)}';
    final tenderedText = isUsd
        ? '\$${sale.amountTendered.toStringAsFixed(2)}'
        : 'ZiG ${sale.amountTendered.toStringAsFixed(0)}';
    final changeText = isUsd
        ? '\$${sale.changeGiven.toStringAsFixed(2)}'
        : 'ZiG ${sale.changeGiven.toStringAsFixed(0)}';
    final changeLeftText = isUsd
        ? '\$${sale.changeLeft.toStringAsFixed(2)}'
        : 'ZiG ${sale.changeLeft.toStringAsFixed(0)}';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: pw.Text(
                  profile.businessName.isEmpty
                      ? 'HustlePOS'
                      : profile.businessName,
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Center(
                child: pw.Text(
                  '${sale.receiptNumber} | ${DateFormat.yMMMd().add_jm().format(sale.createdAt.toLocal())}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 0.5),
              pw.SizedBox(height: 4),
              ...sale.items.map((item) {
                final lineValue = isUsd
                    ? '\$${item.lineTotalUsd.toStringAsFixed(2)}'
                    : 'ZiG ${item.lineTotalZig(sale.exchangeRate).toStringAsFixed(0)}';
                return pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Text(
                          '${item.quantity.toStringAsFixed(0)}x ${item.name}',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      ),
                      pw.Text(
                        lineValue,
                        style: const pw.TextStyle(fontSize: 9),
                      ),
                    ],
                  ),
                );
              }),
              pw.SizedBox(height: 4),
              pw.Divider(thickness: 0.5),
              pw.SizedBox(height: 4),
              _pdfRow('Payment', sale.paymentMethod.label, fontSize: 9),
              _pdfRow('Tendered', tenderedText, fontSize: 9),
              _pdfRow('Total', totalText, fontSize: 11, bold: true),
              if (sale.changeGiven > 0.005)
                _pdfRow('Change', changeText, fontSize: 9),
              if (sale.changeLeft > 0.005)
                _pdfRow(
                  sale.customerContact != null
                      ? 'Change Left (${sale.customerContact})'
                      : 'Change Left',
                  changeLeftText,
                  fontSize: 9,
                  bold: true,
                ),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  'Thank you for your business!',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> buildAuditTrailPdfBytes({
    required List<AuditTrailEntry> entries,
    required String shopName,
    required String dateFilterLabel,
    String? typeFilterLabel,
  }) async {
    final doc = pw.Document();
    final generatedAt = DateFormat.yMMMd().add_jm().format(DateTime.now());

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    shopName.isEmpty ? 'HustlePOS' : shopName,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Transaction Audit Trail',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Period: ${_pdfSafe(dateFilterLabel)}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                  if (typeFilterLabel != null)
                    pw.Text(
                      'Filter: ${_pdfSafe(typeFilterLabel)}',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  pw.Text(
                    'Generated: $generatedAt',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.grey200,
            ),
            headers: const ['Date / Time', 'Type', 'Transaction', 'Details', 'Amount / Qty'],
            data: entries.map((e) {
              return [
                DateFormat('yyyy-MM-dd HH:mm').format(e.createdAt.toLocal()),
                _pdfSafe(e.type.label),
                _pdfSafe(e.title),
                _pdfSafe(e.subtitle),
                _pdfSafe(e.valueLabel),
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static String _pdfSafe(String text) {
    return text
        .replaceAll('•', '|')
        .replaceAll('—', '-')
        .replaceAll('–', '-');
  }

  static pw.Widget _pdfRow(
    String label,
    String value, {
    double fontSize = 9,
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: fontSize,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(child: pw.Text(label, style: style)),
          pw.Text(value, style: style),
        ],
      ),
    );
  }
}
