import 'dart:convert';

class ScanProtocol {
  static const int maxBarcodeLength = 4096;

  static String encodeScan(String value) =>
      jsonEncode(<String, Object>{'type': 'scan', 'value': value});

  static String? decodeScan(String line) {
    Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }

    if (decoded is! Map<String, dynamic> ||
        decoded['type'] != 'scan' ||
        decoded['value'] is! String) {
      return null;
    }

    final value = decoded['value'] as String;
    if (value.isEmpty || value.length > maxBarcodeLength) {
      return null;
    }
    return value;
  }

  static String encodeAck(bool accepted) =>
      jsonEncode(<String, bool>{'ok': accepted});

  static bool? decodeAck(String line) {
    Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }

    if (decoded is! Map<String, dynamic> || decoded['ok'] is! bool) {
      return null;
    }
    return decoded['ok'] as bool;
  }
}
