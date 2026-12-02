import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'verification.dart';

/// The endpoint of siteverify.
final Uri siteverify = Uri.parse('https://api.captchafox.com/siteverify');

/// Verifies tokens of the CaptchaFox widget with siteverify, with the secret
/// key of a site. Create it once and reuse it.
class CaptchaFoxClient {
  /// Gives a verification [timeout], 5 seconds by default, from connecting to
  /// siteverify to the end of its answer.
  CaptchaFoxClient(
    String secret, {
    Duration timeout = const Duration(seconds: 5),
  }) : this._(secret, timeout, siteverify);

  CaptchaFoxClient._(this._secret, this._timeout, this._endpoint) {
    if (_secret.isEmpty) {
      throw ArgumentError('the secret key is empty');
    }

    if (_timeout <= Duration.zero) {
      throw ArgumentError('the timeout is not positive');
    }
  }

  final String _secret;
  final Duration _timeout;
  final Uri _endpoint;

  /// Verifies a token that the widget handed to the visitor's form, issued
  /// for [sitekey] to a visitor at [remoteIp]; each of the two is sent only
  /// when it is not null or empty.
  ///
  /// Completes with [Passed] or [Rejected]; a null or empty token is rejected
  /// with `missing-input-response` without a request. Completes with a
  /// [VerificationUnavailableException] if siteverify cannot be evaluated.
  Future<Verification> verify(
    String? token, {
    String? sitekey,
    String? remoteIp,
  }) async {
    if (token == null || token.isEmpty) {
      return Rejected(const ['missing-input-response']);
    }

    final form = _form({
      'secret': _secret,
      'response': token,
      'sitekey': sitekey,
      'remoteIp': remoteIp,
    });
    final body = await _post(utf8.encode(form));
    return evaluate(body);
  }

  Future<List<int>> _post(List<int> form) async {
    // A client of its own, closed by force at the end, so that a timeout
    // aborts the request and no idle connection is kept.
    final http = HttpClient()
      ..connectionTimeout = _timeout
      ..userAgent = 'captchafox-dart';
    try {
      return await _exchange(http, form).timeout(_timeout);
    } on VerificationUnavailableException {
      rethrow;
    } on TimeoutException {
      throw VerificationUnavailableException(
        'siteverify did not answer within ${_timeout.inMilliseconds} ms',
      );
    } on Exception catch (e) {
      throw VerificationUnavailableException(
        'siteverify could not be reached',
        e,
      );
    } finally {
      http.close(force: true);
    }
  }

  // One deadline covers the whole exchange: connecting, sending, the status,
  // the headers and the body.
  Future<List<int>> _exchange(HttpClient http, List<int> form) async {
    final request = await http.postUrl(_endpoint);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/x-www-form-urlencoded',
    );
    request.contentLength = form.length;
    request.add(form);

    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw VerificationUnavailableException(
        'siteverify answered with HTTP status ${response.statusCode}',
      );
    }

    return response.fold<List<int>>(
      <int>[],
      (body, chunk) => body..addAll(chunk),
    );
  }
}

/// A client that sends to [endpoint], such as a local siteverify.
CaptchaFoxClient clientAt(String secret, Duration timeout, Uri endpoint) {
  return CaptchaFoxClient._(secret, timeout, endpoint);
}

/// The timeout of [client].
Duration timeoutOf(CaptchaFoxClient client) => client._timeout;

/// The outcome that the body of siteverify's answer holds.
Verification evaluate(List<int> body) {
  final answer = _read(body);
  switch (answer['success']) {
    case true:
      return Passed(
        challengeTs: _string(answer['challenge_ts']),
        hostname: _string(answer['hostname']),
      );
    case false:
      return Rejected(_strings(answer['error-codes']));
    default:
      throw VerificationUnavailableException(
        'siteverify answered without a boolean success',
      );
  }
}

Map<String, Object?> _read(List<int> body) {
  final String text;
  final Object? answer;
  try {
    text = utf8.decode(body);
    answer = jsonDecode(text);
  } on FormatException {
    throw VerificationUnavailableException(
      'siteverify answered with a body that is no JSON',
    );
  }

  if (answer is! Map<String, Object?>) {
    throw VerificationUnavailableException(
      'siteverify answered with JSON that is no object',
    );
  }

  if (_repeatsAName(text)) {
    throw VerificationUnavailableException(
      'siteverify answered with JSON that repeats a member',
    );
  }

  return answer;
}

// jsonDecode keeps the last of a repeated name, but a repeated name, such as
// "success" twice, has no defined meaning. [json] is an object that jsonDecode
// read, so its strings and brackets are well formed.
bool _repeatsAName(String json) {
  final names = <String>{};
  var depth = 0;
  var index = 0;
  while (index < json.length) {
    switch (json[index]) {
      case '"':
        final end = _endOfString(json, index);
        if (depth == 1 && _isName(json, end)) {
          final name = jsonDecode(json.substring(index, end)) as String;
          if (!names.add(name)) {
            return true;
          }
        }
        index = end;
      case '{' || '[':
        depth++;
        index++;
      case '}' || ']':
        depth--;
        index++;
      default:
        index++;
    }
  }
  return false;
}

int _endOfString(String json, int start) {
  var index = start + 1;
  while (json[index] != '"') {
    index += json[index] == '\\' ? 2 : 1;
  }
  return index + 1;
}

bool _isName(String json, int end) {
  var index = end;
  while (' \t\n\r'.contains(json[index])) {
    index++;
  }
  return json[index] == ':';
}

// application/x-www-form-urlencoded as browsers send it; a field that is null
// or empty is left out.
String _form(Map<String, String?> fields) {
  final pairs = <String>[];
  for (final field in fields.entries) {
    final value = field.value;
    if (value != null && value.isNotEmpty) {
      pairs.add('${field.key}=${Uri.encodeQueryComponent(value)}');
    }
  }
  return pairs.join('&');
}

String? _string(Object? value) => value is String ? value : null;

// A rejection stays a rejection when its error codes are malformed; only the
// entries that are strings are kept.
List<String> _strings(Object? value) {
  if (value is! List) {
    return const [];
  }

  return value.whereType<String>().toList();
}
