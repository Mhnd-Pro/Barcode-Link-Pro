import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:barcode_link_protocol/scan_protocol.dart';

class PhoneApp extends StatefulWidget {
  const PhoneApp({super.key});

  @override
  State<PhoneApp> createState() => _PhoneAppState();
}

class _PhoneAppState extends State<PhoneApp> {
  static const _phoneAudio = MethodChannel('barcode_link/phone_audio');

  final _hostController = TextEditingController();
  final _portController = TextEditingController(text: '8765');
  final _scannerController = MobileScannerController(
    autoZoom: true,
    formats: const <BarcodeFormat>[
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.codabar,
      BarcodeFormat.dataMatrix,
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.itf2of5,
      BarcodeFormat.itf2of5WithChecksum,
      BarcodeFormat.itf14,
      BarcodeFormat.qrCode,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.pdf417,
      BarcodeFormat.aztec,
      BarcodeFormat.maxiCode,
      BarcodeFormat.microQrCode,
      BarcodeFormat.dataBar,
      BarcodeFormat.dataBarExpanded,
      BarcodeFormat.dataBarLimited,
    ],
  );
  Socket? _socket;
  StreamSubscription<String>? _responseSubscription;
  String _status = 'أدخل عنوان IP للكمبيوتر ثم اتصل.';
  String? _lastBarcode;
  DateTime? _lastScanTime;
  bool _isConnecting = false;
  bool _isConnected = false;

  @override
  void dispose() {
    unawaited(_disconnect());
    unawaited(_scannerController.dispose());
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (InternetAddress.tryParse(host) == null) {
      setState(() => _status = 'أدخل عنوان IP صحيحاً للكمبيوتر.');
      return;
    }
    if (port == null || port < 1 || port > 65535) {
      setState(() => _status = 'أدخل منفذاً صحيحاً بين 1 و65535.');
      return;
    }

    setState(() {
      _isConnecting = true;
      _status = 'جارٍ الاتصال بالكمبيوتر...';
    });
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 5),
      );
      socket.setOption(SocketOption.tcpNoDelay, true);
      _socket = socket;
      _responseSubscription = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _handleResponse,
            onError: (Object error) => _connectionEnded(socket, error),
            onDone: () => _connectionEnded(socket, null),
            cancelOnError: true,
          );
      if (mounted) {
        setState(() {
          _isConnected = true;
          _status = 'متصل بالكمبيوتر. يمكنك بدء المسح.';
        });
      }
    } on SocketException catch (error) {
      if (mounted) {
        setState(() => _status = 'تعذر الاتصال: ${error.message}');
      }
    } on TimeoutException {
      if (mounted) {
        setState(() => _status = 'انتهت مهلة الاتصال. تحقق من IP والمنفذ.');
      }
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  Future<void> _disconnect() async {
    final socket = _socket;
    _socket = null;
    _isConnected = false;
    await _responseSubscription?.cancel();
    _responseSubscription = null;
    socket?.destroy();
    if (mounted) {
      setState(() => _status = 'تم قطع الاتصال.');
    }
  }

  void _connectionEnded(Socket socket, Object? error) {
    if (!identical(_socket, socket)) {
      return;
    }
    _socket = null;
    _isConnected = false;
    if (mounted) {
      setState(() {
        _status = error == null
            ? 'انقطع اتصال الكمبيوتر.'
            : 'حدث خطأ في الاتصال: $error';
      });
    }
  }

  void _handleResponse(String line) {
    final accepted = ScanProtocol.decodeAck(line);
    if (!mounted) {
      return;
    }
    setState(() {
      _status = switch (accepted) {
        true => 'تم إرسال «${_lastBarcode ?? 'الرمز'}» إلى الحقل النشط.',
        false => 'لم يستقبل الكمبيوتر الرمز. حدد حقلاً نشطاً هناك.',
        null => 'وصل رد غير معروف من الكمبيوتر.',
      };
    });
  }

  void _onDetect(BarcodeCapture capture) {
    String? value;
    for (final barcode in capture.barcodes) {
      final text = barcode.rawValue ?? barcode.displayValue;
      if (text != null && text.isNotEmpty) {
        value = text;
        break;
      }
    }
    if (value == null || value.length > ScanProtocol.maxBarcodeLength) {
      return;
    }

    final now = DateTime.now();
    if (value == _lastBarcode &&
        _lastScanTime != null &&
        now.difference(_lastScanTime!) < const Duration(milliseconds: 1200)) {
      return;
    }
    _lastBarcode = value;
    _lastScanTime = now;
    unawaited(_notifyScanDetected());

    final socket = _socket;
    if (socket == null) {
      setState(() => _status = 'اتصل بالكمبيوتر قبل مسح الباركود.');
      return;
    }

    unawaited(_sendBarcode(socket, value));
  }

  Future<void> _notifyScanDetected() async {
    await Future.wait<void>(<Future<void>>[
      _playScanSound(),
      _playScanVibration(),
    ]);
  }

  Future<void> _playScanSound() async {
    try {
      await _phoneAudio.invokeMethod<void>('playScanSound');
    } on MissingPluginException {
      await _playSystemAlert();
    } on PlatformException catch (error) {
      await _playSystemAlert();
      _reportFeedbackError(
        'تعذر تشغيل نغمة القراءة المخصصة: ${error.message}',
      );
    }
  }

  Future<void> _playSystemAlert() async {
    try {
      await SystemSound.play(SystemSoundType.alert);
    } on MissingPluginException {
      _reportFeedbackError('ميزة صوت القراءة غير متاحة على هذا الجهاز.');
    } on PlatformException catch (error) {
      _reportFeedbackError('تعذر تشغيل صوت القراءة: ${error.message}');
    }
  }

  Future<void> _playScanVibration() async {
    try {
      await HapticFeedback.mediumImpact();
    } on MissingPluginException {
      _reportFeedbackError('ميزة الاهتزاز غير متاحة على هذا الجهاز.');
    } on PlatformException catch (error) {
      _reportFeedbackError('تعذر تشغيل الاهتزاز: ${error.message}');
    }
  }

  void _reportFeedbackError(String message) {
    if (mounted) setState(() => _status = message);
  }

  Future<void> _sendBarcode(Socket socket, String value) async {
    try {
      socket.write('${ScanProtocol.encodeScan(value)}\n');
      await socket.flush();
    } on SocketException catch (error) {
      _connectionEnded(socket, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FA),
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              _buildConnectionForm(context),
              Expanded(child: _buildScanner()),
              _buildStatus(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.qr_code_scanner,
              color: Colors.white,
              size: 27,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Barcode Link',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  'قارئ الباركود عبر الشبكة المحلية',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Colors.blueGrey.shade600),
                ),
              ],
            ),
          ),
          Icon(
            _isConnected ? Icons.wifi : Icons.wifi_off,
            color: _isConnected ? const Color(0xFF16834A) : Colors.blueGrey,
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionForm(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0C17324D),
            blurRadius: 22,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _hostController,
                  readOnly: _isConnected || _isConnecting,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'IP الكمبيوتر',
                    hintText: '192.168.1.10',
                    prefixIcon: const Icon(Icons.computer_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _portController,
                  readOnly: _isConnected || _isConnecting,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'المنفذ',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isConnecting
                  ? null
                  : _isConnected
                  ? _disconnect
                  : _connect,
              icon: Icon(_isConnected ? Icons.link_off : Icons.link),
              label: Text(
                _isConnecting
                    ? 'جارٍ الاتصال...'
                    : _isConnected
                    ? 'قطع الاتصال'
                    : 'اتصال بالكمبيوتر',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF17212B),
        borderRadius: BorderRadius.circular(22),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scanWindow = _scanWindowFor(constraints.biggest);
          return Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: _scannerController,
                scanWindow: scanWindow,
                onDetect: _onDetect,
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'تعذر تشغيل الكاميرا.\n${error.errorCode.name}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _ScannerOverlayPainter(),
                ),
              ),
              Positioned(
                bottom: 18,
                left: 18,
                right: 18,
                child: Text(
                  _isConnected
                      ? 'وجّه الكاميرا نحو الباركود'
                      : 'اتصل بالكمبيوتر لتفعيل الإرسال',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    shadows: <Shadow>[
                      Shadow(color: Colors.black87, blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatus(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _isConnected ? const Color(0xFFEAF7F0) : Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            _isConnected ? Icons.check_circle_outline : Icons.info_outline,
            color: _isConnected ? const Color(0xFF16834A) : Colors.blueGrey,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(_status, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

Rect _scanWindowFor(Size size) {
  final scanWidth = math.min(size.width * 0.74, 440.0);
  final scanHeight = math.min(scanWidth * 0.72, size.height * 0.72);
  return Rect.fromCenter(
    center: size.center(Offset.zero),
    width: scanWidth,
    height: scanHeight,
  );
}

class _ScannerOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scanRect = _scanWindowFor(size);
    final scanRRect = RRect.fromRectAndRadius(
      scanRect,
      const Radius.circular(22),
    );

    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0x99000000),
    );
    canvas.drawRRect(
      scanRRect,
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.fill,
    );
    canvas.restore();

    canvas.drawRRect(
      scanRRect,
      Paint()
        ..color = const Color(0xFF52D6A0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawLine(
      Offset(scanRect.left + 18, scanRect.center.dy),
      Offset(scanRect.right - 18, scanRect.center.dy),
      Paint()
        ..color = const Color(0xFFFF3B30)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) => false;
}
