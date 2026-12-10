/// Photo of a receipt / invoice attached to a row of a "list" tab:
/// taking or choosing the picture, reducing it, and showing it full screen.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../texts.dart';
import 'widgets.dart';

/// Largest side of the saved photo, in pixels, and largest size of the JPEG:
/// small enough to be synchronised (a Firestore document is limited to 1 MB,
/// and the photo is stored in base64), sharp enough to read a receipt.
const int maxPhotoSide = 1600;
const int maxPhotoBytes = 600 * 1024;

/// The camera exists only on the phone; on the PC a picture file is chosen.
bool get cameraAvailable => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Takes or chooses a photo and returns it reduced (JPEG), or null if cancelled.
/// Throws [PhotoError] if the file cannot be read as a picture.
Future<Uint8List?> pickReceiptPhoto({required bool camera}) async {
  final file = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: maxPhotoSide.toDouble(),
    maxHeight: maxPhotoSide.toDouble(),
    imageQuality: 80,
  );
  if (file == null) return null;
  final raw = await file.readAsBytes();
  final out = await compute(shrinkPhoto, raw);
  if (out == null) throw PhotoError();
  return out;
}

class PhotoError implements Exception {}

/// Reduces a picture to a JPEG of at most [maxPhotoSide] pixels and [maxPhotoBytes]
/// (lower quality, then smaller size if needed). Null if it is not a picture.
Uint8List? shrinkPhoto(Uint8List raw) {
  img.Image? image;
  try {
    image = img.decodeImage(raw);
  } catch (_) {
    return null;
  }
  if (image == null) return null;
  image = img.bakeOrientation(image);
  var side = maxPhotoSide;
  while (true) {
    var scaled = image;
    if (scaled.width > side || scaled.height > side) {
      scaled = scaled.width >= scaled.height
          ? img.copyResize(scaled, width: side, interpolation: img.Interpolation.average)
          : img.copyResize(scaled, height: side, interpolation: img.Interpolation.average);
    }
    for (final q in const [80, 70, 60, 50]) {
      final jpg = Uint8List.fromList(img.encodeJpg(scaled, quality: q));
      if (jpg.length <= maxPhotoBytes) return jpg;
    }
    if (side <= 600) return Uint8List.fromList(img.encodeJpg(scaled, quality: 50));
    side = (side * 0.75).round();
  }
}

/// Shows the photo full screen (zoom with two fingers or the mouse wheel).
Future<void> showReceiptPhoto(BuildContext context, Uint8List bytes) => showDialog(
      context: context,
      builder: (c) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(children: [
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: SafeArea(
              child: IconButton.filledTonal(
                icon: const Icon(Icons.close),
                tooltip: t('rc_close'),
                onPressed: () => Navigator.pop(c),
              ),
            ),
          ),
          Positioned(
            top: 16,
            right: 16,
            child: SafeArea(child: HText(t('rc_title'), style: const TextStyle(color: Colors.white))),
          ),
        ]),
      ),
    );
