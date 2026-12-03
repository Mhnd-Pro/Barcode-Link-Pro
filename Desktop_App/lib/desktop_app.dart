import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:barcode_link_protocol/app_info.dart';
import 'package:barcode_link_protocol/app_update.dart';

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
  bool _sendEnterAfterScan = true;

  @override
  void initState() {
    super.initState();
    _native.setMethodCallHandler(_handleNativeCall);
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
    _native.setMethodCallHandler(null);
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
    if (defaultTargetPlatform == TargetPlatform.linux) {
      try {
        await _sendLinuxText(value, appendEnter: _sendEnterAfterScan);
        if (mounted) {
          setState(() => _status = 'تم إدخال الباركود في النافذة النشطة.');
        }
        return true;
      } on ProcessException catch (error) {
        if (mounted) {
          setState(
            () => _status =
                'تعذر الإدخال في Linux. ثبّت xdotool على X11 أو wtype/ydotool '
                'على Wayland: ${error.message}',
          );
        }
        return false;
      }
    }

    if (defaultTargetPlatform != TargetPlatform.windows) {
      if (mounted) {
        setState(() => _status = 'الإدخال المباشر غير متاح على هذا النظام.');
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

  Future<void> _sendLinuxText(String value, {required bool appendEnter}) async {
    final isWayland =
        Platform.environment.containsKey('WAYLAND_DISPLAY') ||
        Platform.environment['XDG_SESSION_TYPE'] == 'wayland';
    final commands = isWayland
        ? <List<String>>[
            <String>['wtype', value],
            <String>['ydotool', 'type', '--key-delay', '0', value],
          ]
        : <List<String>>[
            <String>[
              'xdotool',
              'type',
              '--clearmodifiers',
              '--delay',
              '0',
              value,
            ],
          ];

    Object? lastError;
    for (final command in commands) {
      try {
        await _runLinuxCommand(command);
      } on ProcessException catch (error) {
        lastError = error;
        continue;
      }

      if (appendEnter) {
        final enterCommand = switch (command.first) {
          'wtype' => <String>['wtype', '-k', 'Return'],
          'ydotool' => <String>['ydotool', 'key', '28'],
          _ => <String>['xdotool', 'key', 'Return'],
        };
        await _runLinuxCommand(enterCommand);
      }
      return;
    }

    throw ProcessException(
      isWayland ? 'wtype/ydotool' : 'xdotool',
      const <String>[],
      lastError?.toString() ??
          (isWayland
              ? 'Install wtype or configure ydotool for this Wayland session.'
              : 'Install xdotool for this X11 session.'),
    );
  }

  Future<void> _runLinuxCommand(List<String> command) async {
    final arguments = command.sublist(1);
    final result = await Process.run(command.first, arguments);
    if (result.exitCode != 0) {
      throw ProcessException(
        command.first,
        arguments,
        result.stderr.toString(),
        result.exitCode,
      );
    }
  }

  Future<void> _hideAfterConnection() async {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await _native.invokeMethod<void>('hideWindow');
    }
  }

  Future<Object?> _handleNativeCall(MethodCall call) async {
    if (call.method == 'showAbout' && mounted) {
      await _showAppAbout();
      return null;
    }
    throw MissingPluginException('Unsupported native call: ${call.method}');
  }

  Future<void> _showAppAbout() {
    return showDialog<void>(
      context: context,
      builder: (context) => const _DesktopAboutDialog(),
    );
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
              top: -110,
              right: -60,
              child: _GlassOrb(color: Color(0x6675D6EB)),
            ),
            Positioned(
              bottom: -100,
              left: -90,
              child: _GlassOrb(color: Color(0x557A93F4)),
            ),
            SafeArea(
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
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.asset(
            'packages/desktop_app/assets/desktop_app_icon.png',
            width: 54,
            height: 54,
            fit: BoxFit.cover,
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
      ],
    );
  }

  Widget _buildConnectionCard(ThemeData theme) {
    return _GlassPanel(
      padding: const EdgeInsets.all(20),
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
              filled: true,
              fillColor: Color(0x99FFFFFF),
            ),
          ),
          const SizedBox(height: 14),
          _GlassActionButton(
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
    return _GlassPanel(
      padding: const EdgeInsets.all(14),
      tint: isRunning ? const Color(0xBFEAF7F0) : const Color(0xBFFFF4E5),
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

class _DesktopAboutDialog extends StatefulWidget {
  const _DesktopAboutDialog();

  @override
  State<_DesktopAboutDialog> createState() => _DesktopAboutDialogState();
}

class _DesktopAboutDialogState extends State<_DesktopAboutDialog> {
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
        currentVersion: barcodeLinkVersion,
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
      if (!update.downloadUrl.isScheme('https') ||
          update.downloadUrl.host != 'github.com') {
        throw const FormatException('رابط التنزيل غير آمن.');
      }
      final command = Platform.isWindows
          ? 'rundll32.exe'
          : Platform.isLinux
          ? 'xdg-open'
          : throw UnsupportedError('فتح التنزيل غير مدعوم على هذا النظام.');
      final arguments = Platform.isWindows
          ? <String>[
              'url.dll,FileProtocolHandler',
              update.downloadUrl.toString(),
            ]
          : <String>[update.downloadUrl.toString()];
      await Process.start(command, arguments, mode: ProcessStartMode.detached);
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
      backgroundColor: const Color(0xEFFFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: Color(0xBFFFFFFF)),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'packages/desktop_app/assets/desktop_app_icon.png',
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
            const Text('الإصدار $barcodeLinkVersion'),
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
                'بعد التنزيل، أغلق التطبيق وفك ضغط الحزمة ثم شغّل النسخة الجديدة.',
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
    this.padding = EdgeInsets.zero,
    this.tint = const Color(0xBFFFFFFF),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xBFFFFFFF)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A17324D),
                blurRadius: 26,
                offset: Offset(0, 9),
              ),
            ],
          ),
          child: child,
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
      width: 240,
      height: 240,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color, blurRadius: 100, spreadRadius: 24)],
      ),
    );
  }
}
