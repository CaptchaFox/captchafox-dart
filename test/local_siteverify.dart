import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A request that the local siteverify received.
class Received {
  Received(this.method, this.path, this.contentType, this.form);

  final String method;
  final String path;
  final String? contentType;
  final Map<String, String> form;
}

typedef _Answer = Future<void> Function(Socket socket, LocalSiteverify server);

/// A siteverify on the loopback interface that records every request it
/// receives and answers it with the bytes of its mode.
class LocalSiteverify {
  LocalSiteverify._(this._server);

  final HttpServer _server;
  final _closed = Completer<void>();
  final _broken = Completer<void>();
  final _sockets = <Socket>[];

  /// The requests in the order they arrived.
  final requests = <Received>[];

  Uri get endpoint {
    return Uri(
      scheme: 'http',
      host: _server.address.address,
      port: _server.port,
      path: '/siteverify',
    );
  }

  /// Completes when the client closed a connection that a trickling server
  /// keeps open.
  Future<void> get broken => _broken.future;

  static Future<LocalSiteverify> answering(int status, String body) {
    return _start((socket, server) async {
      final bytes = utf8.encode(body);
      socket.add(_head(status, 'Content-Length: ${bytes.length}'));
      socket.add(bytes);
      await socket.close();
    });
  }

  /// Sends [answer] as it is, such as an answer that is no valid HTTP.
  static Future<LocalSiteverify> raw(String answer) {
    return _start((socket, server) async {
      socket.add(utf8.encode(answer));
      await socket.close();
    });
  }

  /// Receives requests and never answers them while it runs.
  static Future<LocalSiteverify> silent() {
    return _start((socket, server) => server._closed.future);
  }

  /// Sends the status, the headers and the start of a body, then nothing more
  /// while it runs.
  static Future<LocalSiteverify> stalling(int status, String start) {
    return _start((socket, server) {
      socket.add(_head(status, 'Transfer-Encoding: chunked'));
      socket.add(_chunk(start));
      return server._closed.future;
    });
  }

  /// Sends the status, the headers and the start of a body, then a space
  /// every 100 ms until the client goes.
  static Future<LocalSiteverify> trickling(int status, String start) {
    return _start((socket, server) async {
      socket.add(_head(status, 'Transfer-Encoding: chunked'));
      socket.add(_chunk(start));
      socket.listen(
        (_) {},
        onError: (Object _) => server._markBroken(),
        onDone: server._markBroken,
      );
      while (!server._closed.isCompleted && !server._broken.isCompleted) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        socket.add(_chunk(' '));
      }
    });
  }

  static Future<LocalSiteverify> _start(_Answer answer) async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final server = LocalSiteverify._(http);
    server._server.listen((request) => server._receive(request, answer));
    return server;
  }

  Future<void> _receive(HttpRequest request, _Answer answer) async {
    try {
      final body = await utf8.decoder.bind(request).join();
      final received = Received(
        request.method,
        request.uri.path,
        request.headers.value(HttpHeaders.contentTypeHeader),
        _form(body),
      );
      requests.add(received);

      final socket = await request.response.detachSocket(writeHeaders: false);
      _sockets.add(socket);
      socket.done.then<void>((_) {}, onError: (Object _) {});
      await answer(socket, this);
    } on Object {
      // The client may close the connection at any time; the test checks what
      // arrived and what the client did.
    }
  }

  void _markBroken() {
    if (!_broken.isCompleted) {
      _broken.complete();
    }
  }

  Future<void> close() async {
    if (!_closed.isCompleted) {
      _closed.complete();
    }
    for (final socket in _sockets) {
      socket.destroy();
    }
    await _server.close(force: true);
  }
}

/// An endpoint at a port of the loopback interface where nothing listens.
Future<Uri> refusingEndpoint() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return Uri(
    scheme: 'http',
    host: InternetAddress.loopbackIPv4.address,
    port: port,
    path: '/siteverify',
  );
}

List<int> _head(int status, String framing) {
  return utf8.encode(
    'HTTP/1.1 $status Status\r\n'
    'Content-Type: application/json\r\n'
    '$framing\r\n'
    'Connection: close\r\n'
    '\r\n',
  );
}

List<int> _chunk(String text) {
  final bytes = utf8.encode(text);
  final size = utf8.encode('${bytes.length.toRadixString(16)}\r\n');
  return [...size, ...bytes, ...utf8.encode('\r\n')];
}

Map<String, String> _form(String body) {
  final form = <String, String>{};
  if (body.isEmpty) {
    return form;
  }

  for (final pair in body.split('&')) {
    final separator = pair.indexOf('=');
    final name = Uri.decodeQueryComponent(pair.substring(0, separator));
    final value = Uri.decodeQueryComponent(pair.substring(separator + 1));
    if (form.containsKey(name)) {
      throw StateError('the field $name was sent twice');
    }
    form[name] = value;
  }
  return form;
}
