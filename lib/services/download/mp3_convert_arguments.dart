abstract final class Mp3ConvertArguments {
  static List<String> build({
    required String inputPath,
    required String outputPath,
  }) {
    return [
      '-y',
      '-hide_banner',
      '-f',
      'mp4',
      '-i',
      inputPath,
      '-map',
      '0:a:0',
      '-vn',
      '-c:a',
      'libmp3lame',
      '-q:a',
      '2',
      '-id3v2_version',
      '3',
      '-f',
      'mp3',
      outputPath,
    ];
  }
}
