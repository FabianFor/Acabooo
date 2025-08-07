import 'package:flutter/material.dart';
import '../services/music_service.dart'; // Importar el MusicService corregido
import '../services/download_service.dart';
import '../models/download_item.dart';
import '../widgets/mini_player.dart'; // Usar el mini player original
import 'music/music_page.dart';
import 'music/full_player_page.dart';
import 'downloads/downloads_page.dart';
import 'tts/tts_page.dart';
import 'dart:io';

class MainPage extends StatefulWidget {
  const MainPage({Key? key}) : super(key: key);

  @override
  _MainPageState createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> with TickerProviderStateMixin {
  late TabController _tabController;
  final MusicService _musicService = MusicService(); // Usar singleton
  bool _isInitializing = true;
  String _errorMessage = '';
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    try {
      print('🚀 Inicializando servicios...');
      await _musicService.initialize();
      if (mounted) {
        setState(() {
          _isInitializing = false;
        });
      }
      print('✅ Servicios inicializados correctamente');
    } catch (e) {
      print('❌ Error inicializando servicios: $e');
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing) {
      return _buildLoadingScreen();
    }

    if (_errorMessage.isNotEmpty) {
      return _buildErrorScreen();
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      body: Column(
        children: [
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                MusicPage(musicService: _musicService),
                const DownloadsPage(),
                const TtsPage(),
              ],
            ),
          ),
          // Mini reproductor
          StreamBuilder<File?>(
            stream: _musicService.currentSongStream,
            builder: (context, snapshot) {
              final currentSong = snapshot.data;
              if (currentSong != null) {
                return MiniPlayer(
                  musicService: _musicService,
                  onTap: () => _navigateToFullPlayer(),
                );
              }
              return const SizedBox.shrink();
            },
          ),
          // Barra de pestañas
          Container(
            decoration: const BoxDecoration(
              color: Color(0xFF161B22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: TabBar(
                controller: _tabController,
                tabs: [
                  const Tab(icon: Icon(Icons.music_note), text: 'Música'),
                  Tab(
                    icon: _buildDownloadIcon(),
                    text: 'Descargas',
                  ),
                  const Tab(icon: Icon(Icons.record_voice_over), text: 'TTS'),
                ],
                labelColor: Colors.green,
                unselectedLabelColor: Colors.grey,
                indicatorColor: Colors.green,
                indicatorWeight: 3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadIcon() {
    return StreamBuilder<Map<String, DownloadItem>>(
      stream: DownloadService.downloadsStream,
      builder: (context, snapshot) {
        final downloads = snapshot.data ?? {};
        final activeDownloads = downloads.values.where(
          (item) => item.status == DownloadStatus.downloading || 
                   item.status == DownloadStatus.preparing
        ).length;
        
        if (activeDownloads > 0) {
          return Stack(
            children: [
              const Icon(Icons.download),
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      activeDownloads > 9 ? '9+' : activeDownloads.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        
        return const Icon(Icons.download);
      },
    );
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.green,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.music_note,
                color: Colors.white,
                size: 40,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Fabichelo',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
            ),
            const SizedBox(height: 16),
            const Text(
              'Inicializando servicios...',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                color: Colors.red,
                size: 80,
              ),
              const SizedBox(height: 24),
              const Text(
                'Error de Inicialización',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Text(
                  _errorMessage.length > 200 ? 
                    '${_errorMessage.substring(0, 200)}...' : 
                    _errorMessage,
                  style: const TextStyle(
                    color: Colors.red,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _isInitializing = true;
                    _errorMessage = '';
                  });
                  _initializeServices();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToFullPlayer() {
    final currentSong = _musicService.getCurrentSong();
    
    if (currentSong != null) {
      Navigator.push(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              FullPlayerPage(musicService: _musicService),
          transitionDuration: const Duration(milliseconds: 300),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 1.0),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              )),
              child: child,
            );
          },
        ),
      );
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No hay canción reproduciéndose'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }
}