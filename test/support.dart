import 'package:captchafox/captchafox.dart';
import 'package:test/test.dart';

/// Expects the verification to fail with a [VerificationUnavailableException]
/// whose message, cause and stack trace, as logs and error trackers show them,
/// do not contain [secret].
Future<void> expectUnavailable(
  Future<Verification> verification,
  String secret,
) async {
  try {
    await verification;
  } on VerificationUnavailableException catch (error, stackTrace) {
    final texts = ['$error', error.message, '${error.cause}', '$stackTrace'];
    for (final text in texts) {
      expect(text, isNot(contains(secret)));
    }
    return;
  }
  fail('the verification did not fail');
}
