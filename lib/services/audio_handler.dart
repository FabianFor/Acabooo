import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

class MusicAudioHandler extends BaseAudioHandler with SeekHandler {
  static MusicAudioHandler? _instance;
  static MusicAudioHandler get instance {
    _instance ??= MusicAudioHandler._internal();
    return _instance!;
  }
  MusicAudioHandler._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  List<File> _playlist = [];
  int _currentIndex = 0;
  File? _currentSong;

  // Getters
  AudioPlayer get audioPlayer => _audioPlayer;
  List<File> get playlist => _playlist;
  File? get currentSong => _currentSong;

  Future<void> initialize() async {
    try {
      print('🎧 Inicializando AudioHandler...');
      
      // Configurar estado inicial del playback
      playbackState.add(PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          MediaControl.play,
          MediaControl.stop,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 3],
        processingState: AudioProcessingState.idle,
        playing: false,
        updatePosition: Duration.zero,
        speed: 1.0,
        queueIndex: 0,
      ));
      
      // Configurar listeners del reproductor
      _audioPlayer.playbackEventStream.map(_transformEvent).pipe(playbackState);
      
      // Listener para cambios de estado
      _audioPlayer.playerStateStream.listen((state) {
        print('🎵 Estado del reproductor: ${state.processingState} - Playing: ${state.playing}');
        if (state.processingState == ProcessingState.completed && !state.playing) {
          if (_playlist.isNotEmpty && _currentIndex < _playlist.length - 1) {
            print('🎵 Canción terminada, pasando a la siguiente...');
            skipToNext();
          }
        }
      });

      print('✅ AudioHandler inicializado correctamente');
    } catch (e) {
      print('❌ Error inicializando AudioHandler: $e');
      rethrow;
    }
  }

  PlaybackState _transformEvent(PlaybackEvent event) {
    final playing = _audioPlayer.playing;
    
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 3],
      processingState: _mapProcessingState(_audioPlayer.processingState),
      playing: playing,
      updatePosition: _audioPlayer.position,
      bufferedPosition: _audioPlayer.bufferedPosition,
      speed: _audioPlayer.speed,
      queueIndex: _currentIndex,
    );
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  // Gestión de playlist
  void setPlaylist(List<File> songs) {
    _playlist = songs;
    _updateQueue();
    print('🎵 Playlist actualizada: ${_playlist.length} canciones');
  }

  void _updateQueue() {
    final queueItems = _playlist.map((song) => MediaItem(
      id: song.path,
      album: 'Fabichelo Music',
      title: _getSongName(song),
      artist: 'Fabichelo',
      duration: Duration.zero,
      artUri: null,
    )).toList();
    
    queue.add(queueItems);
    print('🎵 Queue actualizada con ${queueItems.length} elementos');
  }

  String _getSongName(File song) {
    try {
      final filename = song.path.split('/').last;
      return filename.replaceAll(RegExp(r'\.(mp3|webm|m4a|wav|aac|ogg|flac)$', caseSensitive: false), '');
    } catch (e) {
      return 'Canción sin nombre';
    }
  }

  // Métodos de reproducción
  Future<void> playSong(File song) async {
    try {
      print('🎵 Intentando reproducir: ${song.path}');
      
      if (!await song.exists()) {
        throw Exception('El archivo no existe: ${song.path}');
      }

      if (!_playlist.contains(song)) {
        print('🎵 Agregando canción a playlist...');
        _playlist.add(song);
        _updateQueue();
      }

      _currentSong = song;
      _currentIndex = _playlist.indexOf(song);
      
      print('🎵 Configurando archivo de audio...');
      await _audioPlayer.setFilePath(song.path);
      
      // Actualizar MediaItem ANTES de reproducir
      final mediaItem = MediaItem(
        id: song.path,
        album: 'Fabichelo Music',
        title: _getSongName(song),
        artist: 'Fabichelo',
        duration: _audioPlayer.duration ?? Duration.zero,
        artUri: null,
        extras: {
          'filePath': song.path,
        },
      );
      
      this.mediaItem.add(mediaItem);
      print('🎵 MediaItem configurado: ${mediaItem.title}');
      
      // Iniciar reproducción
      await play();
      
      print('✅ Reproduciendo: ${_getSongName(song)}');
      
    } catch (e) {
      print('❌ Error reproduciendo canción: $e');
      // Actualizar estado de error
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
      ));
      rethrow;
    }
  }

  @override
  Future<void> play() async {
    try {
      print('🎵 Iniciando reproducción...');
      await _audioPlayer.play();
      
      // Forzar actualización del estado
      playbackState.add(playbackState.value.copyWith(
        playing: true,
        processingState: AudioProcessingState.ready,
      ));
      
      print('✅ Reproducción iniciada');
    } catch (e) {
      print('❌ Error en play(): $e');
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
      ));
    }
  }

  @override
  Future<void> pause() async {
    try {
      print('⏸️ Pausando reproducción...');
      await _audioPlayer.pause();
      
      // Forzar actualización del estado
      playbackState.add(playbackState.value.copyWith(
        playing: false,
      ));
      
      print('⏸️ Reproducción pausada');
    } catch (e) {
      print('❌ Error en pause(): $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      print('⏹️ Deteniendo reproducción...');
      await _audioPlayer.stop();
      _currentSong = null;
      mediaItem.add(null);
      
      playbackState.add(playbackState.value.copyWith(
        playing: false,
        processingState: AudioProcessingState.idle,
        updatePosition: Duration.zero,
      ));
      
      await super.stop();
      print('⏹️ Reproducción detenida');
    } catch (e) {
      print('❌ Error en stop(): $e');
    }
  }

  @override
  Future<void> seek(Duration position) async {
    try {
      print('⏭️ Buscando posición: ${position.inSeconds}s');
      await _audioPlayer.seek(position);
    } catch (e) {
      print('❌ Error en seek(): $e');
    }
  }

  @override
  Future<void> skipToNext() async {
    if (_playlist.isEmpty) {
      print('⚠️ No hay playlist para siguiente canción');
      return;
    }
    
    try {
      print('⏭️ Saltando a siguiente canción...');
      _currentIndex = (_currentIndex + 1) % _playlist.length;
      await playSong(_playlist[_currentIndex]);
    } catch (e) {
      print('❌ Error en skipToNext(): $e');
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_playlist.isEmpty) {
      print('⚠️ No hay playlist para canción anterior');
      return;
    }
    
    try {
      print('⏮️ Saltando a canción anterior...');
      _currentIndex = _currentIndex > 0 ? _currentIndex - 1 : _playlist.length - 1;
      await playSong(_playlist[_currentIndex]);
    } catch (e) {
      print('❌ Error en skipToPrevious(): $e');
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < _playlist.length) {
      try {
        print('🎵 Saltando al índice $index');
        _currentIndex = index;
        await playSong(_playlist[index]);
      } catch (e) {
        print('❌ Error en skipToQueueItem(): $e');
      }
    }
  }

  Future<void> setVolume(double volume) async {
    try {
      await _audioPlayer.setVolume(volume.clamp(0.0, 1.0));
      print('🔊 Volumen configurado: ${(volume * 100).round()}%');
    } catch (e) {
      print('❌ Error configurando volumen: $e');
    }
  }

  @override
  Future<void> onTaskRemoved() async {
    try {
      print('📱 App removida de recientes');
      // NO detener la música cuando se elimine la app de recientes
      // Solo pausar si está configurado así
      if (_audioPlayer.playing) {
        print('🎵 Manteniendo música en segundo plano...');
        // Mantener reproduciendo
      }
    } catch (e) {
      print('❌ Error en onTaskRemoved(): $e');
    }
  }

  void dispose() {
    try {
      print('🔄 Disposing AudioHandler...');
      _audioPlayer.dispose();
    } catch (e) {
      print('❌ Error disposing AudioHandler: $e');
    }
  }

  // Método para debugging - verificar estado
  void debugStatus() {
    print('🔍 DEBUG AudioHandler Status:');
    print('  - Playlist: ${_playlist.length} canciones');
    print('  - Current song: ${_currentSong?.path ?? 'null'}');
    print('  - Current index: $_currentIndex');
    print('  - Is playing: ${_audioPlayer.playing}');
    print('  - Processing state: ${_audioPlayer.processingState}');
    print('  - MediaItem: ${mediaItem.value?.title ?? 'null'}');
  }
}