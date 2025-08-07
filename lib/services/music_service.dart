import 'dart:async';
import 'dart:io';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import '../utils/file_utils.dart';

class MusicService {
  static final MusicService _instance = MusicService._internal();
  factory MusicService() => _instance;
  MusicService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  List<File> _songs = [];
  File? _currentSong;
  int _currentIndex = 0;
  bool _isInitialized = false;
  
  final _songsController = StreamController<List<File>>.broadcast();
  final _currentSongController = StreamController<File?>.broadcast();
  
  Stream<List<File>> get songsStream => _songsController.stream;
  Stream<File?> get currentSongStream => _currentSongController.stream;
  
  List<File> getCurrentSongs() => _songs;
  File? getCurrentSong() => _currentSong;
  
  List<File> get songs => _songs;
  File? get currentSong => _currentSong;
  AudioPlayer get audioPlayer => _audioPlayer;

  Future<void> initialize() async {
    if (_isInitialized) return;
    
    await _requestPermissions();
    await loadSongs();
    _setupAudioPlayer();
    _isInitialized = true;
  }

  void _setupAudioPlayer() {
    _audioPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        playNext();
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
      
      if (_currentSong != null && !_songs.contains(_currentSong)) {
        _currentSong = null;
        _currentSongController.add(null);
        _currentIndex = 0;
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
      
      _currentSong = song;
      _currentIndex = _songs.indexOf(song);
      
      _currentSongController.add(_currentSong);
      
      if (_audioPlayer.audioSource != null) {
        final currentPath = (_audioPlayer.audioSource as UriAudioSource?)?.uri.toFilePath();
        if (currentPath == song.path) {
          if (_audioPlayer.playing) {
            await _audioPlayer.pause();
          } else {
            await _audioPlayer.play();
          }
          return;
        }
      }
      
      await _audioPlayer.stop();
      await _audioPlayer.setFilePath(song.path);
      await _audioPlayer.play();
      
    } catch (e) {
      if (_currentSong == null) {
        _currentSong = song;
        _currentSongController.add(_currentSong);
      }
    }
  }

  String getSongName(File song) {
    return FileUtils.getSongName(song);
  }

  Future<void> pauseResume() async {
    try {
      if (_audioPlayer.playing) {
        await _audioPlayer.pause();
      } else {
        await _audioPlayer.play();
      }
    } catch (e) {
      // Handle error
    }
  }

  Future<void> playNext() async {
    if (_songs.isNotEmpty) {
      _currentIndex = (_currentIndex + 1) % _songs.length;
      await playSong(_songs[_currentIndex]);
    }
  }

  Future<void> playPrevious() async {
    if (_songs.isNotEmpty) {
      _currentIndex = _currentIndex > 0 ? _currentIndex - 1 : _songs.length - 1;
      await playSong(_songs[_currentIndex]);
    }
  }

  Future<void> deleteSong(File song) async {
    try {
      if (_currentSong == song) {
        await _audioPlayer.stop();
        _currentSong = null;
        _currentSongController.add(null);
      }
      
      await song.delete();
      await loadSongs();
      
    } catch (e) {
      // Handle error
    }
  }

  void dispose() {
    _audioPlayer.dispose();
    _songsController.close();
    _currentSongController.close();
    _isInitialized = false;
  }
}