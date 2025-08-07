import 'dart:io';
import 'package:path_provider/path_provider.dart';

class FileUtils {
  static Future<Directory> getMusicDirectory() async {
    Directory? directory;
    if (Platform.isAndroid) {
      try {
        directory = Directory('/storage/emulated/0/Download/Fabichelo');
        await directory.create(recursive: true);
      } catch (e) {
        final appDir = await getApplicationDocumentsDirectory();
        directory = Directory('${appDir.path}/Fabichelo');
        await directory.create(recursive: true);
      }
    } else {
      final appDir = await getApplicationDocumentsDirectory();
      directory = Directory('${appDir.path}/Fabichelo');
      await directory.create(recursive: true);
    }

    final nomediaFile = File('${directory.path}/.nomedia');
    if (!await nomediaFile.exists()) {
      await nomediaFile.create();
    }

    return directory;
  }

  static bool isAudioFile(String path) {
    final lowerPath = path.toLowerCase();
    return lowerPath.endsWith('.mp3') ||
           lowerPath.endsWith('.webm') ||
           lowerPath.endsWith('.m4a') ||
           lowerPath.endsWith('.wav') ||
           lowerPath.endsWith('.aac') ||
           lowerPath.endsWith('.ogg');
  }

  static String getSongName(File song) {
    return song.path.split('/').last
        .replaceAll(RegExp(r'\.(mp3|webm|m4a|wav|aac|ogg)$', caseSensitive: false), '');
  }
}