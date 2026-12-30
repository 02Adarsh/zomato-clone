/// Platform-specific server probe (dart:io on native, same-origin on web).
export 'server_probe_stub.dart' if (dart.library.io) 'server_probe_io.dart';
