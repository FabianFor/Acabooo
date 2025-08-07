enum DownloadStatus { preparing, downloading, completed, error }

class DownloadItem {
  final String id;
  final String url;
  final String filename;
  final int progress;
  final DownloadStatus status;
  final String? errorMessage;

  DownloadItem({
    required this.id,
    required this.url,
    required this.filename,
    required this.progress,
    required this.status,
    this.errorMessage,
  });

  DownloadItem copyWith({
    String? filename,
    int? progress,
    DownloadStatus? status,
    String? errorMessage,
  }) {
    return DownloadItem(
      id: id,
      url: url,
      filename: filename ?? this.filename,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}