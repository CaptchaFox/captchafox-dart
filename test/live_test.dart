// Verifies the public test keys against CaptchaFox's siteverify; needs the
// network. Its tag keeps it out of the suite.
@Tags(['live'])
library;

import 'package:captchafox/captchafox.dart';
import 'package:test/test.dart';

const passingSecret = 'ok_11111111000000001111111100000000';
const failingSecret = 'ok_FFFFFFFF00000000FFFFFFFF00000000';
const sitekey = 'sk_11111111000000001111111100000000';
const token = '11111111000000001111111100000000';

void main() {
  test('the test key passes', () async {
    final verification = await CaptchaFoxClient(passingSecret).verify(token);

    expect(verification, isA<Passed>());
  });

  test('the test key passes with sitekey and remoteIp', () async {
    final verification = await CaptchaFoxClient(passingSecret).verify(
      token,
      sitekey: sitekey,
      remoteIp: '203.0.113.7',
    );

    expect(verification, isA<Passed>());
  });

  test('the failing test key is rejected', () async {
    final verification = await CaptchaFoxClient(failingSecret).verify(token);

    expect(verification, isA<Rejected>());
    expect((verification as Rejected).errorCodes, ['timeout-or-duplicate']);
  });
}
