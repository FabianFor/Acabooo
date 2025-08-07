import 'package:flutter/material.dart';
import 'dart:io';
import '../services/music_service.dart';
import 'package:just_audio/just_audio.dart'; // Importar para ProcessingState

class MiniPlayer extends StatelessWidget {
  final MusicService musicService;
  final VoidCallback onTap;

  const MiniPlayer({
    Key? key,
    required this.musicService,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 72,
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Column(
          children: [
            // Barra de progreso muy delgada en la parte superior
            _buildProgressBar(),
            
            // Contenido principal del mini player
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: StreamBuilder<File?>(
                  stream: musicService.currentSongStream,
                  initialData: musicService.getCurrentSong(),
                  builder: (context, snapshot) {
                    final currentSong = snapshot.data ?? musicService.getCurrentSong();
                    
                    if (currentSong == null) return const SizedBox.shrink();
                    
                    return Row(
                      children: [
                        // Artwork/Icono
                        _buildArtwork(),
                        
                        const SizedBox(width: 12),
                        
                        // Información de la canción
                        _buildSongInfo(currentSong),
                        
                        // Controles de reproducción
                        _buildPlaybackControls(),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    try {
      return StreamBuilder<Duration>(
        stream: musicService.audioPlayer.positionStream,
        builder: (context, positionSnapshot) {
          return StreamBuilder<Duration?>(
            stream: musicService.audioPlayer.durationStream,
            builder: (context, durationSnapshot) {
              final position = positionSnapshot.data ?? Duration.zero;
              final duration = durationSnapshot.data ?? Duration.zero;
              
              double progress = 0.0;
              if (duration.inMilliseconds > 0) {
                progress = position.inMilliseconds / duration.inMilliseconds;
              }
              
              return Container(
                height: 2,
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.grey[700],
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
                ),
              );
            },
          );
        },
      );
    } catch (e) {
      print('Error en progress bar: $e');
      return Container(
        height: 2,
        color: Colors.grey[700],
      );
    }
  }

  Widget _buildArtwork() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.green, Colors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Icon(
            Icons.music_note,
            color: Colors.white,
            size: 24,
          ),
          // Indicador de estado de reproducción
          StreamBuilder<bool>(
            stream: musicService.audioPlayer.playingStream,
            builder: (context, snapshot) {
              final isPlaying = snapshot.data ?? false;
              
              if (isPlaying) {
                return Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow,
                      color: Colors.green,
                      size: 8,
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSongInfo(File currentSong) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            musicService.getSongName(currentSong),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const Text(
                'Fabichelo',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              // Mostrar tiempo actual/total
              _buildTimeDisplay(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeDisplay() {
    try {
      return StreamBuilder<Duration>(
        stream: musicService.audioPlayer.positionStream,
        builder: (context, positionSnapshot) {
          return StreamBuilder<Duration?>(
            stream: musicService.audioPlayer.durationStream,
            builder: (context, durationSnapshot) {
              final position = positionSnapshot.data ?? Duration.zero;
              final duration = durationSnapshot.data;
              
              if (duration != null && duration.inSeconds > 0) {
                return Text(
                  '${_formatDuration(position)} / ${_formatDuration(duration)}',
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 11,
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          );
        },
      );
    } catch (e) {
      return const SizedBox.shrink();
    }
  }

  Widget _buildPlaybackControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Botón anterior
        _buildControlButton(
          icon: Icons.skip_previous,
          onPressed: () {
            try {
              musicService.playPrevious();
            } catch (e) {
              print('Error en playPrevious: $e');
            }
          },
          size: 28,
        ),
        
        const SizedBox(width: 8),
        
        // Botón play/pause principal - CORREGIDO
        StreamBuilder<bool>(
          stream: musicService.audioPlayer.playingStream,
          builder: (context, playingSnapshot) {
            final isPlaying = playingSnapshot.data ?? false;
            
            // Usar playerStateStream en lugar de processingStateStream
            return StreamBuilder<PlayerState>(
              stream: musicService.audioPlayer.playerStateStream,
              builder: (context, playerStateSnapshot) {
                final playerState = playerStateSnapshot.data;
                final isLoading = playerState?.processingState == ProcessingState.loading ||
                                playerState?.processingState == ProcessingState.buffering;
                
                return _buildControlButton(
                  icon: isLoading 
                      ? Icons.hourglass_empty 
                      : (isPlaying ? Icons.pause : Icons.play_arrow),
                  onPressed: isLoading ? null : () {
                    try {
                      musicService.pauseResume();
                    } catch (e) {
                      print('Error en pauseResume: $e');
                    }
                  },
                  size: 32,
                  isPrimary: true,
                  isLoading: isLoading,
                );
              },
            );
          },
        ),
        
        const SizedBox(width: 8),
        
        // Botón siguiente
        _buildControlButton(
          icon: Icons.skip_next,
          onPressed: () {
            try {
              musicService.playNext();
            } catch (e) {
              print('Error en playNext: $e');
            }
          },
          size: 28,
        ),
        
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required VoidCallback? onPressed,
    required double size,
    bool isPrimary = false,
    bool isLoading = false,
  }) {
    return Container(
      width: size + 8,
      height: size + 8,
      decoration: BoxDecoration(
        color: isPrimary 
            ? Colors.green.withOpacity(0.2)
            : Colors.transparent,
        shape: BoxShape.circle,
        border: isPrimary 
            ? Border.all(color: Colors.green.withOpacity(0.3))
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(size / 2 + 4),
          onTap: onPressed,
          child: Container(
            alignment: Alignment.center,
            child: isLoading
                ? SizedBox(
                    width: size * 0.6,
                    height: size * 0.6,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                    ),
                  )
                : Icon(
                    icon,
                    size: size,
                    color: isPrimary ? Colors.green : Colors.white,
                  ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = duration.inHours;
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}