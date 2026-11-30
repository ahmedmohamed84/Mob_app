import 'package:flutter_test/flutter_test.dart';
import 'package:aerqon_erp/core/config/server_config.dart';
import 'package:aerqon_erp/features/intelligence/domain/optimizer.dart';

void main() {
  test('ServerConfigNotifier.normalizeUrl strips admin/api suffixes and normalizes scheme', () {
    expect(
      ServerConfigNotifier.normalizeUrl('erp.company.com/admin/login/'),
      'https://erp.company.com',
    );
    expect(
      ServerConfigNotifier.normalizeUrl('http://192.168.1.50/bestchoice/public/api/v1'),
      'http://192.168.1.50/bestchoice/public',
    );
  });

  test('Simplex LP solver finds optimal solution', () {
    final res = simplexMax([40, 30], [
      [1, 1],
      [2, 1],
    ], [
      12,
      16,
    ]);
    expect(res.status, LpStatus.optimal);
    expect(res.objective, closeTo(400, 1e-6));
  });
}
