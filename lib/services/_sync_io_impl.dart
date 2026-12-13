import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Downloads an image from [url] and saves it locally.
/// Returns the local file path, or empty string on failure.
Future<String> downloadAndSaveImage(String url, String fileName) async {
  try {
    final directory = await getApplicationDocumentsDirectory();
    final imageDir = Directory('${directory.path}/images');
    if (!await imageDir.exists()) {
      await imageDir.create(recursive: true);
    }

    final String localPath = '${imageDir.path}/$fileName.jpg';
    final file = File(localPath);

    final response = await http.get(Uri.parse(url));
    if (response.statusCode == 200) {
      await file.writeAsBytes(response.bodyBytes);
      return localPath;
    } else {
      debugPrint("Failed to download image from $url");
      if (await file.exists()) {
        return localPath;
      }
      return '';
    }
  } catch (e) {
    debugPrint("Error saving image: $e");
    return '';
  }
}
