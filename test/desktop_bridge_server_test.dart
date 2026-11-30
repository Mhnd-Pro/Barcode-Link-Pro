import 'dart:convert';
import 'dart:io';

import 'package:desktop_app/desktop_bridge_server.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:barcode_link_protocol/scan_protocol.dart';

void main() {
  test('receives a barcode and acknowledges it', () async {
    String? received;
    var phoneConnected = false;
    final server = DesktopBridgeServer(
      onBarcode: (value) {
        expect(phoneConnected, isTrue);
        received = value;
        return true;
      },
      onServerError: (error) => fail('Unexpected server error: $error'),
      onClientError: (error) => fail('Unexpected client error: $error'),
      onClientConnected: () async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        phoneConnected = true;
      },
    );
    Socket? client;

    try {
      await server.start(0);
      client = await Socket.connect(InternetAddress.loopbackIPv4, server.port!);
      client.write('${ScanProtocol.encodeScan('ITEM-042')}\n');
      await client.flush();

      final response = await client
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 2));

      expect(received, 'ITEM-042');
      expect(ScanProtocol.decodeAck(response), isTrue);
    } finally {
      client?.destroy();
      await server.stop();
    }
  });
}
