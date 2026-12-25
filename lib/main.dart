import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'bootstrap.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BootstrapApp());
  _removeOldModel();
}

/// The Stable Diffusion fill was taken out: free the space its download used.
Future<void> _removeOldModel() async {
  try {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/models/sd15');
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (e) {
    debugPrint('Old model not removed: $e');
  }
}
