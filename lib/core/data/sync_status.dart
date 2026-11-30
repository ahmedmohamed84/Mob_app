import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';

enum SyncStatus { synced, syncing, offline }

final connectivityOnlineProvider = StreamProvider<bool>((ref) async* {
  final conn = Connectivity();
  bool isOn(List<ConnectivityResult> r) => r.any((e) => e != ConnectivityResult.none);

  yield isOn(await conn.checkConnectivity());
  await for (final results in conn.onConnectivityChanged) {
    yield isOn(results);
  }
});

final syncStatusProvider = Provider<AsyncValue<SyncStatus>>((ref) {
  final online = ref.watch(connectivityOnlineProvider).valueOrNull ?? true;
  final activeReqs = ref.watch(activeRequestsProvider);
  if (!online) return const AsyncValue.data(SyncStatus.offline);
  if (activeReqs > 0) return const AsyncValue.data(SyncStatus.syncing);
  return const AsyncValue.data(SyncStatus.synced);
});
