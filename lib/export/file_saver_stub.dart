Future<String> saveTextFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async {
  throw UnsupportedError('File saving is not supported on this platform.');
}
