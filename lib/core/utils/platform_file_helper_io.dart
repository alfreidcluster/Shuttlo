import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<void> downloadBackupFile({
  required String fileName,
  required String jsonContent,
}) {
  throw UnsupportedError('downloadBackupFile is only used on Web.');
}

Future<String?> createTempBackupFilePath({
  required String fileName,
  required String jsonContent,
}) async {
  final tempDir = await getTemporaryDirectory();
  final file = File(p.join(tempDir.path, fileName));
  await file.writeAsString(jsonContent, flush: true);
  return file.path;
}
