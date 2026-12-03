import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:barcode_link_protocol/app_info.dart';
import 'package:barcode_link_protocol/app_update.dart';
import 'package:barcode_link_protocol/scan_protocol.dart';

class PhoneApp extends StatefulWidget {
  const PhoneApp({super.key});

  @override
  State<PhoneApp> createState() => _PhoneAppState();
}

class _PhoneAppState extends State<PhoneApp> {
  static const _phoneAudio = MethodChannel('barcode_link/phone_audio');
  static const _phonePreferences = MethodChannel(
    'barcode_link/phone_preferences',
  );
  static const _barcodeFormatLabels = <BarcodeFormat, String>{
    BarcodeFormat.qrCode: 'QR Code',
    BarcodeFormat.code128: 'Code 128',
    BarcodeFormat.code39: 'Code 39',
    BarcodeFormat.code93: 'Code 93',
    BarcodeFormat.codabar: 'Codabar',
    BarcodeFormat.dataMatrix: 'Data Matrix',
    BarcodeFormat.ean13: 'EAN-13',
    BarcodeFormat.ean8: 'EAN-8',
    BarcodeFormat.itf2of5: 'ITF-2-of-5',
    BarcodeFormat.itf2of5WithChecksum: 'ITF-2-of-5 (checksum)',
    BarcodeFormat.itf14: 'ITF-14',
    BarcodeFormat.upcA: 'UPC-A',
    BarcodeFormat.upcE: 'UPC-E',
    BarcodeFormat.pdf417: 'PDF417',
    BarcodeFormat.aztec: 'Aztec',
    BarcodeFormat.maxiCode: 'MaxiCode',
    BarcodeFormat.microQrCode: 'Micro QR Code',
    BarcodeFormat.dataBar: 'DataBar',
    BarcodeFormat.dataBarExpanded: 'DataBar Expanded',
    BarcodeFormat.dataBarLimited: 'DataBar Limited',
  };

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
  String? _lastBarcodeType;
  DateTime? _lastScanTime;
  bool _isConnecting = false;
  bool _isConnected = false;
  late final Future<void> _savedIpLoad;

  @override
  void initState() {
    super.initState();
    _savedIpLoad = _restoreLastUsedIp();
  }

  @override
  void dispose() {
    unawaited(_disconnect());
    unawaited(_scannerController.dispose());
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_isConnecting) return;
    setState(() => _isConnecting = true);
    try {
      await _savedIpLoad;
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

      setState(() => _status = 'جارٍ الاتصال بالكمبيوتر...');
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
      final saveError = await _saveLastUsedIp(host);
      if (mounted) {
        setState(() {
          _isConnected = true;
          _status = saveError == null
              ? 'متصل بالكمبيوتر. يمكنك بدء المسح.'
              : 'متصل بالكمبيوتر، لكن $saveError';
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

  Future<void> _restoreLastUsedIp() async {
    try {
      final savedIp = await _phonePreferences.invokeMethod<String>(
        'getLastUsedIp',
      );
      if (mounted && _hostController.text.isEmpty && savedIp != null) {
        _hostController.text = savedIp;
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'تعذر استعادة IP المحفوظ: ${error.message}');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _status = 'ميزة استعادة IP المحفوظ غير متاحة.');
      }
    }
  }

  Future<String?> _saveLastUsedIp(String host) async {
    try {
      final saved = await _phonePreferences.invokeMethod<bool>(
        'setLastUsedIp',
        <String, String>{'ip': host},
      );
      return saved == true ? null : 'تعذر حفظ عنوان IP للاستخدام القادم.';
    } on PlatformException catch (error) {
      return 'تعذر حفظ عنوان IP للاستخدام القادم: ${error.message}';
    } on MissingPluginException {
      return 'ميزة حفظ عنوان IP للاستخدام القادم غير متاحة.';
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
        true =>
          'تم إرسال «${_lastBarcode ?? 'الرمز'}» من نوع '
              '«${_lastBarcodeType ?? 'باركود'}» إلى الحقل النشط.',
        false => 'لم يستقبل الكمبيوتر الرمز. حدد حقلاً نشطاً هناك.',
        null => 'وصل رد غير معروف من الكمبيوتر.',
      };
    });
  }

  void _onDetect(BarcodeCapture capture) {
    Barcode? detectedBarcode;
    for (final barcode in capture.barcodes) {
      final text = barcode.rawValue ?? barcode.displayValue;
      if (text != null && text.isNotEmpty) {
        detectedBarcode = barcode;
        break;
      }
    }
    if (detectedBarcode == null) {
      return;
    }

    final value = detectedBarcode.rawValue ?? detectedBarcode.displayValue!;
    if (value.length > ScanProtocol.maxBarcodeLength) {
      return;
    }

    final now = DateTime.now();
    if (value == _lastBarcode &&
        _lastScanTime != null &&
        now.difference(_lastScanTime!) < const Duration(milliseconds: 1200)) {
      return;
    }
    _lastBarcode = value;
    _lastBarcodeType =
        _barcodeFormatLabels[detectedBarcode.format] ??
        detectedBarcode.format.name;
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
      _reportFeedbackError('تعذر تشغيل نغمة القراءة المخصصة: ${error.message}');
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
        backgroundColor: const Color(0xFFEAF1F8),
        body: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFE8F5FC),
                      Color(0xFFF7F8FC),
                      Color(0xFFECEBFA),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: -90,
              left: -70,
              child: _GlassOrb(color: Color(0x6675D6EB)),
            ),
            Positioned(
              bottom: 80,
              right: -100,
              child: _GlassOrb(color: Color(0x557A93F4)),
            ),
            SafeArea(
              child: Column(
                children: [
                  _buildHeader(context),
                  _buildConnectionForm(context),
                  Expanded(child: _buildScanner()),
                  _buildStatus(context),
                ],
              ),
            ),
          ],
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
          IconButton(
            tooltip: 'عن التطبيق',
            onPressed: _showAppAbout,
            icon: const Icon(Icons.info_outline),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0x99FFFFFF),
              foregroundColor: const Color(0xFF176B87),
              side: const BorderSide(color: Color(0x99FFFFFF)),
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

  Future<void> _showAppAbout() {
    return showDialog<void>(
      context: context,
      builder: (context) => const _PhoneAboutDialog(),
    );
  }

  Widget _buildConnectionForm(BuildContext context) {
    return _GlassPanel(
      margin: const EdgeInsets.all(14),
      padding: const EdgeInsets.all(14),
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
                    filled: true,
                    fillColor: const Color(0x99FFFFFF),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0x667A9AAF)),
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
                    filled: true,
                    fillColor: const Color(0x99FFFFFF),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0x667A9AAF)),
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
            child: _GlassActionButton(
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
    return _GlassPanel(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      tint: _isConnected ? const Color(0xBFEAF7F0) : const Color(0xCCFFFFFF),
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

class _PhoneAboutDialog extends StatefulWidget {
  const _PhoneAboutDialog();

  @override
  State<_PhoneAboutDialog> createState() => _PhoneAboutDialogState();
}

class _PhoneAboutDialogState extends State<_PhoneAboutDialog> {
  bool _isChecking = false;
  String? _updateMessage;
  AppUpdate? _availableUpdate;

  Future<void> _checkForUpdates() async {
    setState(() {
      _isChecking = true;
      _updateMessage = null;
      _availableUpdate = null;
    });
    try {
      final update = await AppUpdateService.check(
        currentVersion: barcodeLinkPhoneVersion,
        platform: Platform.operatingSystem,
      );
      if (!mounted) return;
      setState(() {
        _availableUpdate = update;
        _updateMessage = update == null
            ? 'التطبيق محدّث إلى آخر إصدار.'
            : 'يتوفر إصدار أحدث: ${update.version}.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _updateMessage = 'تعذر البحث عن تحديث: $error');
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _downloadUpdate() async {
    final update = _availableUpdate;
    if (update == null) return;
    try {
      await const MethodChannel('barcode_link/phone_preferences')
          .invokeMethod<void>('openUpdateUrl', <String, String>{
            'url': update.downloadUrl.toString(),
          });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _updateMessage =
              'تعذر فتح رابط التنزيل: ${error.message ?? error.code}',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _updateMessage = 'ميزة تنزيل التحديث غير متاحة.');
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _updateMessage = 'تعذر فتح التنزيل: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('عن التطبيق'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'packages/phone_app/assets/phone_app_icon.png',
                width: 120,
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'BarcodeLink Pro',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            const Text('الإصدار $barcodeLinkPhoneVersion'),
            const Divider(height: 28),
            const Text(barcodeLinkDescription, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            const Text(
              barcodeLinkDeveloper,
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isChecking ? null : _checkForUpdates,
                icon: _isChecking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.system_update_alt),
                label: Text(_isChecking ? 'جارٍ البحث...' : 'البحث عن تحديث'),
              ),
            ),
            if (_updateMessage case final message?) ...[
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
            ],
            if (_availableUpdate case final update?) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _downloadUpdate,
                icon: const Icon(Icons.download),
                label: Text('تنزيل الإصدار ${update.version}'),
              ),
              const Text(
                'بعد التنزيل، افتح ملف APK ووافق على تثبيته.',
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({
    required this.child,
    this.margin = EdgeInsets.zero,
    this.padding = EdgeInsets.zero,
    this.tint = const Color(0xBFFFFFFF),
  });

  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xBFFFFFFF)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A17324D),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _GlassActionButton extends StatelessWidget {
  const _GlassActionButton({
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xCC38A9CA), Color(0xCC176B87)],
            ),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xBFFFFFFF)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33176B87),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: FilledButton.icon(
            onPressed: onPressed,
            icon: icon,
            label: label,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0x66176B87),
              elevation: 0,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassOrb extends StatelessWidget {
  const _GlassOrb({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      height: 220,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color, blurRadius: 90, spreadRadius: 22)],
      ),
    );
  }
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
