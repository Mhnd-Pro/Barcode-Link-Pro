import 'dart:async';
import 'dart:convert';
import 'dart:io';

class AppUpdate {
  const AppUpdate({required this.version, required this.downloadUrl});

  final String version;
  final Uri downloadUrl;
}

abstract final class AppUpdateService {
  static const _repository = 'Mhnd-Pro/barcode_link';
  static final _versionPattern = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)');

  static Future<AppUpdate?> check({
    required String currentVersion,
    required String platform,
  }) async {
    final assetName = switch (platform) {
      'android' => 'BarcodeLink-android.apk',
      'windows' => 'BarcodeLink-windows-x64.zip',
      'linux' => 'BarcodeLink-linux-x64.tar.gz',
      _ => throw UnsupportedError(
        'البحث عن التحديث غير مدعوم على النظام $platform.',
      ),
    };

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .getUrl(
            Uri.https('api.github.com', '/repos/$_repository/releases/latest'),
          )
          .timeout(const Duration(seconds: 15));
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'BarcodeLink-Updater');

      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == HttpStatus.notFound) {
        return null;
      }
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'تعذر التحقق من الإصدارات (HTTP ${response.statusCode}).',
        );
      }

      final release = jsonDecode(body);
      if (release is! Map<String, dynamic>) {
        throw const FormatException('استجابة الإصدارات غير صالحة.');
      }

      final tag = release['tag_name'];
      final assets = release['assets'];
      if (tag is! String || assets is! List) {
        throw const FormatException('بيانات الإصدار المنشور غير مكتملة.');
      }

      final latestVersion = tag.startsWith('v') ? tag.substring(1) : tag;
      if (!isNewerVersion(latestVersion, currentVersion)) return null;

      for (final asset in assets) {
        if (asset is Map<String, dynamic> &&
            asset['name'] == assetName &&
            asset['browser_download_url'] is String) {
          final downloadUrl = Uri.tryParse(
            asset['browser_download_url'] as String,
          );
          if (downloadUrl != null &&
              downloadUrl.scheme == 'https' &&
              downloadUrl.host == 'github.com') {
            return AppUpdate(version: latestVersion, downloadUrl: downloadUrl);
          }
        }
      }

      throw StateError('لم يُرفق ملف تحديث مناسب للنظام $platform.');
    } on TimeoutException {
      throw const HttpException('انتهت مهلة الاتصال بخدمة التحديث.');
    } finally {
      client.close(force: true);
    }
  }

  static bool isNewerVersion(String candidate, String current) {
    final candidateMatch = _versionPattern.firstMatch(candidate);
    final currentMatch = _versionPattern.firstMatch(current);
    if (candidateMatch == null || currentMatch == null) {
      throw const FormatException('صيغة رقم الإصدار غير صالحة.');
    }

    for (var index = 1; index <= 3; index++) {
      final candidatePart = int.parse(candidateMatch.group(index)!);
      final currentPart = int.parse(currentMatch.group(index)!);
      if (candidatePart != currentPart) return candidatePart > currentPart;
    }
    return false;
  }
}
