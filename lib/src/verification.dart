/// The outcome of a token that siteverify evaluated: [Passed] or [Rejected].
/// A token whose verification cannot be evaluated has no `Verification`; the
/// verification completes with a [VerificationUnavailableException] instead.
sealed class Verification {
  const Verification();
}

/// siteverify answered `"success": true`.
final class Passed extends Verification {
  const Passed({this.challengeTs, this.hostname});

  /// The time of the challenge as siteverify sent it, an ISO 8601 timestamp,
  /// if siteverify sent one.
  final String? challengeTs;

  /// The hostname of the site where the challenge was solved, if siteverify
  /// sent one.
  final String? hostname;

  @override
  String toString() => 'Passed(challengeTs: $challengeTs, hostname: $hostname)';
}

/// siteverify answered `"success": false`, or the token was empty.
final class Rejected extends Verification {
  Rejected(Iterable<String> errorCodes)
      : errorCodes = List.unmodifiable(errorCodes);

  /// The error codes of siteverify, such as `timeout-or-duplicate`, possibly
  /// none.
  final List<String> errorCodes;

  @override
  String toString() => 'Rejected(errorCodes: $errorCodes)';
}

/// siteverify could not be evaluated: it was not reached, did not answer in
/// time, answered with an HTTP status other than 200, or with a body that is
/// no JSON object with a boolean `success`. Whether the protected request
/// passes then is the caller's decision. Neither its message nor its cause
/// contains the secret key.
final class VerificationUnavailableException implements Exception {
  VerificationUnavailableException(this.message, [this.cause]);

  /// Why siteverify could not be evaluated.
  final String message;

  /// The error of the connection to siteverify, where one caused it.
  final Object? cause;

  @override
  String toString() {
    if (cause == null) {
      return 'VerificationUnavailableException: $message';
    }

    return 'VerificationUnavailableException: $message ($cause)';
  }
}
