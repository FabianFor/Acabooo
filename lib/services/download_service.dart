import 'dart:async';
import 'package:flutter_background_service/flutter_background_service.dart';
import '../models/download_item.dart';
import 'music_service.dart';

class DownloadService {
  static final Map<String, DownloadItem> _downloads = {};
  static final StreamController<Map<String, DownloadItem>> _downloadsController =
      StreamController<Map<String, DownloadItem>>.broadcast();

  static Stream<Map<String, DownloadItem>> get downloadsStream => _downloadsController.stream;
  static Map<String, DownloadItem> get downloads => _downloads;
  static List<DownloadItem> get downloadsList => _downloads.values.toList();

  static FlutterBackgroundService? _service;
  static bool _isInitialized = false;

  static Future<void> initialize() async {
    if (_isInitialized) return;

    _service = FlutterBackgroundService();
    if (await _service!.isRunning()) {
      _setupServiceListeners();
      _isInitialized = true;
    }
  }

  static void _setupServiceListeners() {
    _service!.on('downloadProgress').listen((event) {
      final downloadId = event!['downloadId'] as String;
      final progress = event['progress'] as int;
      final status = event['status'] as String;
      final filename = event['filename'] as String;

      _updateDownload(
        downloadId,
        filename: filename,
        progress: progress,
        status: _stringToStatus(status),
      );
    });

    _service!.on('downloadCompleted').listen((event) {
      final downloadId = event!['downloadId'] as String;
      final filename = event['filename'] as String;

      _updateDownload(
        downloadId,
        filename: filename,
        progress: 100,
        status: DownloadStatus.completed,
      );

      MusicService().loadSongs();
    });

    _service!.on('downloadError').listen((event) {
      final downloadId = event!['downloadId'] as String;
      final error = event['error'] as String;

      _updateDownload(
        downloadId,
        status: DownloadStatus.error,
        errorMessage: error,
      );
    });
  }

  static DownloadStatus _stringToStatus(String status) {
    switch (status) {
      case 'preparing':
        return DownloadStatus.preparing;
      case 'downloading':
        return DownloadStatus.downloading;
      case 'completed':
        return DownloadStatus.completed;
      case 'error':
        return DownloadStatus.error;
      default:
        return DownloadStatus.preparing;
    }
  }

  /// ✅ Actualizado: incluye mejor mensaje y logs
  static Future<void> addDownload(String url) async {
    await initialize();

    final downloadId = DateTime.now().millisecondsSinceEpoch.toString();

    // ⚠️ Verificar si ya se está descargando
    if (_downloads.values.any((item) =>
        item.url == url &&
        (item.status == DownloadStatus.preparing || item.status == DownloadStatus.downloading))) {
      throw Exception('Esta URL ya se está descargando');
    }

    final item = DownloadItem(
      id: downloadId,
      url: url,
      filename: 'Despertando servidor...',
      progress: 0,
      status: DownloadStatus.preparing,
    );

    _downloads[downloadId] = item;
    _downloadsController.add(_downloads);

    // 🚀 Iniciar la descarga desde el servicio en segundo plano
    _service!.invoke('startDownload', {
      'url': url,
      'downloadId': downloadId,
    });

    print('🌐 Descarga iniciada: $downloadId');
    print('⚠️ NOTA: El servidor puede tardar 1-2 minutos en despertar la primera vez');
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
