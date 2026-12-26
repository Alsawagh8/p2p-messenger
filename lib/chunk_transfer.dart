import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'security_upgrade.dart';

class ChunkedFileAssembler {
  static const int chunkByteSize = 64 * 1024 * 1024; // 220 KB optimal for 4G/5G cellular packets
  static const int directInlineLimit = 1024 * 1024 * 1024; // Files <= 384 KB go inline directly

  static Future<String?> storeIncomingChunk({
    required String msgId,
    required String fileName,
    required int chunkIndex,
    required int totalChunks,
    required String chunkB64,
    String? expectedSha256,
  }) async {
    final baseDir = await getApplicationDocumentsDirectory();
    final safeId = msgId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final tmpDir = Directory('${baseDir.path}/chunks_$safeId');
    if (!tmpDir.existsSync()) {
      await tmpDir.create(recursive: true);
    }
    final partFile = File('${tmpDir.path}/part_${chunkIndex.toString().padLeft(5, '0')}.bin');
    await partFile.writeAsBytes(base64Decode(chunkB64), flush: true);

    final parts = tmpDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.bin'))
        .toList();
    if (parts.length < totalChunks) {
      return null; // Still waiting for remaining chunks
    }

    parts.sort((a, b) => a.path.compareTo(b.path));
    final now = DateTime.now().millisecondsSinceEpoch;
    final outFile = File('${baseDir.path}/recv_${now}_$fileName');
    final sink = outFile.openWrite();
    for (final p in parts) {
      sink.add(await p.readAsBytes());
    }
    await sink.flush();
    await sink.close();

    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}

    if (expectedSha256 != null && expectedSha256.isNotEmpty) {
      final actualHash = ForwardSecrecyRatchet.sha256Hex(await outFile.readAsBytes());
      if (actualHash != expectedSha256) {
        try { await outFile.delete(); } catch (_) {}
        return null;
      }
    }
    return outFile.path;
  }
}
