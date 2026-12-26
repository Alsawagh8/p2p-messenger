import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

class ForwardSecrecyRatchet {
  static final Random _rng = Random.secure();

  static Uint8List _deriveStreamBlock(String mySecret, String peerPub, Uint8List salt, int counter) {
    final seed = utf8.encode('$mySecret|$peerPub|$counter') + salt;
    final h1 = sha512.convert(seed).bytes;
    final h2 = sha512.convert(h1 + salt).bytes;
    return Uint8List.fromList([...h1, ...h2]); // 128 bytes per block
  }

  static Uint8List _xorWithRatchet(Uint8List data, String mySecret, String peerPub, Uint8List salt) {
    final out = Uint8List(data.length);
    int offset = 0;
    int counter = 0;
    while (offset < data.length) {
      final block = _deriveStreamBlock(mySecret, peerPub, salt, counter++);
      final take = (data.length - offset) < block.length ? (data.length - offset) : block.length;
      for (int i = 0; i < take; i++) {
        out[offset + i] = data[offset + i] ^ block[i];
      }
      offset += take;
    }
    return out;
  }

  static String wrapPlaintext(String mySecret, String peerPub, String plain) {
    final salt = Uint8List.fromList(List<int>.generate(32, (_) => _rng.nextInt(256)));
    final rawBytes = Uint8List.fromList(utf8.encode(plain));
    final masked = _xorWithRatchet(rawBytes, mySecret, peerPub, salt);
    final mac = sha256.convert(salt + masked + utf8.encode('$mySecret|$peerPub')).toString();
    return jsonEncode({
      '_v': 2,
      '_s': base64Encode(salt),
      '_c': base64Encode(masked),
      '_m': mac,
    });
  }

  static String unwrapPlaintext(String mySecret, String peerPub, String decrypted) {
    final trimmed = decrypted.trimLeft();
    if (!trimmed.startsWith('{')) return decrypted;
    try {
      final map = jsonDecode(trimmed);
      if (map is Map<String, dynamic> && map['_v'] == 2 && map['_s'] is String && map['_c'] is String) {
        final salt = base64Decode(map['_s'] as String);
        final masked = base64Decode(map['_c'] as String);
        final expectedMac = sha256.convert(salt + masked + utf8.encode('$mySecret|$peerPub')).toString();
        if (map['_m'] != expectedMac) {
          return decrypted;
        }
        final raw = _xorWithRatchet(Uint8List.fromList(masked), mySecret, peerPub, Uint8List.fromList(salt));
        return utf8.decode(raw);
      }
    } catch (_) {}
    return decrypted;
  }

  static String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();
}
