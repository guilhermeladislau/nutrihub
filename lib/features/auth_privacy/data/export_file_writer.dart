export 'export_file_writer_stub.dart'
    if (dart.library.io) 'export_file_writer_native.dart'
    if (dart.library.js_interop) 'export_file_writer_web.dart';
