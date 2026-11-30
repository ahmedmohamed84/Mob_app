import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/entity_repo.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

/// Fetches raw PDF bytes from the signed server URL without opening an external browser.
Future<Uint8List> _downloadSignedBytes(ApiClient api, String type, int? id, Map<String, dynamic>? query) async {
  final signedUrl = await api.fetchPdfUrl(type, id, query);
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 25),
    receiveTimeout: const Duration(seconds: 90),
    responseType: ResponseType.bytes,
    followRedirects: true,
    validateStatus: (s) => s != null && s < 500,
  ));
  final resp = await dio.get<List<int>>(signedUrl);
  if (resp.statusCode != 200 || resp.data == null || resp.data!.isEmpty) {
    throw ApiException('تعذر تحميل المستند من السيرفر (HTTP ${resp.statusCode}).');
  }
  return Uint8List.fromList(resp.data!);
}

/// Opens a PDF directly inside the app with native zoom, print, and share/save controls.
Future<void> openInAppPdf(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String type,
  int? id,
  Map<String, dynamic>? query,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => InAppPdfViewerPage(
        title: title,
        type: type,
        id: id,
        query: query,
      ),
    ),
  );
}

/// Downloads an Excel (.xlsx) file directly and saves/shares it natively without opening a browser.
Future<void> downloadInAppExcel(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String type,
  int? id,
  Map<String, dynamic>? query,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(
    content: Text('جاري تجهيز وتحميل ملف الإكسيل...'),
    duration: Duration(seconds: 2),
  ));
  try {
    final api = ref.read(apiClientProvider);
    final bytes = await _downloadSignedBytes(api, type, id, {'format': 'excel', ...?query});
    final dir = await getApplicationDocumentsDirectory();
    final safeName = '${type}_${id ?? 'report'}_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    final file = File('${dir.path}${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);

    if (Platform.isWindows) {
      // Open directly in Microsoft Excel / default handler on Windows Desktop
      await Process.run('cmd', ['/c', 'start', '', file.path]);
      if (context.mounted) {
        messenger.showSnackBar(SnackBar(
          content: Text('تم حفظ وفتح ملف الإكسيل في: ${file.path}'),
          backgroundColor: AppColors.success,
        ));
      }
    } else {
      await Share.shareXFiles([XFile(file.path)], text: title);
    }
  } catch (err) {
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('$err'), backgroundColor: AppColors.danger));
    }
  }
}

/// Interactive Report Options Sheet (Date Range Presets + Custom Dates + Optional Material/Driver Picker + PDF/Excel).
Future<void> showReportOptionsAndOpen(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String type,
  int? id,
  bool supportsExcel = false,
  bool showDateRange = true,
  bool showMaterialPicker = false,
  bool showDriverPicker = false,
  String? defaultFromDate,
  String? defaultToDate,
}) async {
  await showSheet(
    context,
    _ReportOptionsSheet(
      title: title,
      type: type,
      id: id,
      supportsExcel: supportsExcel,
      showDateRange: showDateRange,
      showMaterialPicker: showMaterialPicker,
      showDriverPicker: showDriverPicker,
      defaultFromDate: defaultFromDate,
      defaultToDate: defaultToDate,
    ),
  );
}

class _ReportOptionsSheet extends ConsumerStatefulWidget {
  const _ReportOptionsSheet({
    required this.title,
    required this.type,
    this.id,
    required this.supportsExcel,
    required this.showDateRange,
    required this.showMaterialPicker,
    required this.showDriverPicker,
    this.defaultFromDate,
    this.defaultToDate,
  });

  final String title;
  final String type;
  final int? id;
  final bool supportsExcel;
  final bool showDateRange;
  final bool showMaterialPicker;
  final bool showDriverPicker;
  final String? defaultFromDate;
  final String? defaultToDate;

  @override
  ConsumerState<_ReportOptionsSheet> createState() => _ReportOptionsSheetState();
}

class _ReportOptionsSheetState extends ConsumerState<_ReportOptionsSheet> {
  String _preset = 'all'; // 'all' | 'this_month' | 'last_month' | 'this_year' | 'custom'
  DateTime? _from;
  DateTime? _to;
  String? _materialId;
  String? _driverId;

  @override
  void initState() {
    super.initState();
    if (widget.defaultFromDate != null || widget.defaultToDate != null) {
      _preset = 'custom';
      _from = dateOf(widget.defaultFromDate);
      _to = dateOf(widget.defaultToDate) ?? DateTime.now();
    } else {
      _applyPreset('all');
    }
  }

  void _applyPreset(String p) {
    final now = DateTime.now();
    setState(() {
      _preset = p;
      switch (p) {
        case 'this_month':
          _from = DateTime(now.year, now.month, 1);
          _to = now;
        case 'last_month':
          final prev = DateTime(now.year, now.month - 1, 1);
          _from = prev;
          _to = DateTime(now.year, now.month, 0);
        case 'this_year':
          _from = DateTime(now.year, 1, 1);
          _to = now;
        case 'custom':
          _from ??= DateTime(now.year, now.month, 1);
          _to ??= now;
        default: // 'all'
          _from = null;
          _to = null;
      }
    });
  }

  Map<String, dynamic> _buildQuery() => {
        if (_from != null) 'from_date': dayKey(_from!),
        if (_to != null) 'to_date': dayKey(_to!),
        if (_materialId != null && _materialId!.isNotEmpty) 'material_id': _materialId,
        if (_driverId != null && _driverId!.isNotEmpty) 'driver_id': _driverId,
      };

  Future<void> _pickDate(bool isFrom) async {
    final init = (isFrom ? _from : _to) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: init,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _preset = 'custom';
        if (isFrom) {
          _from = picked;
        } else {
          _to = picked;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mats = widget.showMaterialPicker
        ? (ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[])
        : const <Doc>[];
    final drivers = widget.showDriverPicker
        ? (ref.watch(docsProvider('drivers')).valueOrNull ?? const <Doc>[])
        : const <Doc>[];

    if (widget.showMaterialPicker && _materialId == null && mats.isNotEmpty) {
      final cement = mats.where((m) => m.s('name').contains('أسمنت') || m.s('name').contains('اسمنت')).firstOrNull;
      _materialId = (cement ?? mats.first).id;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy),
          ),
          const SizedBox(height: 4),
          const Text(
            'اختر الفترة الزمنية وخيارات التقرير، ثم اعرضه واطبعه مباشرة داخل التطبيق.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 14),
          if (widget.showDateRange) ...[
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final p in const [
                ('all', 'الكل (من البداية)'),
                ('this_month', 'هذا الشهر'),
                ('last_month', 'الشهر الماضي'),
                ('this_year', 'هذه السنة'),
                ('custom', 'فترة مخصصة'),
              ])
                ChoiceChip(
                  label: Text(p.$2, style: const TextStyle(fontSize: 12)),
                  selected: _preset == p.$1,
                  onSelected: (_) => _applyPreset(p.$1),
                ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(true),
                  icon: const Icon(Icons.date_range_rounded, size: 18),
                  label: Text(_from != null ? 'من: ${dateStr(_from)}' : 'من: البداية'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(false),
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(_to != null ? 'إلى: ${dateStr(_to)}' : 'إلى: اليوم'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
          ],
          if (widget.showMaterialPicker && mats.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: mats.any((m) => m.id == _materialId) ? _materialId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المادة / الأسمنت'),
                items: [for (final m in mats) DropdownMenuItem(value: m.id, child: Text(m.s('name')))],
                onChanged: (v) => setState(() => _materialId = v),
              ),
            ),
          if (widget.showDriverPicker && drivers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: _driverId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'السائق (اختياري)'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('جميع السائقين')),
                  for (final d in drivers) DropdownMenuItem(value: d.id, child: Text(d.s('name'))),
                ],
                onChanged: (v) => setState(() => _driverId = v),
              ),
            ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: PFilledButton(
                onPressed: () {
                  final q = _buildQuery();
                  final nav = Navigator.of(context);
                  nav.pop();
                  openInAppPdf(
                    context,
                    ref,
                    title: widget.title,
                    type: widget.type,
                    id: widget.id,
                    query: q,
                  );
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.picture_as_pdf_rounded, size: 18),
                    SizedBox(width: 6),
                    Text('معاينة وطباعة داخل التطبيق'),
                  ],
                ),
              ),
            ),
            if (widget.supportsExcel) ...[
              const SizedBox(width: 10),
              POutlinedButton(
                onPressed: () {
                  final q = _buildQuery();
                  Navigator.of(context).pop();
                  downloadInAppExcel(
                    context,
                    ref,
                    title: widget.title,
                    type: widget.type,
                    id: widget.id,
                    query: q,
                  );
                },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.table_view_rounded, size: 18, color: AppColors.success),
                    SizedBox(width: 4),
                    Text('Excel'),
                  ],
                ),
              ),
            ],
          ]),
        ],
      ),
    );
  }
}

/// Full-featured In-App PDF Preview, Print, and Share/Save Screen (Windows & Android).
class InAppPdfViewerPage extends ConsumerStatefulWidget {
  const InAppPdfViewerPage({
    super.key,
    required this.title,
    required this.type,
    this.id,
    this.query,
  });

  final String title;
  final String type;
  final int? id;
  final Map<String, dynamic>? query;

  @override
  ConsumerState<InAppPdfViewerPage> createState() => _InAppPdfViewerPageState();
}

class _InAppPdfViewerPageState extends ConsumerState<InAppPdfViewerPage> {
  Future<Uint8List>? _pdfFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _pdfFuture = _downloadSignedBytes(
        ref.read(apiClientProvider),
        widget.type,
        widget.id,
        widget.query,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final safeFileName = '${widget.type}_${widget.id ?? 'report'}.pdf';

    return Scaffold(
      backgroundColor: AppColors.lightGray,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'إعادة التحميل',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
        ],
      ),
      body: FutureBuilder<Uint8List>(
        future: _pdfFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('جاري تجهيز التقرير للعرض والطباعة داخل التطبيق...', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            );
          }

          if (snap.hasError || !snap.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 52, color: AppColors.danger),
                    const SizedBox(height: 12),
                    Text(
                      '${snap.error ?? 'تعذر تحميل التقرير'}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 16),
                    PFilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                  ],
                ),
              ),
            );
          }

          final pdfBytes = snap.data!;
          return PdfPreview(
            build: (_) async => pdfBytes,
            pdfFileName: safeFileName,
            allowPrinting: true,
            allowSharing: true,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            loadingWidget: const Center(child: CircularProgressIndicator()),
          );
        },
      ),
    );
  }
}
