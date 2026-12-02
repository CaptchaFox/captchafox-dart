/// Verifies tokens of the CaptchaFox widget with siteverify, with the secret
/// key of a site.
library;

export 'src/client.dart' show CaptchaFoxClient;
export 'src/verification.dart'
    show Passed, Rejected, Verification, VerificationUnavailableException;
