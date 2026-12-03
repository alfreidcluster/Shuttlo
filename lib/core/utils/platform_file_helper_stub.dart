Future<void> downloadBackupFile({
  required String fileName,
  required String jsonContent,
}) {
  throw UnsupportedError('downloadBackupFile is only supported on Web.');
}

Future<String?> createTempBackupFilePath({
  required String fileName,
  required String jsonContent,
}) {
  throw UnsupportedError(
    'createTempBackupFilePath is only supported on IO platforms.',
  );
}
