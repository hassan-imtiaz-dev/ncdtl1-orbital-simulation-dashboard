import 'dart:io';

/// Saves exported simulation data to an `exports/` folder in the current
/// working directory on desktop platforms.
Future<String> saveTextFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async {
  final dir = Directory('exports');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  await file.writeAsString(contents);
  return 'Saved to ${file.absolute.path}';
}
