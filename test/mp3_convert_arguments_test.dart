import 'package:PiliPlus/services/download/mp3_convert_arguments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converts the first MP4 audio stream to MP3', () {
    final args = Mp3ConvertArguments.build(
      inputPath: r'C:\temp\audio.m4s',
      outputPath: r'C:\temp\audio.mp3',
    );

    expect(
      args,
      containsAllInOrder([
        '-f',
        'mp4',
        '-i',
        r'C:\temp\audio.m4s',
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
        r'C:\temp\audio.mp3',
      ]),
    );
  });
}
