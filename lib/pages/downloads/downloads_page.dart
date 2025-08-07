import 'package:flutter/material.dart';
import '../../services/download_service.dart';
import '../../models/download_item.dart';
import '../../widgets/download_item_widget.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({Key? key}) : super(key: key);

  @override
  _DownloadsPageState createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  final TextEditingController _urlController = TextEditingController();
  bool _isDownloading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Gestor de Descargas'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.clear_all),
            onPressed: () => DownloadService.clearCompleted(),
            tooltip: 'Limpiar completadas',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextField(
                      controller: _urlController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Pega el link de YouTube',
                        labelStyle: const TextStyle(color: Colors.grey),
                        prefixIcon: const Icon(Icons.link, color: Colors.grey),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Colors.grey),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Colors.green),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _isDownloading ? null : _addDownload,
                      icon: _isDownloading 
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.cloud_download),
                      label: Text(_isDownloading ? 'Descargando...' : 'Descargar'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'El servidor procesará el audio y lo guardará localmente',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<Map<String, DownloadItem>>(
              stream: DownloadService.downloadsStream,
              builder: (context, snapshot) {
                final downloads = snapshot.data ?? {};
                final downloadsList = downloads.values.toList()
                  ..sort((a, b) => b.id.compareTo(a.id)); // Más recientes primero
                
                if (downloadsList.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.download_outlined, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text(
                          'No hay descargas',
                          style: TextStyle(color: Colors.grey, fontSize: 18),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Agrega un enlace de YouTube para empezar',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: downloadsList.length,
                  itemBuilder: (context, index) {
                    final item = downloadsList[index];
                    return DownloadItemWidget(
                      item: item,
                      onRemove: () => DownloadService.removeDownload(item.id),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addDownload() async {
    final url = _urlController.text.trim();
    
    // Validar URL
    if (url.isEmpty) {
      _showMessage('Por favor ingresa una URL', isError: true);
      return;
    }
    
    if (!url.contains('youtube.com') && !url.contains('youtu.be')) {
      _showMessage('URL no válida. Debe ser un enlace de YouTube', isError: true);
      return;
    }

    setState(() => _isDownloading = true);

    try {
      await DownloadService.addDownload(url);
      _urlController.clear();
      _showMessage('Descarga iniciada. El servidor está procesando...');
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    } finally {
      setState(() => _isDownloading = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }
}