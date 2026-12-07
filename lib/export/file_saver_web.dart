import 'dart:convert';
import 'dart:js_interop';

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(JSArray<JSAny> parts, _BlobOptions options);
}

extension type _BlobOptions._(JSObject _) implements JSObject {
  external factory _BlobOptions({String type});
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_JsBlob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

@JS('document.createElement')
external _AnchorElement _createElement(String tag);

extension type _AnchorElement._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

/// Triggers a browser file download on Flutter Web.
Future<String> saveTextFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async {
  final parts = <JSAny>[contents.toJS].toJS;
  final blob = _JsBlob(parts, _BlobOptions(type: mimeType));
  final url = _createObjectUrl(blob);
  try {
    final anchor = _createElement('a')
      ..href = url
      ..download = filename;
    anchor.click();
    return 'Downloaded $filename (${utf8.encode(contents).length} bytes)';
  } finally {
    _revokeObjectUrl(url);
  }
}
