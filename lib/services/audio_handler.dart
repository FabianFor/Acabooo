import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

class MyAudioHandler extends BaseAudioHandler with SeekHandler {
  static final MyAudioHandler _instance = MyAudioHandler._internal();
  factory MyAudioHandler() => _instance;
  MyAudioHandler._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  List<File> _playlist = [];
  int _currentIndex = 0;
  File? _currentSong;

  AudioPlayer get audioPlayer => _audioPlayer;
  List<File> get playlist => _playlist;
  File? get currentSong => _currentSong;

  Future<void> initialize() async {
    // Configurar listeners
    _audioPlayer.playbackEventStream.map(_transformEvent).pipe(playbackState);
    _audioPlayer.positionStream.listen((position) {
      // No necesitamos actualizar manualmente la posición
      // Se actualiza automáticamente con _transformEvent
    });

    // Cuando termine la canción, pasar a la siguiente
    _audioPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        skipToNext();
      }
    });
  }

  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_audioPlayer.playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 3],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_audioPlayer.processingState] ?? AudioProcessingState.idle,
      playing: _audioPlayer.playing,
      updatePosition: _audioPlayer.position,
      bufferedPosition: _audioPlayer.bufferedPosition,
      speed: _audioPlayer.speed,
      queueIndex: _currentIndex,
    );
  }

  void setPlaylist(List<File> songs) {
    _playlist = songs;
    _updateQueue();
  }

  void _updateQueue() {
    queue.add(_playlist.map((song) => MediaItem(
      id: song.path,
      album: 'Fabichelo',
      title: _getSongName(song),
      artist: 'Fabichelo',
      duration: Duration.zero, // Se actualizará cuando se cargue
      // Ícono se configura en el AndroidManifest
    )).toList());
  }

  String _getSongName(File song) {
    return song.path.split('/').last
        .replaceAll(RegExp(r'\.(mp3|webm|m4a|wav|aac|ogg)$', caseSensitive: false), '');
  }

  Future<void> playSong(File song) async {
    _currentSong = song;
    _currentIndex = _playlist.indexOf(song);
    
    try {
      await _audioPlayer.setFilePath(song.path);
      
      // Actualizar MediaItem actual con ícono correcto
      mediaItem.add(MediaItem(
        id: song.path,
        album: 'Fabichelo',
        title: _getSongName(song),
        artist: 'Fabichelo',
        duration: _audioPlayer.duration ?? Duration.zero,
        // Ícono de notificación se configura automáticamente
      ));
      
      await play();
    } catch (e) {
      print('Error al reproducir canción: $e');
    }
  }

  @override
  Future<void> play() async {
    try {
      await _audioPlayer.play();
    } catch (e) {
      print('Error en play: $e');
    }
  }

  @override
  Future<void> pause() async {
    try {
      await _audioPlayer.pause();
    } catch (e) {
      print('Error en pause: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _audioPlayer.stop();
      await super.stop();
    } catch (e) {
      print('Error en stop: $e');
    }
  }

  @override
  Future<void> seek(Duration position) async {
    try {
      await _audioPlayer.seek(position);
    } catch (e) {
      print('Error en seek: $e');
    }
  }

  @override
  Future<void> skipToNext() async {
    if (_playlist.isEmpty) return;
    
    _currentIndex = (_currentIndex + 1) % _playlist.length;
    await playSong(_playlist[_currentIndex]);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_playlist.isEmpty) return;
    
    _currentIndex = _currentIndex > 0 ? _currentIndex - 1 : _playlist.length - 1;
    await playSong(_playlist[_currentIndex]);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < _playlist.length) {
      _currentIndex = index;
      await playSong(_playlist[index]);
    }
  }

  Future<void> setVolume(double volume) async {
    await _audioPlayer.setVolume(volume);
  }

  @override
  Future<void> onTaskRemoved() async {
    // Detener el servicio cuando se elimine la app de recientes
    await stop();
  }

  void dispose() {
    _audioPlayer.dispose();
  }
}