import 'package:flutter/material.dart';
import 'dart:io';
import '../../services/music_service.dart';

class MusicPage extends StatelessWidget {
  final MusicService musicService;

  const MusicPage({Key? key, required this.musicService}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Mi Música'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => musicService.loadSongs(),
            tooltip: 'Actualizar lista',
          ),
        ],
      ),
      body: StreamBuilder<List<File>>(
        stream: musicService.songsStream,
        initialData: musicService.getCurrentSongs(),
        builder: (context, snapshot) {
          final songs = snapshot.data ?? musicService.getCurrentSongs();
          
          if (songs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.music_off, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No hay canciones',
                    style: TextStyle(color: Colors.grey, fontSize: 18),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Ve a la pestaña "Descargas" para\nagregar música desde YouTube',
                    style: TextStyle(color: Colors.grey),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: songs.length,
            itemBuilder: (context, index) {
              final song = songs[index];
              return StreamBuilder<File?>(
                stream: musicService.currentSongStream,
                initialData: musicService.getCurrentSong(),
                builder: (context, currentSnapshot) {
                  final currentSong = currentSnapshot.data ?? musicService.getCurrentSong();
                  final isCurrent = currentSong?.path == song.path;
                  final songName = musicService.getSongName(song);

                  return ListTile(
                    tileColor: isCurrent ? Colors.green.withOpacity(0.1) : null,
                    leading: Icon(
                      isCurrent ? Icons.volume_up : Icons.music_note,
                      color: isCurrent ? Colors.green : Colors.white,
                    ),
                    title: Text(
                      songName,
                      style: TextStyle(
                        color: isCurrent ? Colors.green : Colors.white,
                        fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(
                      '${(song.lengthSync() / (1024 * 1024)).toStringAsFixed(1)} MB',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    onTap: () {
                      musicService.playSong(song);
                    },
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _showDeleteDialog(context, song),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, File song) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF21262D),
        title: const Text('Eliminar canción', style: TextStyle(color: Colors.white)),
        content: Text(
          '¿Estás seguro de que quieres eliminar "${musicService.getSongName(song)}"?',
          style: const TextStyle(color: Colors.grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await musicService.deleteSong(song);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Canción eliminada'),
                  backgroundColor: Colors.green,
                ),
              );
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}