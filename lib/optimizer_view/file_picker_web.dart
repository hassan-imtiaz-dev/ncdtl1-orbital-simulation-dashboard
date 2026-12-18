import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';

@JS('document.createElement')
external _InputElement _createInput(String tag);

extension type _InputElement._(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external set multiple(bool value);
  external _FileList? get files;
  external set onchange(JSFunction? callback);
  external void click();
}

extension type _FileList._(JSObject _) implements JSObject {
  external int get length;
  external _WebFile? item(int index);
}

extension type _WebFile._(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<JSString> text();
}

Future<void> _readSelectedFiles(
  _InputElement input,
  Completer<Map<String, String>?> completer,
) async {
  final files = input.files;
  if (files == null || files.length == 0) {
    if (!completer.isCompleted) completer.complete(null);
    return;
  }
  try {
    final out = <String, String>{};
    for (var i = 0; i < files.length; i++) {
      final f = files.item(i);
      if (f == null) continue;
      final text = (await f.text().toDart).toDart;
      out[f.name] = text;
    }
    if (!completer.isCompleted) completer.complete(out);
  } catch (e, st) {
    if (!completer.isCompleted) completer.completeError(e, st);
  }
}

/// Opens a browser multi-file picker for `.csv` and `.json` optimizer files.
Future<Map<String, String>?> pickOptimizerFiles(BuildContext context) async {
  final completer = Completer<Map<String, String>?>();
  final input = _createInput('input')
    ..type = 'file'
    ..accept = '.csv,.json'
    ..multiple = true;

  input.onchange = ((JSAny? _) {
    unawaited(_readSelectedFiles(input, completer));
  }).toJS;

  input.click();
  return completer.future;
}
