import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/payment_status.dart';
import '../../../../core/utils/pdf_file_saver.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rentiq_loader.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';

/// Builds a printable / shareable PDF invoice document from a [RentalBooking].
abstract final class RentalInvoicePdfBuilder {
  static String invoiceNumberFor(RentalBooking booking) =>
      'INV-${booking.id.replaceAll('#', '')}';

  static String paymentStatusLabel(
    RentalBooking booking, {
    RentalInvoice? serverInvoice,
  }) {
    final mapped = resolvePaymentStatus(
      rawPaymentStatus: booking.paymentStatus.isNotEmpty
          ? booking.paymentStatus
          : serverInvoice?.paymentStatus,
      rawPaymentMethod: booking.paymentMethod.name,
      rawBookingStatus: booking.status.name,
      paymentId: booking.paymentId,
    );
    return '${mapped.label} (${_paymentMethodLabel(booking.paymentMethod)})';
  }

  static String _paymentMethodLabel(PaymentMethodType method) {
    switch (method) {
      case PaymentMethodType.upi:
        return 'UPI';
      case PaymentMethodType.card:
        return 'Card';
      case PaymentMethodType.netBanking:
        return 'Net Banking';
      case PaymentMethodType.wallets:
        return 'Wallet';
    }
  }

  static Future<Uint8List?> _tryLoadLogoBytes() async {
    try {
      final data = await rootBundle.load(AppAssets.rentiqLogo);
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> build({
    required RentalBooking booking,
    required String customerName,
    RentalInvoice? serverInvoice,
    DateTime? issuedAt,
  }) async {
    final doc = pw.Document();
    final fmt = DateFormat('dd MMM yyyy');
    final issueDate = serverInvoice?.issuedAt ?? issuedAt ?? DateTime.now();
    final gstRatePct = serverInvoice?.gstRate ?? (AppConstants.gstRate * 100);
    final baseRent = serverInvoice?.baseRent ??
        (booking.subtotal / (1 + gstRatePct / 100)).round();
    final gstAmount = serverInvoice?.gstAmount ?? (booking.subtotal - baseRent);
    final unitName = booking.product.unitForPlan(booking.planType);
    final statusText = booking.isCompleted
        ? 'Completed'
        : (booking.isCancelled ? 'Cancelled' : 'Active');
    final invoiceNo = serverInvoice?.invoiceNumber.isNotEmpty == true
        ? serverInvoice!.invoiceNumber
        : invoiceNumberFor(booking);
    final paymentStatus = paymentStatusLabel(
      booking,
      serverInvoice: serverInvoice,
    );
    final logoBytes = await _tryLoadLogoBytes();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Row(
                  children: [
                    if (logoBytes != null) ...[
                      pw.Image(pw.MemoryImage(logoBytes), height: 34),
                      pw.SizedBox(width: 10),
                    ],
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'RENTIQ TAX INVOICE',
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Invoice $invoiceNo  |  Date: ${fmt.format(issueDate)}',
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey200,
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.Text(
                    statusText.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Divider(color: PdfColors.grey300),
            pw.SizedBox(height: 12),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'RENTER DETAILS',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        (serverInvoice?.renterName.isNotEmpty == true)
                            ? serverInvoice!.renterName
                            : customerName,
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                      pw.Text(booking.address.phone),
                      pw.Text(
                        (serverInvoice?.renterAddress.isNotEmpty == true)
                            ? serverInvoice!.renterAddress
                            : '${booking.address.label} - ${booking.address.addressLine}',
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'PROVIDER DETAILS',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        (serverInvoice?.providerName.isNotEmpty == true)
                            ? serverInvoice!.providerName
                            : booking.product.ownerName,
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                      pw.Text(
                        (serverInvoice?.providerGstin.isNotEmpty == true)
                            ? 'GSTIN: ${serverInvoice!.providerGstin}'
                            : booking.product.ownerLocation,
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text('Order ID: ${booking.id}'),
                      pw.Text(
                        'Period: ${fmt.format(booking.startDate)} - ${fmt.format(booking.endDate)}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    booking.product.name,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Category: ${booking.product.category}  |  Duration: ${booking.durationUnits} $unitName(s)  |  Qty: ${booking.quantity}',
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                  pw.SizedBox(height: 12),
                  pw.Divider(color: PdfColors.grey300),
                  _pdfRow('Base Rental Charges', 'INR $baseRent'),
                  _pdfRow(
                    'Taxes & GST (${gstRatePct.toStringAsFixed(gstRatePct % 1 == 0 ? 0 : 1)}%)',
                    'INR $gstAmount',
                  ),
                  if (serverInvoice != null && serverInvoice.discountAmount > 0)
                    _pdfRow('Discount', '- INR ${serverInvoice.discountAmount}'),
                  if (booking.lateFeeAmount > 0)
                    _pdfRow(
                      'Late Return Fee (${booking.lateDays}d @ 50%/day)',
                      'INR ${booking.lateFeeAmount}',
                    ),
                  _pdfRow(
                    'Security Deposit (Refundable)',
                    'INR ${serverInvoice?.securityDeposit ?? booking.securityDeposit}',
                  ),
                  pw.Divider(color: PdfColors.grey300),
                  _pdfRow(
                    'Total Paid',
                    'INR ${serverInvoice != null && serverInvoice.totalPaid > 0 ? serverInvoice.totalPaid : (booking.totalPaid + booking.lateFeeAmount)}',
                    isBold: true,
                  ),
                  pw.SizedBox(height: 4),
                  _pdfRow('Payment Status', paymentStatus),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static pw.Widget _pdfRow(String label, String value, {bool isBold = false}) {
    final style = pw.TextStyle(
      fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontSize: isBold ? 12 : 11,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }
}

/// Detailed Invoice preview screen with PDF download & share actions.
class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  ConsumerState<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends ConsumerState<InvoiceScreen> {
  bool _isBusy = false;

  String _invoiceFileName(RentalBooking booking) {
    final cleanId = booking.id.replaceAll('#', '');
    return 'Rentiq_Invoice_$cleanId.pdf';
  }

  Future<void> _downloadPdf(
    RentalBooking booking,
    String customerName,
    RentalInvoice? serverInvoice,
  ) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final bytes = await RentalInvoicePdfBuilder.build(
        booking: booking,
        customerName: customerName,
        serverInvoice: serverInvoice,
      );
      final fileName = _invoiceFileName(booking);
      String? savedPath;
      if (kIsWeb) {
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      } else {
        try {
          savedPath = await savePdfBytesToDevice(
            bytes: bytes,
            fileName: fileName,
          );
        } on MissingPluginException {
          // Desktop/headless fallback: continue to preview/share.
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              savedPath != null
                  ? 'Saved to Downloads: $fileName'
                  : 'Invoice ready: $fileName',
            ),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () {
                if (!mounted) return;
                _openPdfPreview(booking, customerName, serverInvoice);
              },
            ),
          ),
        );
    } on PlatformException catch (e) {
      if (!mounted) return;
      final isPerm = (e.code).toLowerCase().contains('perm') ||
          (e.message ?? '').toLowerCase().contains('permission');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isPerm
                ? 'Storage permission denied. Enable file access in Settings.'
                : 'Unable to export PDF: ${e.message ?? e.code}',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to generate invoice PDF. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _openPdfPreview(
    RentalBooking booking,
    String customerName,
    RentalInvoice? serverInvoice,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            title: Text(
              'Invoice Preview',
              style: AppTypography.appBarTitle(),
            ),
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
              ),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ),
          body: PdfPreview(
            allowPrinting: false,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            pdfFileName: _invoiceFileName(booking),
            build: (_) => RentalInvoicePdfBuilder.build(
              booking: booking,
              customerName: customerName,
              serverInvoice: serverInvoice,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sharePdf(
    RentalBooking booking,
    String customerName,
    RentalInvoice? serverInvoice,
  ) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final bytes = await RentalInvoicePdfBuilder.build(
        booking: booking,
        customerName: customerName,
        serverInvoice: serverInvoice,
      );
      final fileName = _invoiceFileName(booking);
      if (kIsWeb) {
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      } else {
        final xFile = XFile.fromData(
          bytes,
          mimeType: 'application/pdf',
          name: fileName,
        );
        await SharePlus.instance.share(
          ShareParams(
            files: [xFile],
            subject:
                'Rentiq Invoice ${serverInvoice?.invoiceNumber ?? RentalInvoicePdfBuilder.invoiceNumberFor(booking)}',
          ),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sharing invoice ${booking.id}')),
      );
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Share sheet is unavailable on this device.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to share invoice. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);
    final user = ref.watch(authProvider).currentUser;
    final decodedId = Uri.decodeComponent(widget.orderId);

    return bookingsAsync.when(
      data: (bookings) {
        if (bookings.isEmpty) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Invoice',
                    onBack: () => popOrGo(context, AppRoutes.rentalHistory),
                  ),
                  const Expanded(
                    child: Center(child: Text('No booking record found.')),
                  ),
                ],
              ),
            ),
          );
        }
        final booking = bookings
            .where((b) => b.id == decodedId || b.id == widget.orderId)
            .firstOrNull;
        if (booking == null) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Invoice',
                    onBack: () => popOrGo(context, AppRoutes.bookings),
                  ),
                  const Expanded(
                    child: Center(child: Text('Matching booking record not found.')),
                  ),
                ],
              ),
            ),
          );
        }
        final serverInvoice = ref.watch(bookingInvoiceProvider(booking.id)).value;
        final dateFmt = DateFormat('dd MMM yyyy');
        final issuedDate =
            dateFmt.format(serverInvoice?.issuedAt ?? DateTime.now());
        final invoiceNo = (serverInvoice != null &&
                serverInvoice.invoiceNumber.isNotEmpty)
            ? serverInvoice.invoiceNumber
            : RentalInvoicePdfBuilder.invoiceNumberFor(booking);
        final gstRatePct =
            serverInvoice?.gstRate ?? (AppConstants.gstRate * 100);
        final baseRent = serverInvoice?.baseRent ??
            (booking.subtotal / (1 + gstRatePct / 100)).round();
        final gstAmount =
            serverInvoice?.gstAmount ?? (booking.subtotal - baseRent);
        final unitName = booking.product.unitForPlan(booking.planType);
        final unitPlural = booking.durationUnits == 1
            ? unitName
            : '${unitName}s';
        final statusLabel = booking.isCompleted
            ? 'Completed'
            : (booking.isCancelled ? 'Cancelled' : 'Active');

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: Responsive.clampWidth(context),
                ),
                child: Column(
                  children: [
                    AppHeaderBar(
                      title: 'Invoice',
                      onBack: () => popOrGo(context, AppRoutes.rentalHistory),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          6,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppColors.borderLight),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const HighQualityImage(
                                        source: AppAssets.rentiqLogo,
                                        height: 36,
                                        fit: BoxFit.contain,
                                      ),
                                      const Spacer(),
                                      StatusBadge(
                                        label: statusLabel,
                                        tone: booking.isCompleted
                                            ? StatusBadgeTone.mint
                                            : StatusBadgeTone.neutral,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  const Divider(color: AppColors.border),
                                  const SizedBox(height: 12),
                                  _InvoiceMetaRow(
                                    label: 'Invoice No',
                                    value: invoiceNo,
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Invoice Date',
                                    value: issuedDate,
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Order ID',
                                    value: booking.id,
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Product',
                                    value: booking.product.name,
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Rental Period',
                                    value:
                                        '${dateFmt.format(booking.startDate)} - ${dateFmt.format(booking.endDate)}',
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Renter',
                                    value: user.name,
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Provider',
                                    value: booking.product.ownerName,
                                  ),
                                  const SizedBox(height: 6),
                                  _InvoiceMetaRow(
                                    label: 'Payment Status',
                                    value: RentalInvoicePdfBuilder
                                        .paymentStatusLabel(
                                      booking,
                                      serverInvoice: serverInvoice,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const Divider(color: AppColors.border),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Price Breakdown',
                                    style: AppTypography.sectionTitle(),
                                  ),
                                  const SizedBox(height: 10),
                                  _InvoiceMetaRow(
                                    label:
                                        'Rental Base (${booking.durationUnits} $unitPlural)',
                                    value: CurrencyFormatter.format(baseRent),
                                  ),
                                  const SizedBox(height: 8),
                                  _InvoiceMetaRow(
                                    label:
                                        'Taxes & GST (${gstRatePct.toStringAsFixed(0)}%)',
                                    value: CurrencyFormatter.format(gstAmount),
                                  ),
                                  if (booking.lateFeeAmount > 0) ...[
                                    const SizedBox(height: 8),
                                    _InvoiceMetaRow(
                                      label:
                                          'Late Return Fee (${booking.lateDays}d · 50%/day)',
                                      value: CurrencyFormatter.format(
                                        booking.lateFeeAmount,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  _InvoiceMetaRow(
                                    label: 'Security Deposit',
                                    value: CurrencyFormatter.format(
                                      booking.securityDeposit,
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(color: AppColors.border),
                                  ),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Total Amount',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              AppTypography.cardTitle().copyWith(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        CurrencyFormatter.format(
                                          booking.totalPaid +
                                              booking.lateFeeAmount,
                                        ),
                                        style:
                                            AppTypography.cardTitle().copyWith(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        8,
                        AppSpacing.screenHorizontal,
                        16,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedPillButton(
                              label: 'Preview',
                              height: 48,
                              onPressed: _isBusy
                                  ? null
                                  : () => _openPdfPreview(
                                        booking,
                                        user.name,
                                        serverInvoice,
                                      ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedPillButton(
                              label: 'Share',
                              height: 48,
                              onPressed: _isBusy
                                  ? null
                                  : () => _sharePdf(
                                        booking,
                                        user.name,
                                        serverInvoice,
                                      ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: PrimaryPillButton(
                              label: 'Download',
                              height: 48,
                              isLoading: _isBusy,
                              onPressed: _isBusy
                                  ? null
                                  : () => _downloadPdf(
                                        booking,
                                        user.name,
                                        serverInvoice,
                                      ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        body: RentiqLoader.fullScreen(message: 'Loading invoice...'),
      ),
      error: (_, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              AppHeaderBar(
                title: 'Invoice',
                onBack: () => popOrGo(context, AppRoutes.rentalHistory),
              ),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Unable to load invoice'),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: 140,
                        child: PrimaryPillButton(
                          label: 'Retry',
                          height: 42,
                          onPressed: () => ref.invalidate(bookingsProvider),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvoiceMetaRow extends StatelessWidget {
  const _InvoiceMetaRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(
              color: AppColors.textSecondary,
            ).copyWith(fontSize: 13),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
          ),
        ),
      ],
    );
  }
}
