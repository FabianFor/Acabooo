import 'package:flutter/material.dart';
import '../services/music_service.dart';
import '../services/download_service.dart';
import '../models/download_item.dart';
import '../widgets/mini_player.dart';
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
  final MusicService _musicService = MusicService();
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _musicService.initialize();
    DownloadService.initialize();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
          StreamBuilder<File?>(
            stream: _musicService.currentSongStream,
            initialData: _musicService.getCurrentSong(),
            builder: (context, snapshot) {
              final currentSong = snapshot.data ?? _musicService.getCurrentSong();
              
              if (currentSong != null) {
                return MiniPlayer(
                  musicService: _musicService,
                  onTap: () => _navigateToFullPlayer(),
                );
              }
              return const SizedBox.shrink();
            },
          ),
          _buildTabBar(),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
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
      child: TabBar(
        controller: _tabController,
        tabs: [
          const Tab(icon: Icon(Icons.music_note), text: 'Música'),
          Tab(
            icon: Stack(
              children: [
                const Icon(Icons.download),
                StreamBuilder<Map<String, DownloadItem>>(
                  stream: DownloadService.downloadsStream,
                  builder: (context, snapshot) {
                    final downloads = snapshot.data ?? {};
                    final activeDownloads = downloads.values.where(
                      (item) => item.status == DownloadStatus.downloading || 
                               item.status == DownloadStatus.preparing
                    ).length;
                    
                    if (activeDownloads > 0) {
                      return Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            activeDownloads.toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
            text: 'Descargas',
          ),
          const Tab(icon: Icon(Icons.record_voice_over), text: 'TTS'),
        ],
        labelColor: Colors.green,
        unselectedLabelColor: Colors.grey,
        indicatorColor: Colors.green,
      ),
    );
  }

  void _navigateToFullPlayer() {
    final currentSong = _musicService.getCurrentSong();
    
    if (currentSong != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => FullPlayerPage(musicService: _musicService),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay canción reproduciéndose'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }
}