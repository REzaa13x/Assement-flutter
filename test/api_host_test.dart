import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/services/api_service.dart';

void main() {
  test('API DonGiv memakai HTTPS produksi secara bawaan', () {
    const base = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://dongiv.kolab.top/api',
    );
    for (final route in [
      'v1/login',
      'v1/register',
      'v1/me',
      'v1/logout',
      'v1/campaigns'
    ]) {
      expect(ApiService.endpointUri(route), Uri.parse('$base/$route'));
    }
  });
}
