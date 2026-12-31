import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:histae_app/features/profile/data/photo_crop_processor.dart';
import 'package:histae_app/features/profile/domain/photo_crop.dart';

/// Offline device check using a synthetic image and the real native encoder.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final processor = PhotoCropProcessor();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const Color(0xff195682), BlendMode.src);
  canvas.drawCircle(
    const Offset(320, 240),
    100,
    Paint()..color = const Color(0xffef8922),
  );
  final picture = recorder.endRecording();
  final input = await picture.toImage(640, 480);
  picture.dispose();
  try {
    final crop = PhotoCrop(imageSize: const Size(640, 480), quarterTurns: 1);
    final jpeg = await processor.prepare(input, crop);
    final result = await processor.decode(jpeg);
    try {
      if (result.width != 480 ||
          result.height != 600 ||
          jpeg.length > PhotoCropProcessor.maxUploadBytes) {
        throw StateError('Unexpected JPEG dimensions or length');
      }
      debugPrint('HISTAE_PHOTO_OK 480x600 ${jpeg.length} bytes');
    } finally {
      result.dispose();
    }
  } finally {
    input.dispose();
  }
}
