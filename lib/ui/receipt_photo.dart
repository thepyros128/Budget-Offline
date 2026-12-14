/// Receipt / invoice attached to a row of a "list" tab: taking or choosing a photo
/// (reduced), choosing a PDF, and showing either full screen.
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:pdfrx/pdfrx.dart';

import '../store.dart';
import '../texts.dart';
import 'save_file.dart';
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

/// The chosen PDF is bigger than [BudgetStore.maxFileBytes].
class FileTooBig implements Exception {}

/// Chooses a PDF; null if cancelled. Throws [FileTooBig] or [PhotoError] (not a PDF).
Future<Attachment?> pickPdf() async {
  const pdf = XTypeGroup(
    label: 'PDF',
    extensions: ['pdf'],
    mimeTypes: ['application/pdf'],
    uniformTypeIdentifiers: ['com.adobe.pdf'],
  );
  final f = await openFile(acceptedTypeGroups: const [pdf]);
  if (f == null) return null;
  if (await f.length() > BudgetStore.maxFileBytes) throw FileTooBig();
  final bytes = await f.readAsBytes();
  if (!isPdf(bytes)) throw PhotoError();
  var name = f.name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  if (name.isEmpty) name = 'invoice.pdf';
  if (!name.toLowerCase().endsWith('.pdf')) name = '$name.pdf';
  return Attachment.pdf(bytes, name);
}

/// A PDF file starts with "%PDF".
bool isPdf(Uint8List b) => b.length > 4 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46;

/// Shows the receipt / invoice full screen (photo or PDF).
Future<void> showAttachment(BuildContext context, Attachment a) =>
    a.isPdf ? showReceiptPdf(context, a) : showReceiptPhoto(context, a.bytes);

/// Shows a PDF full screen (pages, zoom), with a button to share it or open it
/// in another application (print, send, PDF reader…).
Future<void> showReceiptPdf(BuildContext context, Attachment a) => showDialog(
      context: context,
      builder: (c) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: HText(a.name),
            leading: IconButton(icon: const Icon(Icons.close), tooltip: t('rc_close'), onPressed: () => Navigator.pop(c)),
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: t('rc_share'),
                onPressed: () async {
                  // phone: share sheet (PDF reader, WhatsApp, Drive…); PC: saved in Downloads and opened
                  final path = await saveOrShare(a.bytes, a.name);
                  if (path != null && Platform.isWindows) await Process.run('explorer.exe', [path]);
                },
              ),
            ],
          ),
          body: PdfViewer.data(a.bytes, sourceName: a.name),
        ),
      ),
    );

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
