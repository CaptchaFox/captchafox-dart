// Uses the library as an integrator does, by its public names only: a name
// that goes or changes fails here.
import 'package:captchafox/captchafox.dart';
import 'package:test/test.dart';

const secret = 'ok_11111111000000001111111100000000';
const sitekey = 'sk_11111111000000001111111100000000';

// Without a default case, a third outcome fails to compile here.
String describe(Verification verification) {
  switch (verification) {
    case Passed(:final challengeTs, :final hostname):
      return 'passed: ${challengeTs ?? ''} ${hostname ?? ''}';
    case Rejected(:final errorCodes):
      return 'rejected: ${errorCodes.join(',')}';
  }
}

// An integrator's stand-in for the client in their own tests.
class FakeClient implements CaptchaFoxClient {
  @override
  Future<Verification> verify(
    String? token, {
    String? sitekey,
    String? remoteIp,
  }) async =>
      const Passed();
}

void main() {
  // An empty token is rejected without a request, so no network is needed.
  test('every public member is reachable', () async {
    final client = CaptchaFoxClient(secret);
    final withTimeout =
        CaptchaFoxClient(secret, timeout: const Duration(seconds: 3));
    const rejected = 'rejected: missing-input-response';

    expect(describe(await client.verify('')), rejected);
    expect(describe(await client.verify(null)), rejected);
    final verification = await withTimeout.verify(
      '',
      sitekey: sitekey,
      remoteIp: '203.0.113.7',
    );
    expect(describe(verification), rejected);
  });

  test('outcomes can be built for tests of the integrator', () {
    const passed = Passed(
      challengeTs: '2026-10-20T10:00:00Z',
      hostname: 'example.com',
    );
    final rejected = Rejected(['timeout-or-duplicate']);

    expect(describe(passed), 'passed: 2026-10-20T10:00:00Z example.com');
    expect(describe(const Passed()), 'passed:  ');
    expect(describe(rejected), 'rejected: timeout-or-duplicate');
    expect(() => rejected.errorCodes.add('x'), throwsUnsupportedError);
  });

  test('the client can be implemented for tests of the integrator', () async {
    final CaptchaFoxClient client = FakeClient();

    expect(await client.verify('token'), isA<Passed>());
  });

  test('an unavailable verification is an exception with a message', () {
    final unavailable = VerificationUnavailableException('no answer');

    expect(unavailable, isA<Exception>());
    expect(unavailable.message, 'no answer');
    expect(unavailable.cause, isNull);
    expect('$unavailable', contains('no answer'));
  });
}
