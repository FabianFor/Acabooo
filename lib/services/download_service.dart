import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/download_item.dart';
import '../config/app_config.dart';
import '../utils/file_utils.dart';
import 'music_service.dart';

class DownloadService {
  static final Map<String, DownloadItem> _downloads = {};
  static final StreamController<Map<String, DownloadItem>> _downloadsController =
      StreamController<Map<String, DownloadItem>>.broadcast();

  static Stream<Map<String, DownloadItem>> get downloadsStream => _downloadsController.stream;
  static Map<String, DownloadItem> get downloads => _downloads;
  static List<DownloadItem> get downloadsList => _downloads.values.toList();

  static Future<void> addDownload(String url) async {
    final downloadId = DateTime.now().millisecondsSinceEpoch.toString();

    // Verificar si ya se está descargando esta URL
    if (_downloads.values.any((item) =>
        item.url == url &&
        (item.status == DownloadStatus.preparing || 
         item.status == DownloadStatus.downloading))) {
      throw Exception('Esta URL ya se está descargando');
    }

    // Crear item inicial
    final item = DownloadItem(
      id: downloadId,
      url: url,
      filename: 'Despertando servidor...',
      progress: 0,
      status: DownloadStatus.preparing,
    );

    _downloads[downloadId] = item;
    _downloadsController.add(_downloads);

    // Iniciar descarga
    _performDownload(downloadId, url);
  }

  static Future<void> _performDownload(String downloadId, String url) async {
    http.Client? client;
    
    try {
      client = http.Client();
      
      // PASO 1: Enviar URL al servidor
      _updateDownload(downloadId, 
        filename: 'Contactando servidor...', 
        progress: 5,
        status: DownloadStatus.preparing
      );

      print('🌐 Enviando URL al servidor: $url');
      
      final response = await client.post(
        Uri.parse('${AppConstants.serverUrl}/download'),
        headers: {
          'Content-Type': 'application/json',
          'Connection': 'keep-alive',
          'User-Agent': 'Fabichelo/1.0',
        },
        body: jsonEncode({'url': url}),
      ).timeout(
        const Duration(minutes: 8), // Tiempo para que el servidor procese
        onTimeout: () {
          throw Exception('El servidor está tardando mucho. Intenta de nuevo en 1-2 minutos.');
        },
      );

      if (response.statusCode != 200) {
        final errorData = jsonDecode(response.body);
        final error = errorData['error'] ?? 'Error del servidor (${response.statusCode})';
        throw Exception(error);
      }

      final data = jsonDecode(response.body);
      final filename = data['file'] as String;

      print('✅ Servidor procesó: $filename');

      // PASO 2: Descargar archivo del servidor
      _updateDownload(downloadId, 
        filename: filename, 
        progress: 15,
        status: DownloadStatus.downloading
      );

      final downloadUrl = '${AppConstants.serverUrl}/downloads/$filename';
      await _downloadFile(client, downloadUrl, filename, downloadId);

      // PASO 3: Completado
      _updateDownload(downloadId, 
        filename: filename, 
        progress: 100,
        status: DownloadStatus.completed
      );

      // Recargar lista de música
      MusicService().loadSongs();
      
      print('✅ Descarga completada: $filename');

    } catch (e) {
      print('❌ Error en descarga $downloadId: $e');
      
      _updateDownload(downloadId,
        status: DownloadStatus.error,
        errorMessage: _getErrorMessage(e),
      );
    } finally {
      client?.close();
    }
  }

  static Future<void> _downloadFile(
    http.Client client,
    String downloadUrl,
    String filename,
    String downloadId,
  ) async {
    // Obtener directorio de música
    final musicDir = await FileUtils.getMusicDirectory();
    final savePath = '${musicDir.path}/$filename';

    print('📥 Descargando: $downloadUrl');

    // Verificar si el archivo ya existe
    final file = File(savePath);
    if (await file.exists()) {
      print('⚠️ Archivo ya existe, sobrescribiendo...');
    }

    // Descargar archivo
    final request = http.Request('GET', Uri.parse(downloadUrl));
    request.headers.addAll({
      'Connection': 'keep-alive',
      'User-Agent': 'Fabichelo/1.0',
    });
    
    final streamedResponse = await client.send(request).timeout(
      const Duration(minutes: 10),
      onTimeout: () {
        throw Exception('Timeout durante la descarga del archivo');
      },
    );
    
    if (streamedResponse.statusCode != 200) {
      throw Exception('Error HTTP ${streamedResponse.statusCode} al descargar archivo');
    }

    // Descargar con progreso
    final List<int> bytes = [];
    int downloaded = 0;
    final int total = streamedResponse.contentLength ?? 0;
    int lastProgressUpdate = 15;

    await for (final chunk in streamedResponse.stream) {
      bytes.addAll(chunk);
      downloaded += chunk.length;
      
      if (total > 0) {
        final progress = ((downloaded / total) * 85).round() + 15; // 15-100%
        
        // Actualizar progreso cada 10%
        if (progress - lastProgressUpdate >= 10) {
          lastProgressUpdate = progress;
          _updateDownload(downloadId, 
            progress: progress,
            status: DownloadStatus.downloading
          );
        }
      }
    }

    // Guardar archivo
    await file.writeAsBytes(bytes);
    
    if (await file.exists() && await file.length() > 0) {
      print('✅ Archivo guardado: $savePath (${await file.length()} bytes)');
    } else {
      throw Exception('El archivo no se guardó correctamente');
    }
  }

  static String _getErrorMessage(dynamic error) {
    final errorStr = error.toString();
    if (errorStr.contains('TimeoutException') || errorStr.contains('tardando mucho')) {
      return 'El servidor está iniciando, intenta en 1-2 minutos';
    } else if (errorStr.contains('SocketException')) {
      return 'Sin conexión a internet';
    } else if (errorStr.contains('HandshakeException')) {
      return 'Error de conexión SSL';
    } else if (errorStr.contains('HTTP 404')) {
      return 'Archivo no encontrado en el servidor';
    } else {
      return errorStr.length > 100 ? 'Error de descarga' : errorStr;
    }
  }

  static void _updateDownload(
    String downloadId, {
    String? filename,
    int? progress,
    DownloadStatus? status,
    String? errorMessage,
  }) {
    if (_downloads.containsKey(downloadId)) {
      _downloads[downloadId] = _downloads[downloadId]!.copyWith(
        filename: filename,
        progress: progress,
        status: status,
        errorMessage: errorMessage,
      );
      _downloadsController.add(_downloads);
    }
  }

  static void removeDownload(String downloadId) {
    _downloads.remove(downloadId);
    _downloadsController.add(_downloads);
  }

  static void clearCompleted() {
    _downloads.removeWhere((key, item) =>
        item.status == DownloadStatus.completed ||
        item.status == DownloadStatus.error);
    _downloadsController.add(_downloads);
  }

  static void dispose() {
    _downloadsController.close();
  }
}