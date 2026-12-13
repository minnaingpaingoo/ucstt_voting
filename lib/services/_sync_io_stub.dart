// Stub for web — file system is not available.
// On web, SyncService uses the image URL directly, so this is never called.
Future<String> downloadAndSaveImage(String url, String fileName) async {
  return url; // fallback: just return the URL
}
