import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';

/// Represents the server's licensed features returned in `user.enabled_features` from `/api/v1/auth/login` & `/api/v1/auth/me`.
class License {
  const License({required this.features, required this.active});

  final Set<String> features;
  final bool active;

  /// Checks whether a feature slug (or `null` for core modules) is enabled in the plant's ERP license.
  bool has(String? feature) {
    if (!active) return false;
    if (feature == null || feature.isEmpty) return true;
    return features.contains(feature);
  }
}

final licenseProvider = Provider<License>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const License(features: {}, active: true);
  }
  return License(
    features: user.enabledFeatures,
    active: true,
  );
});
