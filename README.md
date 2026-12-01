# CaptchaFox for Dart

Official [CaptchaFox](https://captchafox.com) integration for Dart. It verifies the answers of the widget with
CaptchaFox.

## Compatibility

| Dart | Library |
|---|---|
| 3.0 and later | 1.x |

Dart 2 is not supported: pub does not resolve the library there. The library uses `dart:io`, so it runs on servers and
in command-line apps, not on the web.

## Installation

```sh
dart pub add captchafox
```

or in `pubspec.yaml`:

```yaml
dependencies:
  captchafox: ^1.0.0
```

The latest version is on [pub.dev](https://pub.dev/packages/captchafox).

## Configuration

### Get your keys

In the [CaptchaFox portal](https://portal.captchafox.com), open your website under **Sites > Site Details** and copy
the **site key** and the **secret key**.

### Set up the library

Create a `CaptchaFoxClient` once with the secret key of your site and reuse it. Keep the secret key in your
configuration or environment, not in source code:

```dart
import 'dart:io';

import 'package:captchafox/captchafox.dart';

final client = CaptchaFoxClient(Platform.environment['CAPTCHAFOX_SECRET']!);
```

### Options

| Option | Default | Meaning |
|---|---|---|
| `timeout` | 5 seconds | How long a verification may take, from connecting to CaptchaFox to the end of its answer: `CaptchaFoxClient(secret, timeout: const Duration(seconds: 3))` |

## Usage

The widget adds the token to the form as the POST parameter `cf-captcha-response`. Verify it on the server before
the form is processed:

```dart
try {
  final verification =
      await client.verify(token, sitekey: siteKey, remoteIp: remoteIp);
  if (verification is! Passed) {
    // Reject the form.
  }
} on VerificationUnavailableException {
  // CaptchaFox gave no usable answer: decide whether the form passes.
}
```

`verify(token)` sends the token alone; `verify(token, sitekey: ..., remoteIp: ...)` also sends the site key the token
was issued for and the visitor's IP address, each only when it is not `null` or empty.

A verification has one of three outcomes:

- `Passed`: CaptchaFox accepted the token. `challengeTs` and `hostname` hold the time of the challenge and the hostname
  of the site, where CaptchaFox sent them.
- `Rejected`: CaptchaFox rejected the token; `errorCodes` holds its error codes, such as `timeout-or-duplicate`,
  possibly none. An empty or missing token is rejected with `missing-input-response` without asking CaptchaFox.
- `VerificationUnavailableException`: CaptchaFox gave no usable answer; see
  [If CaptchaFox is unreachable](#if-captchafox-is-unreachable).

`Passed` and `Rejected` are the only subclasses of the sealed class `Verification`, so a `switch` over a
`Verification` covers both without a default case.

## Operation

### If CaptchaFox is unreachable

When CaptchaFox cannot be reached, does not complete its answer within the timeout, answers with an HTTP status other
than 200, or with a body that is no valid answer, `verify` throws `VerificationUnavailableException`. Your code
decides whether the form passes then: letting it through keeps your forms available during an outage, rejecting it
keeps them protected. Tokens that CaptchaFox rejects are always `Rejected`.

### Log

The library logs nothing. The messages of its exceptions never contain the secret key, and neither does `toString()`
of `CaptchaFoxClient`.

### Visitor IP

The visitor's IP address is sent only when you pass it as `remoteIp`. Behind a reverse proxy or load balancer, pass
the visitor's address that the proxy forwards, not the address of the proxy.

### Privacy

CaptchaFox is operated by Scoria Labs GmbH, Germany. How CaptchaFox processes data and how to get a data processing
agreement is described in the [CaptchaFox Privacy Center](https://captchafox.com/privacy). A suggested paragraph for
your privacy policy is on the [GDPR page](https://captchafox.com/privacy/gdpr).

## License

Apache-2.0. See [LICENSE](LICENSE).
