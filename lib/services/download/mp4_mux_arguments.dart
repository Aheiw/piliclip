abstract final class Mp4MuxArguments {
  static List<String> audio(
    String input,
    String output, {
    bool transcode = false,
  }) => [
    '-y',
    '-hide_banner',
    '-i',
    input,
    '-map',
    '0:a:0',
    '-vn',
    '-c:a',
    if (transcode) ...['aac', '-b:a', '192k'] else 'copy',
    '-movflags',
    '+faststart',
    '-f',
    'ipod',
    output,
  ];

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
