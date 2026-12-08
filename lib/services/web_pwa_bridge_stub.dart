import 'dart:typed_data';

class WebPwaBridge {
  static bool canInstallPwa() => false;

  static bool isStandalone() => false;

  static bool isIosSafari() => false;

  static Future<String> promptPwaInstall() async => 'unavailable';

  static void reloadWithFreshCache() {}

  static bool openExternalUrl(String url) => false;

  static bool downloadBytes({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) =>
      false;
}
