import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/entity_repo.dart';

/// Exports a live JSON snapshot of key station records via the OS share sheet.
Future<void> exportSnapshotJson(WidgetRef ref, String plantName) async {
  const collections = [
    'customers',
    'salesInvoices',
    'customerPayments',
    'tickets',
    'suppliers',
    'purchaseInvoices',
    'supplierPayments',
    'materials',
    'treasuries',
    'expenses',
    'cheques',
    'employees',
  ];

  final repo = ref.read(entityRepoProvider);
  final out = <String, dynamic>{
    'app': 'AERQON ERP Mobile',
    'plant': plantName,
    'exportedAt': DateTime.now().toIso8601String(),
  };

  for (final c in collections) {
    try {
      final docs = await repo.fetchCollection(c);
      out[c] = [for (final d in docs) d.data];
    } catch (_) {}
  }

  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().toIso8601String().substring(0, 10);
  final file = File('${dir.path}/aerqon_snapshot_$stamp.json');
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(out));
  await Share.shareXFiles([XFile(file.path)], text: 'نسخة بيانات $plantName - $stamp');
}
