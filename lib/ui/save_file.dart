import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Android : propose de partager / enregistrer le fichier (Drive, WhatsApp, Fichiers…).
/// Windows : enregistre dans « Téléchargements » et renvoie le chemin.
Future<String?> saveOrShare(Uint8List bytes, String fileName) async {
  if (Platform.isAndroid || Platform.isIOS) {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$fileName');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
    return null;
  }
  final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final f = File('${dir.path}${Platform.pathSeparator}$fileName');
  await f.writeAsBytes(bytes, flush: true);
  return f.path;
}
