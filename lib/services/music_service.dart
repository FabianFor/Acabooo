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

  MusicAudioHandler? _audioHandler;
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
  
  // Getter para el reproductor de audio
  AudioPlayer get audioPlayer {
    if (_useAudioService && _audioHandler != null) {
      return _audioHandler!.audioPlayer;
    }
    return _getFallbackPlayer();
  }

  AudioPlayer _getFallbackPlayer() {
    _fallbackPlayer ??= AudioPlayer();
    return _fallbackPlayer!;
  }

  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      print('🎵 Inicializando MusicService...');
      
      await _requestPermissions();
      await _initializeAudioService();
      
      if (!_useAudioService) {
        print('⚠️ AudioService no disponible, usando reproductor básico');
        _initializeFallbackPlayer();
      } else {
        print('✅ AudioService disponible y configurado');
      }
      
      await loadSongs();
      _setupListeners();
      
      _isInitialized = true;
      print('✅ MusicService inicializado correctamente');
      
      // Debug inicial
      _debugServiceStatus();
      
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
      print('🔧 Configurando AudioService...');
      
      // Verificar si ya está inicializado
      if (AudioService.running) {
        print('⚠️ AudioService ya estaba corriendo');
      }
      
      _audioHandler = await AudioService.init(
        builder: () => MusicAudioHandler.instance,
        config: AudioServiceConfig(
          androidNotificationChannelId: 'com.example.mi_musica_app.music_channel',
          androidNotificationChannelName: 'Fabichelo Music Player',
          androidNotificationChannelDescription: 'Controles de música de Fabichelo',
          androidNotificationOngoing: true,
          androidNotificationClickStartsActivity: true,
          androidResumeOnClick: true,
          androidStopForegroundOnPause: false, // IMPORTANTE: No parar el foreground
          preloadArtwork: false,
          artDownscaleWidth: 144,
          artDownscaleHeight: 144,
          fastForwardInterval: const Duration(seconds: 10),
          rewindInterval: const Duration(seconds: 10),
        ),
      );

      await _audioHandler!.initialize();
      _useAudioService = true;
      
      print('✅ AudioService inicializado correctamente');
      print('📱 AudioService running: ${AudioService.running}');
      
    } catch (e) {
      print('❌ AudioService falló: $e');
      print('📱 Detalles del error: ${e.runtimeType}');
      _audioHandler = null;
      _useAudioService = false;
    }
  }

  void _initializeFallbackPlayer() {
    print('📱 Usando reproductor básico sin controles de medios');
    _fallbackPlayer = AudioPlayer();
    _setupFallbackListeners();
  }

  void _setupListeners() {
    if (!_useAudioService || _audioHandler == null) return;
    
    try {
      // Listener para cambios en la canción actual
      _audioHandler!.mediaItem.listen((mediaItem) {
        print('🎵 MediaItem cambió: ${mediaItem?.title ?? 'null'}');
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
      }, onError: (error) {
        print('❌ Error en mediaItem listener: $error');
      });

      // Listener para el estado de reproducción
      _audioHandler!.playbackState.listen((state) {
        print('🎵 PlaybackState: playing=${state.playing}, processingState=${state.processingState}');
      }, onError: (error) {
        print('❌ Error en playbackState listener: $error');
      });

    } catch (e) {
      print('❌ Error configurando listeners: $e');
    }
  }

  void _setupFallbackListeners() {
    if (_fallbackPlayer == null) return;
    
    _fallbackPlayer!.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        playNext();
      }
    }).onError((error) {
      print('❌ Error en fallback listener: $error');
    });
  }

  Future<void> _requestPermissions() async {
    if (!Platform.isAndroid) return;

    try {
      print('🔐 Solicitando permisos...');
      
      final permissions = <Permission>[
        Permission.audio,
        Permission.notification,
        Permission.storage,
      ];

      final statuses = await permissions.request();
      
      for (final permission in permissions) {
        final status = statuses[permission];
        print('🔐 Permiso $permission: $status');
        if (status != PermissionStatus.granted) {
          print('⚠️ Permiso $permission NO concedido');
        }
      }

    } catch (e) {
      print('❌ Error solicitando permisos: $e');
    }
  }

  Future<void> loadSongs() async {
    try {
      print('🔄 Cargando canciones...');
      final newSongs = await FileUtils.getAllAudioFiles();
      _songs = newSongs;
      _songsController.add(_songs);
      
      print('🎵 ${_songs.length} canciones encontradas');
      if (_songs.isNotEmpty) {
        print('🎵 Primera canción: ${_songs.first.path}');
      }
      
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
      print('🎵 === INICIANDO REPRODUCCIÓN ===');
      print('🎵 Archivo: ${song.path}');
      print('🎵 Existe: ${await song.exists()}');
      print('🎵 Usar AudioService: $_useAudioService');
      
      if (!await song.exists()) {
        print('❌ Archivo no existe: ${song.path}');
        return;
      }
      
      _currentSong = song;
      
      if (_useAudioService && _audioHandler != null) {
        print('🎵 Reproduciendo con AudioService...');
        await _audioHandler!.playSong(song);
        
        // Debug después de iniciar
        print('🎵 AudioService running después: ${AudioService.running}');
        _audioHandler!.debugStatus();
      } else {
        print('🎵 Reproduciendo con fallback player...');
        await _fallbackPlayer!.setFilePath(song.path);
        await _fallbackPlayer!.play();
        _currentSongController.add(song);
      }
      
      print('✅ Comando de reproducción enviado');
      
      // Verificar el estado después de 2 segundos
      Timer(const Duration(seconds: 2), () {
        _debugServiceStatus();
      });
      
    } catch (e) {
      print('❌ Error reproduciendo canción: $e');
      print('❌ Stack trace: ${StackTrace.current}');
    }
  }

  String getSongName(File song) {
    return FileUtils.getSongName(song);
  }

  Future<void> pauseResume() async {
    try {
      print('🎵 === PAUSE/RESUME ===');
      if (_useAudioService && _audioHandler != null) {
        final isPlaying = _audioHandler!.audioPlayer.playing;
        print('🎵 Estado actual: playing=$isPlaying');
        
        if (isPlaying) {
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
    print('🎵 === SIGUIENTE CANCIÓN ===');
    if (_useAudioService && _audioHandler != null) {
      await _audioHandler!.skipToNext();
    } else {
      _playNextFallback();
    }
  }

  Future<void> playPrevious() async {
    print('🎵 === CANCIÓN ANTERIOR ===');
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

  // Método de debugging
  void _debugServiceStatus() {
    print('\n🔍 === DEBUG SERVICE STATUS ===');
    print('🔍 MusicService inicializado: $_isInitialized');
    print('🔍 Usar AudioService: $_useAudioService');
    print('🔍 AudioService running: ${AudioService.running}');
    print('🔍 AudioHandler null: ${_audioHandler == null}');
    print('🔍 Canciones cargadas: ${_songs.length}');
    print('🔍 Canción actual: ${_currentSong?.path ?? 'null'}');
    
    if (_useAudioService && _audioHandler != null) {
      print('🔍 AudioPlayer playing: ${_audioHandler!.audioPlayer.playing}');
      print('🔍 AudioPlayer state: ${_audioHandler!.audioPlayer.processingState}');
    }
    print('🔍 ================================\n');
  }

  // Método público para debugging
  void debugStatus() => _debugServiceStatus();

  void dispose() {
    print('🔄 Disposing MusicService...');
    _audioHandler?.dispose();
    _fallbackPlayer?.dispose();
    _songsController.close();
    _currentSongController.close();
    _isInitialized = false;
  }
}