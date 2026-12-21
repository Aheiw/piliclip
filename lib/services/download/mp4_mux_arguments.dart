import 'package:PiliPlus/services/download/clip_source.dart';

abstract final class Mp4MuxArguments {
  static List<String> audio(
    String input,
    String output, {
    ClipAudioFormat format = ClipAudioFormat.mp3,
    int quality = 30280,
    bool transcode = false,
  }) {
    final args = <String>[
      '-y',
      '-hide_banner',
      '-i',
      input,
      '-map',
      '0:a:0',
      '-vn',
      '-c:a',
    ];
    if (format == ClipAudioFormat.mp3) {
      args.addAll([
        'libmp3lame',
        '-b:a',
        '${_mp3Bitrate(quality)}k',
        '-f',
        'mp3',
      ]);
    } else {
      args.addAll([
        if (transcode) ...['aac', '-b:a', '192k'] else 'copy',
        '-movflags',
        '+faststart',
        '-f',
        'ipod',
      ]);
    }
    args.add(output);
    return args;
  }

  static int _mp3Bitrate(int quality) => switch (quality) {
    30216 => 64,
    30232 => 128,
    _ => 192,
  };

  static List<String> build({
    required String videoPath,
    required String? audioPath,
    required String outputPath,
    required bool isDash,
  }) {
    final args = <String>['-y', '-hide_banner'];
    if (isDash) {
      args.addAll([
        '-f',
        'mp4',
        '-i',
        videoPath,
        '-f',
        'mp4',
        '-i',
        audioPath!,
        '-map',
        '0:v:0',
        '-map',
        '1:a:0',
      ]);
    } else {
      args.addAll(['-i', videoPath, '-map', '0:v:0', '-map', '0:a:0?']);
    }
    args.addAll([
      '-c',
      'copy',
      '-movflags',
      '+faststart',
      '-f',
      'mp4',
      outputPath,
    ]);
    return args;
  }
}
