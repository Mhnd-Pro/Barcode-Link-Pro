import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_bridge_server.dart';

class DesktopApp extends StatefulWidget {
  const DesktopApp({super.key});

  @override
  State<DesktopApp> createState() => _DesktopAppState();
}

class _DesktopAppState extends State<DesktopApp> {
  static const _native = MethodChannel('barcode_link/native');

  final _portController = TextEditingController(text: '8765');
  late final DesktopBridgeServer _bridge;
  List<String> _addresses = const <String>[];
  String _status = 'جارٍ تجهيز الاتصال...';
  bool _isStarting = false;
  bool _sendEnterAfterScan = false;

  @override
  void initState() {
    super.initState();
    _bridge = DesktopBridgeServer(
      onBarcode: _sendToActiveWindow,
      onClientConnected: _markPhoneConnected,
      onServerError: (error) {
        if (mounted) {
          setState(() => _status = 'حدث خطأ في خادم الشبكة: $error');
        }
      },
      onClientError: (error) {
        if (mounted) {
          setState(() => _status = 'انقطع اتصال الهاتف: $error');
        }
      },
    );
    unawaited(_loadAddresses());
    unawaited(_startServer());
  }

  @override
  void dispose() {
    unawaited(_bridge.stop());
    _portController.dispose();
    super.dispose();
  }

  Future<void> _loadAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final addresses = interfaces
          .expand((interface) => interface.addresses)
          .where((address) => !address.isLoopback && !address.isLinkLocal)
          .map((address) => address.address)
          .toSet()
          .toList();
      if (mounted) setState(() => _addresses = addresses);
    } on SocketException catch (error) {
      if (mounted) {
        setState(() => _status = 'تعذر قراءة عناوين الشبكة: ${error.message}');
      }
    }
  }

  Future<void> _startServer() async {
    final port = int.tryParse(_portController.text);
    if (port == null || port < 1 || port > 65535) {
      setState(() => _status = 'أدخل منفذاً صحيحاً بين 1 و65535.');
      return;
    }

    setState(() {
      _isStarting = true;
      _status = 'جارٍ فتح المنفذ $port...';
    });
    try {
      await _bridge.start(port);
      if (mounted) {
        setState(() => _status = 'في انتظار اتصال الهاتف.');
      }
    } on SocketException catch (error) {
      if (mounted) {
        setState(() => _status = 'تعذر فتح المنفذ $port: ${error.message}');
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() => _status = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isStarting = false);
      }
    }
  }

  Future<void> _stopServer() async {
    await _bridge.stop();
    if (mounted) {
      setState(() => _status = 'تم إيقاف الاستقبال.');
    }
  }

  Future<bool> _sendToActiveWindow(String value) async {
    if (defaultTargetPlatform != TargetPlatform.windows) {
      if (mounted) {
        setState(() => _status = 'الإدخال المباشر متاح حاليًا على Windows.');
      }
      return false;
    }

    try {
      final sent =
          await _native.invokeMethod<bool>('sendText', <String, Object>{
            'text': value,
            'appendEnter': _sendEnterAfterScan,
          }) ??
          false;
      if (mounted) {
        setState(
          () => _status = sent
              ? 'تم إدخال الباركود في النافذة النشطة.'
              : 'تعذر إدخال الباركود في النافذة النشطة.',
        );
      }
      return sent;
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'تعذر إرسال النص: ${error.message}');
      }
      return false;
    } on MissingPluginException {
      if (mounted) {
        setState(() => _status = 'ميزة الإدخال المباشر غير متاحة.');
      }
      return false;
    }
  }

  Future<void> _hideAfterConnection() async {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await _native.invokeMethod<void>('hideWindow');
    }
  }

  Future<void> _markPhoneConnected() async {
    if (mounted) {
      setState(() => _status = 'الهاتف متصل — يتم الإدخال في الحقل النشط.');
    }
    try {
      await _hideAfterConnection();
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'تعذر إخفاء النافذة: ${error.message}');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _status = 'تعذر إخفاء نافذة التطبيق.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FA),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildHeader(theme),
                    const SizedBox(height: 18),
                    _buildConnectionCard(theme),
                    const SizedBox(height: 14),
                    _buildStatus(theme),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Row(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.qr_code_scanner,
            color: Colors.white,
            size: 30,
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Barcode Link',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              Text('جسر الباركود للنافذة النشطة'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionCard(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0C17324D),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('اتصال الشبكة', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'اتصل الهاتف والكمبيوتر بشبكة Wi-Fi نفسها، ثم أدخل إحدى العناوين التالية في الهاتف.',
            style: TextStyle(color: Colors.blueGrey.shade600),
          ),
          const SizedBox(height: 16),
          if (_addresses.isEmpty)
            const Text('لم يتم العثور على عنوان شبكة')
          else
            for (final address in _addresses) ...[
              SelectableText(
                '$address:${_bridge.port ?? '8765'}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 8),
          TextField(
            controller: _portController,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'المنفذ',
              prefixIcon: Icon(Icons.settings_ethernet),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _isStarting
                ? null
                : _bridge.isRunning
                ? _stopServer
                : _startServer,
            icon: Icon(_bridge.isRunning ? Icons.stop : Icons.play_arrow),
            label: Text(
              _bridge.isRunning ? 'إيقاف الاستقبال' : 'تشغيل الاستقبال',
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: _sendEnterAfterScan,
            onChanged: (value) {
              setState(() => _sendEnterAfterScan = value ?? false);
            },
            title: const Text('إرسال Enter بعد كل باركود'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatus(ThemeData theme) {
    final isRunning = _bridge.isRunning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isRunning ? const Color(0xFFEAF7F0) : const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            isRunning ? Icons.check_circle_outline : Icons.info_outline,
            color: isRunning
                ? const Color(0xFF16834A)
                : const Color(0xFFB36B00),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(_status)),
        ],
      ),
    );
  }
}
