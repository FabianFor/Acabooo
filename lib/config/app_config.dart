import 'package:flutter/material.dart';

class AppTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0D1117),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF161B22),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      cardColor: const Color(0xFF21262D),
    );
  }
}

class AppConstants {
  static const String notificationChannelId = 'download_channel';
  static const String notificationChannelName = 'Descargas de Música';
  static const String serverUrl = 'https://servermusica-1.onrender.com';
}