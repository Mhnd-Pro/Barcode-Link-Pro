import 'package:flutter_test/flutter_test.dart';

import 'package:barcode_link_protocol/scan_protocol.dart';

void main() {
  group('ScanProtocol', () {
    test('round-trips barcode values including Arabic text', () {
      const value = 'ABC-123 / منتج';

      expect(ScanProtocol.decodeScan(ScanProtocol.encodeScan(value)), value);
    });

    test('rejects malformed, empty, and oversized scans', () {
      expect(ScanProtocol.decodeScan('{broken'), isNull);
      expect(ScanProtocol.decodeScan('{"type":"scan","value":""}'), isNull);
      expect(
        ScanProtocol.decodeScan(
          ScanProtocol.encodeScan(
            List<String>.filled(ScanProtocol.maxBarcodeLength + 1, 'x').join(),
          ),
        ),
        isNull,
      );
    });

    test('round-trips acknowledgements and rejects invalid responses', () {
      expect(ScanProtocol.decodeAck(ScanProtocol.encodeAck(true)), isTrue);
      expect(ScanProtocol.decodeAck(ScanProtocol.encodeAck(false)), isFalse);
      expect(ScanProtocol.decodeAck('not json'), isNull);
    });
  });
}
