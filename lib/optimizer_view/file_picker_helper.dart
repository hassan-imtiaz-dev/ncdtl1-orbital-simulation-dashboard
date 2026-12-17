import 'package:flutter/material.dart';

import 'file_picker_stub.dart'
    if (dart.library.js_interop) 'file_picker_web.dart'
    if (dart.library.io) 'file_picker_io.dart'
    as impl;

/// Opens a platform file picker for custom optimizer `.csv` / `.json` files
/// and returns a map of `{filename: contents}`, or `null` if cancelled.
Future<Map<String, String>?> pickOptimizerFiles(BuildContext context) =>
    impl.pickOptimizerFiles(context);
