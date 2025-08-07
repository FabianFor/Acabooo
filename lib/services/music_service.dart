import 'dart:async';
import 'dart:io';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:audio_service/audio_service.dart';
import '../utils/file_utils.dart';
import 'audio_handler.dart';

class MusicService {
  static final MusicService _instance = MusicService._internal();
  factory MusicService() => _instance;
  MusicService._internal();

  MyAudioHandler? _audioHandler;
  AudioPlayer? _fallbackPlayer;
  List<File> _songs = [];
  File? _currentSong;
  bool _isInitialized = false;
  bool _useAudioService = false;
  
  final _songsController = StreamController<List<File>>.broadcast();
  final _currentSongController = StreamController<File?>.broadcast();
  
  Stream<List<File>> get songsStream => _songsController.stream;
  Stream<File?> get currentSongStream => _currentSongController.stream;
  
  List<File> getCurrentSongs() => _songs;
  File? getCurrentSong() => _currentSong;
  
  List<File> get songs => _songs;
  File? get currentSong => _currentSong;
  AudioPlayer get audioPlayer => 
    _useAudioService ? (_audioHandler?.audioPlayer ?? _getFallbackPlayer()) : _getFallbackPlayer();

  AudioPlayer _getFallbackPlayer() {
    _fallbackPlayer ??= AudioPlayer();
    return _fallbackPlayer!;
  }

  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      print('🎵 Inicializando MusicService...');
      
      await _requestPermissions();
      
      // Intentar inicializar AudioService primero
      await _initializeAudioService();
      
      // Si falló AudioService, usar reproductor simple
      if (!_useAudioService) {
        _initializeFallbackPlayer();
      }
      
      await loadSongs();
      _isInitialized = true;
      print('✅ MusicService inicializado');
      
    } catch (e) {
      print('❌ Error crítico en MusicService.initialize(): $e');
      // Intentar con reproductor básico
      _initializeFallbackPlayer();
      await loadSongs();
      _isInitialized = true;
    }
  }

  Future<void> _initializeAudioService() async {
    try {
      _audioHandler = await AudioService.init(
        builder: () => MyAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.example.mi_musica_app.channel',
          androidNotificationChannelName: 'Fabichelo Music',
          androidNotificationOngoing: true,
          androidResumeOnClick: true,
        ),
      );

      await _audioHandler!.initialize();
      _useAudioService = true;
      print('✅ AudioService inicializado correctamente');
      
      _setupAudioServiceListeners();
    } catch (e) {
      print('⚠️ AudioService falló: $e');
      _audioHandler = null;
      _useAudioService = false;
    }
  }

  void _initializeFallbackPlayer() {
    print('📱 Usando reproductor básico sin controles de medios');
    _fallbackPlayer = AudioPlayer();
    _setupFallbackListeners();
  }

  void _setupAudioServiceListeners() {
    if (_audioHandler == null) return;
    
    try {
      _audioHandler!.mediaItem.listen((mediaItem) {
        if (mediaItem != null) {
          final song = File(mediaItem.id);
          if (_songs.contains(song)) {
            _currentSong = song;
            _currentSongController.add(song);
          }
        } else {
          _currentSong = null;
          _currentSongController.add(null);
        }
      }).onError((error) {
        print('Error en mediaItem listener: $error');
      });
    } catch (e) {
      print('Error configurando listeners de AudioService: $e');
    }
  }

  void _setupFallbackListeners() {
    if (_fallbackPlayer == null) return;
    
    _fallbackPlayer!.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        playNext();
      }
    }).onError((error) {
      print('Error en fallback listener: $error');
    });
  }

  Future<void> _requestPermissions() async {
    if (!Platform.isAndroid) return;

    try {
      final permissions = <Permission>[];
      
      // Permisos básicos
      permissions.addAll([
        Permission.audio,
        Permission.notification,
        Permission.storage,
      ]);
      
      // Android 11+ - Gestión de almacenamiento externo
      try {
        final manageStorageStatus = await Permission.manageExternalStorage.status;
        if (manageStorageStatus.isDenied) {
          permissions.add(Permission.manageExternalStorage);
        }
      } catch (e) {
        print('Dispositivo no soporta manageExternalStorage: $e');
      }
      
      final statuses = await permissions.request();
      
      for (final permission in permissions) {
        final status = statuses[permission];
        print('Permiso $permission: $status');
      }
      
    } catch (e) {
      print('Error solicitando permisos: $e');
    }
  }

  Future<void> loadSongs() async {
    try {
      print('🔄 Cargando canciones...');
      _songs = await FileUtils.getAllAudioFiles();
      _songsController.add(_songs);
      
      print('🎵 ${_songs.length} canciones encontradas');
      
      // Actualizar playlist
      if (_useAudioService && _audioHandler != null) {
        _audioHandler!.setPlaylist(_songs);
      }
      
      // Verificar canción actual
      if (_currentSong != null && !_songs.contains(_currentSong!)) {
        _currentSong = null;
        _currentSongController.add(null);
      }
      
    } catch (e) {
      print('❌ Error cargando canciones: $e');
      _songs = [];
      _songsController.add(_songs);
    }
  }

  Future<void> playSong(File song) async {
    try {
      if (!await song.exists()) {
        print('❌ Archivo no existe: ${song.path}');
        return;
      }
      
      print('▶️ Reproduciendo: ${getSongName(song)}');
      _currentSong = song;
      
      if (_useAudioService && _audioHandler != null) {
        await _audioHandler!.playSong(song);
      } else {
        // Usar reproductor básico
        await _fallbackPlayer!.setFilePath(song.path);
        await _fallbackPlayer!.play();
        _currentSongController.add(song);
      }
      
    } catch (e) {
      print('❌ Error reproduciendo canción: $e');
    }
  }

  String getSongName(File song) {
    return FileUtils.getSongName(song);
  }

  Future<void> pauseResume() async {
    try {
      if (_useAudioService && _audioHandler != null) {
        if (_audioHandler!.audioPlayer.playing) {
          await _audioHandler!.pause();
        } else {
          await _audioHandler!.play();
        }
      } else if (_fallbackPlayer != null) {
        if (_fallbackPlayer!.playing) {
          await _fallbackPlayer!.pause();
        } else {
          await _fallbackPlayer!.play();
        }
      }
    } catch (e) {
      print('❌ Error pauseResume: $e');
    }
  }

  Future<void> playNext() async {
    if (_useAudioService && _audioHandler != null) {
      await _audioHandler!.skipToNext();
    } else {
      _playNextFallback();
    }
  }

  Future<void> playPrevious() async {
    if (_useAudioService && _audioHandler != null) {
      await _audioHandler!.skipToPrevious();
    } else {
      _playPreviousFallback();
    }
  }

  void _playNextFallback() {
    if (_songs.isEmpty || _currentSong == null) return;
    
    final currentIndex = _songs.indexOf(_currentSong!);
    if (currentIndex >= 0) {
      final nextIndex = (currentIndex + 1) % _songs.length;
      playSong(_songs[nextIndex]);
    }
  }

  void _playPreviousFallback() {
    if (_songs.isEmpty || _currentSong == null) return;
    
    final currentIndex = _songs.indexOf(_currentSong!);
    if (currentIndex >= 0) {
      final previousIndex = currentIndex > 0 ? currentIndex - 1 : _songs.length - 1;
      playSong(_songs[previousIndex]);
    }
  }

  Future<void> deleteSong(File song) async {
    try {
      if (_currentSong == song) {
        if (_useAudioService && _audioHandler != null) {
          await _audioHandler!.stop();
        } else if (_fallbackPlayer != null) {
          await _fallbackPlayer!.stop();
        }
        _currentSong = null;
        _currentSongController.add(null);
      }
      
      final deleted = await FileUtils.deleteFile(song);
      if (deleted) {
        await loadSongs();
        print('🗑️ Canción eliminada: ${getSongName(song)}');
      }
      
    } catch (e) {
      print('❌ Error eliminando canción: $e');
      rethrow;
    }
  }

  void dispose() {
    print('🔄 Disposing MusicService...');
    _audioHandler?.dispose();
    _fallbackPlayer?.dispose();
    _songsController.close();
    _currentSongController.close();
    _isInitialized = false;
  }
}