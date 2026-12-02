// What the specification's cases leave out.
import 'dart:convert';
import 'dart:io';

import 'package:captchafox/captchafox.dart';
import 'package:captchafox/src/client.dart';
import 'package:test/test.dart';

import 'local_siteverify.dart';
import 'support.dart';

const secret = 'ok_11111111000000001111111100000000';
const timeout = Duration(seconds: 2);

Verification evaluated(String body) => evaluate(utf8.encode(body));

void main() {
  test('fields arrive unchanged whatever their characters', () async {
    final server = await LocalSiteverify.answering(200, '{"success":true}');
    addTearDown(server.close);
    const specialSecret = 'ok_a+b&c=d %ä';
    const token = 't+&=/?#% ä€';

    final client = clientAt(specialSecret, timeout, server.endpoint);
    await client.verify(token, sitekey: 'sk_1', remoteIp: '2001:db8::1');

    expect(server.requests.single.form, {
      'secret': specialSecret,
      'response': token,
      'sitekey': 'sk_1',
      'remoteIp': '2001:db8::1',
    });
  });

  test('a null token is rejected without a request', () async {
    final server = await LocalSiteverify.answering(200, '{"success":true}');
    addTearDown(server.close);

    final client = clientAt(secret, timeout, server.endpoint);
    final verification = await client.verify(null);

    expect(verification, isA<Rejected>());
    expect((verification as Rejected).errorCodes, ['missing-input-response']);
    expect(server.requests, isEmpty);
  });

  test('a repeated success cannot be evaluated', () {
    const bodies = [
      '{"success":false,"success":true}',
      '{"success":true,"success":true}',
      r'{"success":false,"succ\u0065ss":true}',
    ];
    for (final body in bodies) {
      expect(
        () => evaluated(body),
        throwsA(isA<VerificationUnavailableException>()),
        reason: body,
      );
    }
  });

  test('names repeated in nested values or as values are no repeats', () {
    final verification = evaluated(
      '{"hostname":"success","success":true,'
      '"x":{"success":false},"y":["success",{"success":1}]}',
    );

    expect(verification, isA<Passed>());
    expect((verification as Passed).hostname, 'success');
  });

  test('content after the object cannot be evaluated', () {
    const bodies = ['{"success":true} x', '{"success":true}{}'];
    for (final body in bodies) {
      expect(
        () => evaluated(body),
        throwsA(isA<VerificationUnavailableException>()),
        reason: body,
      );
    }
  });

  test('a body that is no UTF-8 cannot be evaluated', () {
    final body = latin1.encode('{"success":true,"hostname":"ä"}');

    expect(
      () => evaluate(body),
      throwsA(isA<VerificationUnavailableException>()),
    );
  });

  test('a deeply nested body is evaluated or cannot be evaluated', () {
    final body = '{"success":true,"x":${'[' * 100000}${']' * 100000}}';

    Object outcome;
    try {
      outcome = evaluated(body);
    } on VerificationUnavailableException catch (e) {
      outcome = e;
    }
    expect(
      outcome,
      anyOf(isA<Passed>(), isA<VerificationUnavailableException>()),
    );
  });

  test('the default timeout is five seconds', () {
    expect(timeoutOf(CaptchaFoxClient(secret)), const Duration(seconds: 5));
  });

  test('the timeout ends an endless answer and its connection', () async {
    final server = await LocalSiteverify.trickling(200, '{"success":true');
    addTearDown(server.close);
    final short = clientAt(secret, const Duration(seconds: 1), server.endpoint);
    final stopwatch = Stopwatch()..start();

    await expectUnavailable(short.verify('token'), secret);
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));

    // The server notices the closed connection when it reads its end.
    await server.broken.timeout(const Duration(seconds: 5));
  });

  test('a redirect is not followed', () async {
    final target = await LocalSiteverify.answering(200, '{"success":true}');
    addTearDown(target.close);
    // HttpClient follows a POST on 303 by default.
    for (final status in [301, 302, 303, 307, 308]) {
      final server = await LocalSiteverify.raw(
        'HTTP/1.1 $status Redirect\r\n'
        'Location: ${target.endpoint}\r\n'
        'Content-Length: 0\r\n'
        '\r\n',
      );
      addTearDown(server.close);

      final client = clientAt(secret, timeout, server.endpoint);
      await expectUnavailable(client.verify('token'), secret);
    }
    expect(target.requests, isEmpty);
  });

  test('a success with a status other than 200 cannot be evaluated', () async {
    for (final status in [201, 204, 302]) {
      const body = '{"success":true}';
      final server = await LocalSiteverify.answering(status, body);
      addTearDown(server.close);

      final client = clientAt(secret, timeout, server.endpoint);
      await expectUnavailable(client.verify('token'), secret);
    }
  });

  test('an answer that is no valid HTTP cannot be evaluated', () async {
    const noHttp = 'garbage\r\n\r\n';
    const tooShort =
        'HTTP/1.1 200 OK\r\nContent-Length: 40\r\n\r\n{"success":true}';
    const badChunk = 'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n'
        'zz\r\n{"success":true}\r\n0\r\n\r\n';
    for (final answer in [noHttp, tooShort, badChunk]) {
      final server = await LocalSiteverify.raw(answer);
      addTearDown(server.close);

      final client = clientAt(secret, timeout, server.endpoint);
      await expectUnavailable(client.verify('token'), secret);
    }
  });

  test('a chunked success passes', () async {
    final server = await LocalSiteverify.raw(
      'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n'
      'a\r\n{"success"\r\n6\r\n:true}\r\n0\r\n\r\n',
    );
    addTearDown(server.close);

    final client = clientAt(secret, timeout, server.endpoint);
    expect(await client.verify('token'), isA<Passed>());
  });

  test('the secret key is not in toString', () {
    expect('${CaptchaFoxClient(secret)}', isNot(contains(secret)));
  });

  test('an empty secret key or no positive timeout is refused', () {
    expect(() => CaptchaFoxClient(''), throwsArgumentError);
    expect(
      () => CaptchaFoxClient(secret, timeout: Duration.zero),
      throwsArgumentError,
    );
    expect(
      () => CaptchaFoxClient(secret, timeout: const Duration(seconds: -1)),
      throwsArgumentError,
    );
  });

  test('the library needs only the Dart SDK', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    expect(pubspec, isNot(contains('dependencies:')));

    final sources = Directory('lib').listSync(recursive: true);
    for (final source in sources.whereType<File>()) {
      for (final line in source.readAsLinesSync()) {
        if (line.startsWith('import ') || line.startsWith('export ')) {
          expect(line, isNot(contains('package:')), reason: source.path);
        }
      }
    }
  });
}
