import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class FileUtils {
  static Directory? _cachedMusicDirectory;

  static Future<Directory> getMusicDirectory() async {
    // Usar caché si está disponible
    if (_cachedMusicDirectory != null && await _cachedMusicDirectory!.exists()) {
      return _cachedMusicDirectory!;
    }

    Directory? directory;
    
    try {
      if (Platform.isAndroid) {
        // Intentar crear en Downloads primero
        directory = await _getDownloadsDirectory();
        
        // Si falla, usar directorio de la app
        if (directory == null) {
          directory = await _getAppDirectory();
        }
      } else {
        // iOS o otros platforms
        directory = await _getAppDirectory();
      }

      // Crear directorio si no existe
      if (!await directory.exists()) {
        await directory.create(recursive: true);
        print('📁 Directorio creado: ${directory.path}');
      }

      // Crear archivo .nomedia para evitar que aparezca en galería
      await _createNoMediaFile(directory);

      // Cachear el directorio
      _cachedMusicDirectory = directory;
      
      return directory;

    } catch (e) {
      print('❌ Error creando directorio de música: $e');
      
      // Fallback: usar directorio temporal
      final tempDir = await getTemporaryDirectory();
      final fallbackDir = Directory('${tempDir.path}/Fabichelo');
      
      if (!await fallbackDir.exists()) {
        await fallbackDir.create(recursive: true);
      }
      
      print('⚠️ Usando directorio temporal: ${fallbackDir.path}');
      return fallbackDir;
    }
  }

  static Future<Directory?> _getDownloadsDirectory() async {
    try {
      // Verificar permisos
      await _requestStoragePermissions();
      
      final downloadsDir = Directory('/storage/emulated/0/Download/Fabichelo');
      
      // Probar crear un archivo de prueba
      final testFile = File('${downloadsDir.path}/.test');
      await downloadsDir.create(recursive: true);
      await testFile.writeAsString('test');
      await testFile.delete();
      
      print('✅ Usando directorio de Downloads: ${downloadsDir.path}');
      return downloadsDir;
      
    } catch (e) {
      print('⚠️ No se puede usar Downloads, error: $e');
      return null;
    }
  }

  static Future<Directory> _getAppDirectory() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final musicDir = Directory('${appDir.path}/Fabichelo');
      
      print('✅ Usando directorio de la app: ${musicDir.path}');
      return musicDir;
      
    } catch (e) {
      print('❌ Error obteniendo directorio de la app: $e');
      rethrow;
    }
  }

  static Future<void> _requestStoragePermissions() async {
    if (!Platform.isAndroid) return;

    try {
      // Android 13+ (API 33+)
      if (Platform.version.contains('33') || Platform.version.contains('34')) {
        final audioPermission = await Permission.audio.request();
        if (!audioPermission.isGranted) {
          print('⚠️ Permiso de audio no concedido');
        }
        return;
      }

      // Android 11+ (API 30+)
      final storagePermission = await Permission.storage.request();
      
      if (storagePermission.isGranted) {
        return;
      }

      // Intentar manage external storage para Android 11+
      try {
        final manageStorageStatus = await Permission.manageExternalStorage.status;
        if (manageStorageStatus.isDenied) {
          final managePermission = await Permission.manageExternalStorage.request();
          if (managePermission.isGranted) {
            print('✅ Permiso de gestión de almacenamiento concedido');
          } else {
            print('⚠️ Permiso de gestión de almacenamiento denegado');
          }
        }
      } catch (e) {
        print('⚠️ Dispositivo no soporta manageExternalStorage: $e');
      }

    } catch (e) {
      print('❌ Error solicitando permisos: $e');
    }
  }

  static Future<void> _createNoMediaFile(Directory directory) async {
    try {
      final nomediaFile = File('${directory.path}/.nomedia');
      if (!await nomediaFile.exists()) {
        await nomediaFile.create();
        print('📄 Archivo .nomedia creado');
      }
    } catch (e) {
      print('⚠️ No se pudo crear archivo .nomedia: $e');
    }
  }

  static bool isAudioFile(String path) {
    if (path.isEmpty) return false;
    
    final lowerPath = path.toLowerCase();
    const audioExtensions = [
      '.mp3', '.webm', '.m4a', '.wav', 
      '.aac', '.ogg', '.opus', '.flac'
    ];
    
    return audioExtensions.any((ext) => lowerPath.endsWith(ext));
  }

  static String getSongName(File song) {
    try {
      if (!song.existsSync()) {
        return 'Archivo no encontrado';
      }

      final filename = song.path.split('/').last;
      
      // Remover extensión
      final nameWithoutExt = filename.replaceAll(
        RegExp(r'\.(mp3|webm|m4a|wav|aac|ogg|opus|flac)$', caseSensitive: false), 
        ''
      );

      // Limpiar caracteres especiales
      final cleanName = nameWithoutExt
          .replaceAll(RegExp(r'[_-]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      return cleanName.isEmpty ? 'Canción sin nombre' : cleanName;
      
    } catch (e) {
      print('❌ Error obteniendo nombre de canción: $e');
      return 'Canción sin nombre';
    }
  }

  static Future<String> getFileSize(File file) async {
    try {
      if (!await file.exists()) return 'N/A';
      
      final bytes = await file.length();
      
      if (bytes < 1024) {
        return '${bytes} B';
      } else if (bytes < 1024 * 1024) {
        return '${(bytes / 1024).toStringAsFixed(1)} KB';
      } else {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
    } catch (e) {
      print('❌ Error obteniendo tamaño de archivo: $e');
      return 'N/A';
    }
  }

  static Future<bool> deleteFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
        print('🗑️ Archivo eliminado: ${file.path}');
        return true;
      }
      return false;
    } catch (e) {
      print('❌ Error eliminando archivo: $e');
      return false;
    }
  }

  static Future<List<File>> getAllAudioFiles() async {
    try {
      final musicDir = await getMusicDirectory();
      
      if (!await musicDir.exists()) {
        return [];
      }

      final allFiles = await musicDir.list().toList();
      final audioFiles = allFiles
          .where((entity) => entity is File && isAudioFile(entity.path))
          .cast<File>()
          .toList();

      // Ordenar por nombre
      audioFiles.sort((a, b) => 
          getSongName(a).toLowerCase().compareTo(getSongName(b).toLowerCase())
      );

      print('🎵 ${audioFiles.length} archivos de audio encontrados');
      return audioFiles;

    } catch (e) {
      print('❌ Error obteniendo archivos de audio: $e');
      return [];
    }
  }

  static Future<void> clearCache() async {
    _cachedMusicDirectory = null;
    print('🗑️ Caché de directorio limpiado');
  }

  static Future<Map<String, dynamic>> getDirectoryInfo() async {
    try {
      final musicDir = await getMusicDirectory();
      final files = await getAllAudioFiles();
      
      int totalSize = 0;
      for (final file in files) {
        totalSize += await file.length();
      }

      return {
        'path': musicDir.path,
        'exists': await musicDir.exists(),
        'fileCount': files.length,
        'totalSize': totalSize,
        'totalSizeFormatted': totalSize < 1024 * 1024 
            ? '${(totalSize / 1024).toStringAsFixed(1)} KB'
            : '${(totalSize / (1024 * 1024)).toStringAsFixed(1)} MB',
      };
    } catch (e) {
      print('❌ Error obteniendo información del directorio: $e');
      return {
        'path': 'Error',
        'exists': false,
        'fileCount': 0,
        'totalSize': 0,
        'totalSizeFormatted': '0 B',
      };
    }
  }
}