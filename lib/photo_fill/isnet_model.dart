import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// IS-Net (general use, from the rembg releases): the better cut-out model.
/// Too big to put in the APK, so it is downloaded once, like LaMa.
class IsnetModel {
  static const sizeBytes = 178648008;
  static const _sha256 = '60920e99c45464f2ba57bee2ad08c919a52bbf852739e96947fbb4358c0d964a';
  static const _url =
      'https://github.com/danielgatis/rembg/releases/download/v0.0.0/isnet-general-use.onnx';

  static Future<File> _file() async {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/models');
    await dir.create(recursive: true);
    return File('${dir.path}/isnet.onnx');
  }

  static Future<File?> fileIfReady() async {
    final file = await _file();
    return await file.exists() && await file.length() == sizeBytes ? file : null;
  }

  static Future<void> download(void Function(double fraction) onProgress) async {
    final target = await _file();
    final part = File('${target.path}.part');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    try {
      final response = await (await client.getUrl(Uri.parse(_url))).close();
      if (response.statusCode != 200) {
        throw HttpException('The server answered ${response.statusCode}');
      }
      sink = part.openWrite();
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(received / sizeBytes);
      }
      await sink.close();
      sink = null;
      final digest = await sha256.bind(part.openRead()).first;
      if (digest.toString() != _sha256) throw const HttpException('The file is damaged');
      await part.rename(target.path);
    } finally {
      await sink?.close();
      client.close();
      if (await part.exists()) await part.delete();
    }
  }
}
