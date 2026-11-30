import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:barcode_link_protocol/scan_protocol.dart';

class DesktopBridgeServer {
  DesktopBridgeServer({
    required this.onBarcode,
    required this.onServerError,
    required this.onClientError,
    this.onClientConnected,
  });

  final FutureOr<bool> Function(String value) onBarcode;
  final void Function(Object error) onServerError;
  final void Function(Object error) onClientError;
  final FutureOr<void> Function()? onClientConnected;
  final Set<Socket> _clients = <Socket>{};
  ServerSocket? _server;
  StreamSubscription<Socket>? _serverSubscription;

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  Future<void> start(int port) async {
    if (isRunning) {
      throw StateError('The bridge server is already running.');
    }

    final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server = server;
    _serverSubscription = server.listen(
      _handleClient,
      onError: (Object error) {
        _server = null;
        onServerError(error);
      },
    );
  }

  void _handleClient(Socket client) {
    _clients.add(client);
    unawaited(_consumeClient(client));
  }

  Future<void> _consumeClient(Socket client) async {
    final lines = StreamIterator<String>(
      client
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter()),
    );
    try {
      client.setOption(SocketOption.tcpNoDelay, true);
      await onClientConnected?.call();
      while (await lines.moveNext()) {
        final barcode = ScanProtocol.decodeScan(lines.current);
        final accepted = barcode != null && await onBarcode(barcode);
        client.write('${ScanProtocol.encodeAck(accepted)}\n');
      }
    } on SocketException catch (error) {
      onClientError(error);
    } on FormatException catch (error) {
      onClientError(error);
    } finally {
      await lines.cancel();
      _clients.remove(client);
      client.destroy();
    }
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await _serverSubscription?.cancel();
    _serverSubscription = null;
    await server?.close();

    for (final client in _clients.toList()) {
      client.destroy();
    }
    _clients.clear();
  }
}
