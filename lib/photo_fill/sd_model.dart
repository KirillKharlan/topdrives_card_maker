import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Stable Diffusion 1.5 Inpainting, int8 ONNX (huggingface.co/Lusqueta/openvitro-sd15-inpaint-int8,
/// CreativeML Open RAIL-M). About 1.4 GB, downloaded once.
class SdModel {
  static const _base = 'https://huggingface.co/Lusqueta/openvitro-sd15-inpaint-int8/resolve/main';
  static const files = <String, (int, String)>{
    'text_encoder': (237881458, '7af8320041a39198e4ae77d19f4c8004659e79f44fb869d46d5356630bdbc639'),
    'vae_encoder': (136760496, '209c9eff600bacccb4d667a84c6bde2033e6765389a99cd19b8c5e0f54e112a9'),
    'vae_decoder': (198078349, 'b5f8366051f8319a0180643a52dae24ce9deaf066dac44c79f29f395883d5098'),
    'unet': (862852860, '77b38253478f9ea8c01f04d537e9007ba3e594cd1d306bd90fd851b585d568a0'),
  };

  static Future<Directory> directory() async {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/models/sd15');
    await dir.create(recursive: true);
    return dir;
  }

  static Future<bool> isReady() async {
    final dir = await directory();
    for (final e in files.entries) {
      final f = File('${dir.path}/${e.key}.onnx');
      if (!await f.exists() || await f.length() != e.value.$1) return false;
    }
    return true;
  }

  /// Downloads what is missing; files that are already complete are kept.
  static Future<void> download(void Function(double fraction) onProgress) async {
    final dir = await directory();
    final total = files.values.fold<int>(0, (a, f) => a + f.$1);
    var done = 0;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      for (final e in files.entries) {
        final (size, hash) = e.value;
        final target = File('${dir.path}/${e.key}.onnx');
        if (await target.exists() && await target.length() == size) {
          done += size;
          continue;
        }
        final part = File('${target.path}.part');
        final response = await (await client.getUrl(Uri.parse('$_base/${e.key}/model.onnx'))).close();
        if (response.statusCode != 200) throw HttpException('The server answered ${response.statusCode}');
        final sink = part.openWrite();
        try {
          await for (final chunk in response.timeout(const Duration(seconds: 60))) {
            sink.add(chunk);
            done += chunk.length;
            onProgress(done / total);
          }
        } finally {
          await sink.close();
        }
        if (await part.length() != size) throw const HttpException('The download was cut short');
        // A hash of another length cannot be checked, the size has been.
        if (hash.length == 64 && (await sha256.bind(part.openRead()).first).toString() != hash) {
          await part.delete();
          throw HttpException('${e.key} is damaged');
        }
        await part.rename(target.path);
      }
    } finally {
      client.close();
    }
  }
}
