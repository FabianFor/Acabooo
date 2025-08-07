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
            if (item.status == DownloadStatus.downloading ||
                item.status == DownloadStatus.preparing) ...[
              const SizedBox(height: 4),
              const Text(
                'Descarga en segundo plano activa',
                style: TextStyle(color: Colors.blue, fontSize: 11),
              ),
            ],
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
      case DownloadStatus.downloading:
        return Column(
          children: [
            LinearProgressIndicator(
              value: item.progress / 100,
              backgroundColor: Colors.grey[700],
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
            ),
            const SizedBox(height: 4),
            Text(
              '${item.progress}% - Descargando en segundo plano',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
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
          'Descarga completada ✓',
          style: TextStyle(color: Colors.green, fontSize: 12),
        );
      case DownloadStatus.preparing:
        return const Text(
          'Preparando descarga en segundo plano...',
          style: TextStyle(color: Colors.orange, fontSize: 12),
        );
    }
  }
}