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

  // Cache para evitar descargas duplicadas
  static final Set<String> _processingUrls = {};

  static Future<void> addDownload(String url) async {
    try {
      // Validar URL
      if (!_isValidYouTubeUrl(url)) {
        throw Exception('URL no válida. Debe ser un enlace de YouTube válido');
      }

      // Verificar si ya se está descargando esta URL
      if (_processingUrls.contains(url)) {
        throw Exception('Esta URL ya se está descargando');
      }

      if (_downloads.values.any((item) =>
          item.url == url &&
          (item.status == DownloadStatus.preparing || 
           item.status == DownloadStatus.downloading))) {
        throw Exception('Esta URL ya se está descargando');
      }

      final downloadId = DateTime.now().millisecondsSinceEpoch.toString();
      _processingUrls.add(url);

      // Crear item inicial
      final item = DownloadItem(
        id: downloadId,
        url: url,
        filename: 'Iniciando descarga...',
        progress: 0,
        status: DownloadStatus.preparing,
      );

      _downloads[downloadId] = item;
      _notifyListeners();

      // Iniciar descarga en background
      unawaited(_performDownload(downloadId, url));
      
    } catch (e) {
      print('❌ Error agregando descarga: $e');
      rethrow;
    }
  }

  static bool _isValidYouTubeUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    
    return (uri.host.contains('youtube.com') || uri.host.contains('youtu.be')) &&
           (url.contains('/watch?v=') || url.contains('/youtu.be/') || url.contains('/shorts/'));
  }

  static Future<void> _performDownload(String downloadId, String url) async {
    http.Client? client;
    
    try {
      client = http.Client();
      
      print('🌐 Iniciando descarga para: $url');
      
      // PASO 1: Despertar servidor y verificar conectividad
      await _checkServerConnectivity(client, downloadId);
      
      // PASO 2: Enviar URL al servidor
      _updateDownload(downloadId, 
        filename: 'Procesando en servidor...', 
        progress: 10,
        status: DownloadStatus.preparing
      );

      final response = await client.post(
        Uri.parse('${AppConstants.serverUrl}/download'),
        headers: {
          'Content-Type': 'application/json',
          'Connection': 'keep-alive',
          'User-Agent': 'Fabichelo/1.3.0',
        },
        body: jsonEncode({'url': url}),
      ).timeout(
        const Duration(minutes: 10), // Tiempo generoso para procesamiento
        onTimeout: () {
          throw TimeoutException('El servidor tardó demasiado en procesar', const Duration(minutes: 10));
        },
      );

      if (response.statusCode != 200) {
        final errorData = _safeJsonDecode(response.body);
        final error = errorData['error'] ?? 'Error del servidor (${response.statusCode})';
        throw Exception(error);
      }

      final data = _safeJsonDecode(response.body);
      final filename = data['file'] as String? ?? 'archivo_descargado.webm';

      print('✅ Servidor procesó: $filename');

      // PASO 3: Descargar archivo del servidor
      _updateDownload(downloadId, 
        filename: filename, 
        progress: 20,
        status: DownloadStatus.downloading
      );

      final downloadUrl = '${AppConstants.serverUrl}/downloads/$filename';
      await _downloadFile(client, downloadUrl, filename, downloadId);

      // PASO 4: Completado
      _updateDownload(downloadId, 
        filename: filename, 
        progress: 100,
        status: DownloadStatus.completed
      );

      // Recargar lista de música
      await MusicService().loadSongs();
      
      print('✅ Descarga completada: $filename');

    } catch (e) {
      print('❌ Error en descarga $downloadId: $e');
      
      _updateDownload(downloadId,
        status: DownloadStatus.error,
        errorMessage: _getErrorMessage(e),
      );
    } finally {
      _processingUrls.remove(url);
      client?.close();
    }
  }

  static Future<void> _checkServerConnectivity(http.Client client, String downloadId) async {
    try {
      _updateDownload(downloadId, 
        filename: 'Conectando al servidor...', 
        progress: 5,
        status: DownloadStatus.preparing
      );

      final response = await client.get(
        Uri.parse('${AppConstants.serverUrl}/health'),
        headers: {'User-Agent': 'Fabichelo/1.3.0'},
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('Servidor no disponible');
      }

      print('✅ Servidor conectado correctamente');
    } catch (e) {
      print('⚠️ Error verificando servidor: $e');
      // Continuar de todos modos, el servidor puede estar iniciando
    }
  }

  static Map<String, dynamic> _safeJsonDecode(String jsonString) {
    try {
      return jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (e) {
      print('❌ Error decodificando JSON: $e');
      return {'error': 'Respuesta inválida del servidor'};
    }
  }

  static Future<void> _downloadFile(
    http.Client client,
    String downloadUrl,
    String filename,
    String downloadId,
  ) async {
    try {
      // Obtener directorio de música
      final musicDir = await FileUtils.getMusicDirectory();
      final savePath = '${musicDir.path}/$filename';

      print('📥 Descargando: $downloadUrl');

      // Verificar si el archivo ya existe
      final file = File(savePath);
      if (await file.exists()) {
        print('⚠️ Archivo ya existe, sobrescribiendo...');
      }

      // Crear request con headers mejorados
      final request = http.Request('GET', Uri.parse(downloadUrl));
      request.headers.addAll({
        'Connection': 'keep-alive',
        'User-Agent': 'Fabichelo/1.3.0',
        'Accept': '*/*',
        'Accept-Encoding': 'identity', // Evitar compresión para mostrar progreso correcto
      });
      
      final streamedResponse = await client.send(request).timeout(
        const Duration(minutes: 15),
        onTimeout: () {
          throw TimeoutException('Timeout durante la descarga del archivo', const Duration(minutes: 15));
        },
      );
      
      if (streamedResponse.statusCode != 200) {
        throw Exception('Error HTTP ${streamedResponse.statusCode} al descargar archivo');
      }

      // Descargar con progreso
      final List<int> bytes = [];
      int downloaded = 0;
      final int total = streamedResponse.contentLength ?? 0;
      int lastProgressUpdate = 20;

      await for (final chunk in streamedResponse.stream) {
        bytes.addAll(chunk);
        downloaded += chunk.length;
        
        if (total > 0) {
          final progress = ((downloaded / total) * 80).round() + 20; // 20-100%
          
          // Actualizar progreso cada 5%
          if (progress - lastProgressUpdate >= 5) {
            lastProgressUpdate = progress;
            _updateDownload(downloadId, 
              progress: progress,
              status: DownloadStatus.downloading
            );
          }
        } else {
          // Sin información de tamaño, actualizar cada chunk significativo
          if (bytes.length > (lastProgressUpdate - 20) * 50000) { // ~50KB por %
            lastProgressUpdate = (20 + (bytes.length / 50000)).round().clamp(20, 95);
            _updateDownload(downloadId, 
              progress: lastProgressUpdate,
              status: DownloadStatus.downloading
            );
          }
        }
      }

      // Guardar archivo
      await file.writeAsBytes(bytes);
      
      // Verificar que se guardó correctamente
      if (await file.exists() && await file.length() > 0) {
        final fileSize = await file.length();
        print('✅ Archivo guardado: $savePath (${(fileSize / 1024 / 1024).toStringAsFixed(1)} MB)');
      } else {
        throw Exception('El archivo no se guardó correctamente');
      }

    } catch (e) {
      print('❌ Error descargando archivo: $e');
      rethrow;
    }
  }

  static String _getErrorMessage(dynamic error) {
    final errorStr = error.toString();
    
    if (error is TimeoutException) {
      return 'El servidor está iniciando, intenta en 1-2 minutos';
    } else if (errorStr.contains('SocketException') || errorStr.contains('NetworkException')) {
      return 'Sin conexión a internet';
    } else if (errorStr.contains('HandshakeException') || errorStr.contains('TlsException')) {
      return 'Error de conexión SSL';
    } else if (errorStr.contains('404')) {
      return 'Archivo no encontrado en el servidor';
    } else if (errorStr.contains('403')) {
      return 'Sin permisos para descargar';
    } else if (errorStr.contains('500') || errorStr.contains('502') || errorStr.contains('503')) {
      return 'Error interno del servidor';
    } else if (errorStr.contains('URL no válida')) {
      return 'URL de YouTube no válida';
    } else if (errorStr.contains('ya se está descargando')) {
      return 'Esta URL ya se está descargando';
    } else {
      // Limitar longitud del mensaje de error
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
      _notifyListeners();
    }
  }

  static void _notifyListeners() {
    if (!_downloadsController.isClosed) {
      _downloadsController.add(_downloads);
    }
  }

  static void removeDownload(String downloadId) {
    final item = _downloads[downloadId];
    if (item != null) {
      _processingUrls.remove(item.url);
      _downloads.remove(downloadId);
      _notifyListeners();
    }
  }

  static void clearCompleted() {
    final toRemove = <String>[];
    
    _downloads.forEach((key, item) {
      if (item.status == DownloadStatus.completed ||
          item.status == DownloadStatus.error) {
        toRemove.add(key);
        _processingUrls.remove(item.url);
      }
    });

    for (final key in toRemove) {
      _downloads.remove(key);
    }
    
    _notifyListeners();
  }

  static void dispose() {
    if (!_downloadsController.isClosed) {
      _downloadsController.close();
    }
    _processingUrls.clear();
  }

  // Método para reintentar descarga fallida
  static Future<void> retryDownload(String downloadId) async {
    final item = _downloads[downloadId];
    if (item != null && item.status == DownloadStatus.error) {
      // Remover de la lista y volver a intentar
      _downloads.remove(downloadId);
      _notifyListeners();
      
      await addDownload(item.url);
    }
  }
}