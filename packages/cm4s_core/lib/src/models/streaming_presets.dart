/// Obsługiwane platformy i protokoły strumieniowania w frameworku CameraMobile4Sport.
enum StreamingPlatformType {
  youtube('YouTube Live (RTMPS)', 'rtmps://a.rtmps.youtube.com/live2'),
  youtubeBackup(
    'YouTube Live Backup (RTMPS)',
    'rtmps://b.rtmps.youtube.com/live2?backup=1',
  ),
  meta(
    'Meta / Facebook Live (RTMPS)',
    'rtmps://live-api-s.facebook.com:443/rtmp/',
  ),
  genericRtmps('Generic RTMPS', 'rtmps://'),
  genericRtmp('Generic RTMP', 'rtmp://');

  final String displayName;
  final String defaultEndpoint;
  const StreamingPlatformType(this.displayName, this.defaultEndpoint);
}

/// Official YouTube Live ingestion presets conforming strictly to:
/// - Codec: H.264 / AVC (High Profile Level 4.1 / 4.2)
/// - Rate Control: CBR (Constant Bitrate)
/// - Keyframe Interval (GOP): Strict 2.0 seconds
/// - Audio: AAC-LC Stereo @ 128 kbps (44.1 kHz / 48 kHz)
enum YouTubeLivePreset {
  youtube1080pStudio6800(
    id: 'youtube_1080p_6800',
    label: 'YouTube 1080p (6800 kbps Studio)',
    description: '1080p @ 30 fps | 6800 kbps CBR (Zalecany przez YouTube Studio)',
    width: 1920,
    height: 1080,
    fps: 30,
    videoBitrateKbps: 6800,
    minBitrateKbps: 6000,
    maxBitrateKbps: 9000,
    audioBitrateKbps: 128,
    gopSeconds: 2.0,
  ),
  youtube1080p60(
    id: 'youtube_1080p60',
    label: 'YouTube 1080p60',
    description: '1080p @ 60 fps | 8000 kbps CBR (Full HD High Frame Rate)',
    width: 1920,
    height: 1080,
    fps: 60,
    videoBitrateKbps: 8000,
    minBitrateKbps: 6000,
    maxBitrateKbps: 9000,
    audioBitrateKbps: 128,
    gopSeconds: 2.0,
  ),
  youtube1080p30(
    id: 'youtube_1080p30',
    label: 'YouTube 1080p30',
    description: '1080p @ 30 fps | 4500 kbps CBR (Full HD Standard)',
    width: 1920,
    height: 1080,
    fps: 30,
    videoBitrateKbps: 4500,
    minBitrateKbps: 3000,
    maxBitrateKbps: 6000,
    audioBitrateKbps: 128,
    gopSeconds: 2.0,
  ),
  youtube720p60(
    id: 'youtube_720p60',
    label: 'YouTube 720p60',
    description: '720p @ 60 fps | 4000 kbps CBR (HD High Frame Rate)',
    width: 1280,
    height: 720,
    fps: 60,
    videoBitrateKbps: 4000,
    minBitrateKbps: 3500,
    maxBitrateKbps: 4500,
    audioBitrateKbps: 128,
    gopSeconds: 2.0,
  ),
  youtube720p30(
    id: 'youtube_720p30',
    label: 'YouTube 720p30',
    description: '720p @ 30 fps | 2500 kbps CBR (HD Standard)',
    width: 1280,
    height: 720,
    fps: 30,
    videoBitrateKbps: 2500,
    minBitrateKbps: 1500,
    maxBitrateKbps: 3500,
    audioBitrateKbps: 128,
    gopSeconds: 2.0,
  ),
  custom(
    id: 'custom',
    label: 'Custom',
    description: 'Niestandardowe parametry strumieniowania i enkodera',
    width: 1920,
    height: 1080,
    fps: 30,
    videoBitrateKbps: 4500,
    minBitrateKbps: 500,
    maxBitrateKbps: 15000,
    audioBitrateKbps: 128,
    gopSeconds: 2.0,
  );

  final String id;
  final String label;
  final String description;
  final int width;
  final int height;
  final int fps;
  final int videoBitrateKbps;
  final int minBitrateKbps;
  final int maxBitrateKbps;
  final int audioBitrateKbps;
  final double gopSeconds;

  const YouTubeLivePreset({
    required this.id,
    required this.label,
    required this.description,
    required this.width,
    required this.height,
    required this.fps,
    required this.videoBitrateKbps,
    required this.minBitrateKbps,
    required this.maxBitrateKbps,
    required this.audioBitrateKbps,
    required this.gopSeconds,
  });

  static YouTubeLivePreset fromId(String? id) {
    if (id == null) return YouTubeLivePreset.youtube1080pStudio6800;
    return YouTubeLivePreset.values.firstWhere(
      (p) => p.id == id,
      orElse: () => YouTubeLivePreset.youtube1080pStudio6800,
    );
  }
}
