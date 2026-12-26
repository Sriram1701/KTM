/// Stub implementation of file download and pick for non-web environments
void downloadFile(String filename, String content) {
  // Handled via clipboard / local file system on native platforms
}

void pickAndReadFile(Function(String filename, String content) onLoaded) {
  // Handled via paste dialog on native platforms
}
