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

  late MyAudioHandler? _audioHandler;
  List<File> _songs = [];
  bool _isInitialized = false;
  
  final _songsController = StreamController<List<File>>.broadcast();
  final _currentSongController = StreamController<File?>.broadcast();
  
  Stream<List<File>> get songsStream => _songsController.stream;
  Stream<File?> get currentSongStream => _currentSongController.stream;
  
  List<File> getCurrentSongs() => _songs;
  File? getCurrentSong() => _audioHandler?.currentSong;
  
  List<File> get songs => _songs;
  File? get currentSong => _audioHandler?.currentSong;
  AudioPlayer get audioPlayer => _audioHandler?.audioPlayer ?? AudioPlayer();

  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      // Inicializar AudioService con configuración simplificada
      _audioHandler = await AudioService.init(
        builder: () => MyAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.example.mi_musica_app.channel',
          androidNotificationChannelName: 'Fabichelo Music',
          androidNotificationOngoing: true,
        ),
      );

      await _audioHandler!.initialize();
      await _requestPermissions();
      await loadSongs();
      _setupListeners();
      _isInitialized = true;
    } catch (e) {
      print('Error inicializando AudioService: $e');
      // Continuar sin AudioService si falla
      await _requestPermissions();
      await loadSongs();
      _isInitialized = true;
    }
  }

  void _setupListeners() {
    if (_audioHandler == null) return;
    
    // Escuchar cambios en la canción actual desde el AudioHandler
    _audioHandler!.mediaItem.listen((mediaItem) {
      if (mediaItem != null) {
        final song = File(mediaItem.id);
        if (_songs.contains(song)) {
          _currentSongController.add(song);
        }
      } else {
        _currentSongController.add(null);
      }
    });
  }

  Future<void> _requestPermissions() async {
    if (Platform.isAndroid) {
      await [
        Permission.storage,
        Permission.manageExternalStorage,
        Permission.notification,
      ].request();
    }
  }

  Future<Directory> getMusicDirectory() async {
    return await FileUtils.getMusicDirectory();
  }

  Future<void> loadSongs() async {
    try {
      final musicDir = await getMusicDirectory();
      
      if (!await musicDir.exists()) {
        _songs = [];
        _songsController.add(_songs);
        return;
      }
      
      final allFiles = await musicDir.list().toList();
      final audioFiles = allFiles
          .where((file) => file is File && FileUtils.isAudioFile(file.path))
          .map((file) => File(file.path))
          .toList();
      
      audioFiles.sort((a, b) => a.path.split('/').last.compareTo(b.path.split('/').last));
      
      _songs = audioFiles;
      _songsController.add(_songs);
      
      // Actualizar playlist en el AudioHandler
      if (_audioHandler != null) {
        _audioHandler!.setPlaylist(_songs);
      }
      
      // Verificar si la canción actual sigue existiendo
      final currentSong = _audioHandler?.currentSong;
      if (currentSong != null && !_songs.contains(currentSong)) {
        _currentSongController.add(null);
      }
      
    } catch (e) {
      _songs = [];
      _songsController.add(_songs);
    }
  }

  Future<void> playSong(File song) async {
    try {
      if (!await song.exists()) {
        return;
      }
      
      if (_audioHandler != null) {
        await _audioHandler!.playSong(song);
      } else {
        // Fallback: reproducir sin AudioService
        print('AudioHandler no disponible, reproduciendo sin controles de medios');
        _currentSongController.add(song);
      }
      
    } catch (e) {
      print('Error reproduciendo canción: $e');
    }
  }

  String getSongName(File song) {
    return FileUtils.getSongName(song);
  }

  Future<void> pauseResume() async {
    try {
      if (_audioHandler != null) {
        if (_audioHandler!.audioPlayer.playing) {
          await _audioHandler!.pause();
        } else {
          await _audioHandler!.play();
        }
      }
    } catch (e) {
      print('Error pauseResume: $e');
    }
  }

  Future<void> playNext() async {
    if (_audioHandler != null) {
      await _audioHandler!.skipToNext();
    }
  }

  Future<void> playPrevious() async {
    if (_audioHandler != null) {
      await _audioHandler!.skipToPrevious();
    }
  }

  Future<void> deleteSong(File song) async {
    try {
      final currentSong = _audioHandler?.currentSong;
      if (currentSong == song && _audioHandler != null) {
        await _audioHandler!.stop();
        _currentSongController.add(null);
      }
      
      await song.delete();
      await loadSongs();
      
    } catch (e) {
      print('Error eliminando canción: $e');
    }
  }

  void dispose() {
    _audioHandler?.dispose();
    _songsController.close();
    _currentSongController.close();
    _isInitialized = false;
  }
}