import 'file_io_helper_stub.dart'
    if (dart.library.html) 'file_io_helper_web.dart' as helper;

/// Triggers a file download on Web or platform fallback
void downloadFile(String filename, String content) {
  helper.downloadFile(filename, content);
}

/// Triggers a file picker to read a local file content
void pickAndReadFile(Function(String filename, String content) onLoaded) {
  helper.pickAndReadFile(onLoaded);
}
