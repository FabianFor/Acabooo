import 'package:flutter/material.dart';
import '../models/download_item.dart';

class DownloadItemWidget extends StatelessWidget {
  final DownloadItem item;
  final VoidCallback onRemove;

  const DownloadItemWidget({
    Key? key,
    required this.item,
    required this.onRemove,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.filename,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _buildStatusIcon(),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: onRemove,
                  tooltip: 'Eliminar',
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusIcon() {
    switch (item.status) {
      case DownloadStatus.completed:
        return const Icon(Icons.check_circle, color: Colors.green);
      case DownloadStatus.error:
        return const Icon(Icons.error, color: Colors.red);
      case DownloadStatus.downloading:
        return const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
          ),
        );
      case DownloadStatus.preparing:
        return const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
          ),
        );
    }
  }

  Widget _buildProgressIndicator() {
    switch (item.status) {
      case DownloadStatus.preparing:
        return Column(
          children: [
            LinearProgressIndicator(
              backgroundColor: Colors.grey[700],
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.orange),
            ),
            const SizedBox(height: 4),
            Text(
              '${item.progress}% - ${item.filename.contains('Despertando') ? 'Despertando servidor...' : 'Preparando...'}',
              style: const TextStyle(color: Colors.orange, fontSize: 12),
            ),
          ],
        );
      case DownloadStatus.downloading:
        return Column(
          children: [
            LinearProgressIndicator(
              value: item.progress > 0 ? item.progress / 100 : null,
              backgroundColor: Colors.grey[700],
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
            ),
            const SizedBox(height: 4),
            Text(
              '${item.progress}% - Descargando del servidor...',
              style: const TextStyle(color: Colors.green, fontSize: 12),
            ),
          ],
        );
      case DownloadStatus.error:
        return Text(
          'Error: ${item.errorMessage ?? "Error desconocido"}',
          style: const TextStyle(color: Colors.red, fontSize: 12),
        );
      case DownloadStatus.completed:
        return const Text(
          'Descarga completada ✓ - Guardado localmente',
          style: TextStyle(color: Colors.green, fontSize: 12),
        );
    }
  }
}