// Runs every case of the siteverify specification against a local siteverify.
import 'dart:convert';
import 'dart:io';

import 'package:captchafox/captchafox.dart';
import 'package:captchafox/src/client.dart';
import 'package:test/test.dart';

import 'local_siteverify.dart';
import 'support.dart';

const defaultTimeout = Duration(seconds: 5);
// Short, so that the cases of a siteverify that stops answering end quickly.
const silenceTimeout = Duration(seconds: 1);

void main() {
  final file = File('test/__fixtures__/siteverify-cases.json');
  final specification =
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final cases = specification['cases']! as List<Object?>;

  test('the endpoint is the one of the specification', () {
    expect(siteverify, Uri.parse(specification['endpoint']! as String));
  });

  for (final entry in cases.cast<Map<String, Object?>>()) {
    test(
      entry['name']! as String,
      () => run(entry),
      timeout: const Timeout(Duration(seconds: 10)),
    );
  }
}

Future<void> run(Map<String, Object?> entry) async {
  final input = entry['input']! as Map<String, Object?>;
  final answer = entry['answer'] as Map<String, Object?>?;
  final secret = input['secret']! as String;

  LocalSiteverify? server;
  final Uri endpoint;
  var timeout = defaultTimeout;
  if (answer == null) {
    server = await LocalSiteverify.answering(500, '');
    endpoint = server.endpoint;
  } else if (!answer.containsKey('error')) {
    server = await LocalSiteverify.answering(
      answer['status']! as int,
      answer['body']! as String,
    );
    endpoint = server.endpoint;
  } else {
    switch (answer['error']) {
      case 'timeout':
        server = await LocalSiteverify.silent();
        endpoint = server.endpoint;
        timeout = silenceTimeout;
      case 'stall':
        server = await LocalSiteverify.stalling(
          answer['status']! as int,
          answer['body']! as String,
        );
        endpoint = server.endpoint;
        timeout = silenceTimeout;
      case 'connection':
        endpoint = await refusingEndpoint();
      default:
        throw ArgumentError('unknown answer error ${answer['error']}');
    }
  }

  try {
    final client = clientAt(secret, timeout, endpoint);
    Future<Verification> call() {
      return client.verify(
        input['response'] as String?,
        sitekey: input['sitekey'] as String?,
        remoteIp: input['remoteIp'] as String?,
      );
    }

    await expectOutcome(entry['expect']! as Map<String, Object?>, secret, call);
    expectRequest(entry['request'] as Map<String, Object?>?, server);
  } finally {
    await server?.close();
  }
}

Future<void> expectOutcome(
  Map<String, Object?> expected,
  String secret,
  Future<Verification> Function() call,
) async {
  switch (expected['outcome']) {
    case 'passed':
      final passed = await call();
      expect(passed, isA<Passed>());
      expect((passed as Passed).challengeTs, expected['challengeTs']);
      expect(passed.hostname, expected['hostname']);
    case 'rejected':
      final rejected = await call();
      expect(rejected, isA<Rejected>());
      expect((rejected as Rejected).errorCodes, expected['errorCodes']);
    case 'unavailable':
      await expectUnavailable(call(), secret);
    default:
      fail('unknown outcome ${expected['outcome']}');
  }
}

void expectRequest(Map<String, Object?>? request, LocalSiteverify? server) {
  if (request == null) {
    if (server != null) {
      expect(server.requests, isEmpty, reason: 'no request arrives');
    }
    return;
  }

  final requests = server!.requests;
  expect(requests, hasLength(1), reason: 'one request arrives');
  expect(requests.single.method, 'POST');
  expect(requests.single.path, '/siteverify');
  expect(requests.single.contentType, 'application/x-www-form-urlencoded');
  expect(requests.single.form, request);
}
