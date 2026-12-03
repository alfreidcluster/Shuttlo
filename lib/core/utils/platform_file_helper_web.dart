import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<void> downloadBackupFile({
  required String fileName,
  required String jsonContent,
}) async {
  final blob = web.Blob(
    [jsonContent.toJS].toJS,
    web.BlobPropertyBag(type: 'application/json;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}

Future<String?> createTempBackupFilePath({
  required String fileName,
  required String jsonContent,
}) async =>
    null;
