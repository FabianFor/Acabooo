import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../utils/file_utils.dart';
import 'notification_service.dart';

class BackgroundServiceConfig {
  static Future<void> initialize() async {
    final service = FlutterBackgroundService();
    
    await NotificationService.initialize();

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: true,
        isForegroundMode: true,
        notificationChannelId: AppConstants.notificationChannelId,
        initialNotificationTitle: 'Fabichelo',
        initialNotificationContent: 'Servicio de descarga iniciado',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: true,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  service.on('startDownload').listen((event) async {
    final url = event!['url'] as String;
    final downloadId = event['downloadId'] as String;
    
    print('🌐 Servicio: Iniciando descarga $downloadId');
    
    try {
      // Mostrar notificación inicial
      try {
        await NotificationService.showDownloadProgress(
          id: downloadId.hashCode,
          title: 'Descargando música',
          body: 'Preparando descarga...',
          showProgress: true,
          progress: 0,
        );
      } catch (e) {
        print('⚠️ Error mostrando notificación: $e');
      }

      await _performDownload(url, downloadId, service);
      
    } catch (e) {
      print('❌ Servicio: Error en descarga $downloadId: $e');
      
      // Notificar error al UI
      service.invoke('downloadError', {
        'downloadId': downloadId,
        'error': e.toString(),
      });
      
      // Mostrar notificación de error
      try {
        await NotificationService.showErrorDownload(
          id: downloadId.hashCode,
          message: 'Error: ${_getErrorMessage(e)}',
        );
      } catch (notifError) {
        print('⚠️ Error mostrando notificación de error: $notifError');
      }
    }
  });

  service.on('stopService').listen((event) {
    service.stopSelf();
  });
}

String _getErrorMessage(dynamic error) {
  if (error.toString().contains('TimeoutException')) {
    return 'El servidor está iniciando, intenta de nuevo en 1 minuto';
  } else if (error.toString().contains('SocketException')) {
    return 'Sin conexión a internet';
  } else if (error.toString().contains('HandshakeException')) {
    return 'Error de conexión SSL';
  } else {
    return 'Error de descarga';
  }
}

Future<void> _performDownload(
  String url, 
  String downloadId, 
  ServiceInstance service,
) async {
  http.Client? client;
  
  try {
    // Notificar progreso inicial
    service.invoke('downloadProgress', {
      'downloadId': downloadId,
      'progress': 0,
      'status': 'preparing',
      'filename': 'Despertando servidor...',
    });

    print('🌐 Despertando servidor...');
    
    // Cliente HTTP con configuración optimizada
    client = http.Client();
    
    // PASO 1: Despertar el servidor con timeout más largo
    print('📡 Enviando solicitud al servidor...');
    
    final response = await client.post(
      Uri.parse('${AppConstants.serverUrl}/download'),
      headers: {
        'Content-Type': 'application/json',
        'Connection': 'keep-alive',
        'User-Agent': 'Fabichelo/1.0',
      },
      body: jsonEncode({'url': url}),
    ).timeout(
      const Duration(minutes: 8), // Timeout más largo para despertar servidor
      onTimeout: () {
        throw Exception('El servidor está tardando mucho en responder. Intenta de nuevo en 1-2 minutos.');
      },
    );

    print('📡 Respuesta del servidor: ${response.statusCode}');

    if (response.statusCode != 200) {
      final errorData = jsonDecode(response.body);
      final error = errorData['error'] ?? 'Error del servidor (${response.statusCode})';
      throw Exception(error);
    }

    final data = jsonDecode(response.body);
    final filename = data['file'] as String;
    final downloadUrl = '${AppConstants.serverUrl}/downloads/$filename';

    print('📥 Archivo listo: $filename');

    // Actualizar progreso
    service.invoke('downloadProgress', {
      'downloadId': downloadId,
      'progress': 10,
      'status': 'downloading',
      'filename': filename,
    });

    // PASO 2: Obtener directorio de música
    final Directory musicDir = await FileUtils.getMusicDirectory();
    final String savePath = '${musicDir.path}/$filename';

    print('📥 Descargando desde: $downloadUrl');
    
    // PASO 3: Descargar archivo con reintentos
    await _downloadFileWithRetry(
      client: client,
      url: downloadUrl,
      savePath: savePath,
      filename: filename,
      downloadId: downloadId,
      service: service,
    );

    // PASO 4: Verificar descarga
    final file = File(savePath);
    if (await file.exists() && await file.length() > 0) {
      print('✅ Descarga completada: $filename (${await file.length()} bytes)');
      
      // Notificar completado
      service.invoke('downloadCompleted', {
        'downloadId': downloadId,
        'filename': filename,
        'path': savePath,
      });

      // Mostrar notificación de éxito
      try {
        await NotificationService.showCompletedDownload(
          id: downloadId.hashCode,
          filename: filename,
        );
      } catch (e) {
        print('⚠️ Error mostrando notificación de éxito: $e');
      }
    } else {
      throw Exception('El archivo no se descargó correctamente');
    }

  } catch (e) {
    print('❌ Error detallado en descarga: $e');
    rethrow;
  } finally {
    client?.close();
  }
}

Future<void> _downloadFileWithRetry({
  required http.Client client,
  required String url,
  required String savePath,
  required String filename,
  required String downloadId,
  required ServiceInstance service,
  int maxRetries = 3,
}) async {
  Exception? lastError;
  
  for (int attempt = 1; attempt <= maxRetries; attempt++) {
    try {
      print('📥 Intento de descarga $attempt/$maxRetries');
      
      final request = http.Request('GET', Uri.parse(url));
      request.headers.addAll({
        'Connection': 'keep-alive',
        'User-Agent': 'Fabichelo/1.0',
      });
      
      final streamedResponse = await client.send(request).timeout(
        const Duration(minutes: 10), // Timeout para la descarga
        onTimeout: () {
          throw Exception('Timeout durante la descarga del archivo');
        },
      );
      
      if (streamedResponse.statusCode != 200) {
        throw Exception('Error HTTP ${streamedResponse.statusCode} al descargar');
      }

      // Descargar con progreso
      final List<int> bytes = [];
      int downloaded = 0;
      final int total = streamedResponse.contentLength ?? 0;
      int lastProgressUpdate = 0;

      await for (final chunk in streamedResponse.stream) {
        bytes.addAll(chunk);
        downloaded += chunk.length;
        
        if (total > 0) {
          final progress = ((downloaded / total) * 90).round() + 10; // 10-100%
          
          // Actualizar progreso cada 10% para reducir overhead
          if (progress - lastProgressUpdate >= 10) {
            lastProgressUpdate = progress;
            
            service.invoke('downloadProgress', {
              'downloadId': downloadId,
              'progress': progress,
              'status': 'downloading',
              'filename': filename,
            });

            // Actualizar notificación
            try {
              await NotificationService.showDownloadProgress(
                id: downloadId.hashCode,
                title: 'Descargando: $filename',
                body: '$progress% completado (${_formatBytes(downloaded)}/${_formatBytes(total)})',
                showProgress: true,
                progress: progress,
              );
            } catch (e) {
              print('⚠️ Error actualizando notificación: $e');
            }
          }
        } else {
          // Sin tamaño conocido, mostrar bytes descargados
          if (downloaded % (512 * 1024) == 0) { // Cada 512KB
            service.invoke('downloadProgress', {
              'downloadId': downloadId,
              'progress': 50,
              'status': 'downloading',
              'filename': '$filename (${_formatBytes(downloaded)})',
            });
          }
        }
      }

      // Guardar archivo
      final file = File(savePath);
      await file.writeAsBytes(bytes);
      
      print('✅ Descarga exitosa en intento $attempt');
      return; // Éxito, salir del bucle
      
    } catch (e) {
      lastError = e is Exception ? e : Exception(e.toString());
      print('❌ Intento $attempt fallido: $e');
      
      if (attempt < maxRetries) {
        print('🔄 Reintentando en 5 segundos...');
        await Future.delayed(const Duration(seconds: 5));
      }
    }
  }
  
  // Si llegamos aquí, todos los intentos fallaron
  throw lastError ?? Exception('Error desconocido en descarga');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '${bytes} B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  return true;
}