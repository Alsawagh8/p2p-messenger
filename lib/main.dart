import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:audioplayers/audioplayers.dart';
import 'package:ffi/ffi.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

typedef _GenIdNative = ffi.Pointer<Utf8> Function();
typedef _GenIdDart = ffi.Pointer<Utf8> Function();
typedef _CryptoNative = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _CryptoDart = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _TwoStrNative = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _TwoStrDart = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _OneStrNative = ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>);
typedef _OneStrDart = ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>);
typedef _FreeNative = ffi.Void Function(ffi.Pointer<Utf8>);
typedef _FreeDart = void Function(ffi.Pointer<Utf8>);

class RustCryptoBridge {
  static RustCryptoBridge? _instance;
  late final _GenIdDart _genId;
  late final _CryptoDart _encrypt;
  late final _CryptoDart _decrypt;
  late final _OneStrDart _getIrohId;
  late final _TwoStrDart _startIrohNode;
  late final _TwoStrDart _sendIrohEnvelope;
  late final _FreeDart _free;

  RustCryptoBridge._() {
    final lib = ffi.DynamicLibrary.open('libp2p_rust_core.so');
    _genId = lib.lookupFunction<_GenIdNative, _GenIdDart>('p2p_generate_identity');
    _encrypt = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_encrypt_text');
    _decrypt = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_decrypt_text');
    _getIrohId = lib.lookupFunction<_OneStrNative, _OneStrDart>('p2p_get_iroh_id');
    _startIrohNode = lib.lookupFunction<_TwoStrNative, _TwoStrDart>('p2p_start_iroh_node');
    _sendIrohEnvelope = lib.lookupFunction<_TwoStrNative, _TwoStrDart>('p2p_send_iroh_envelope');
    _free = lib.lookupFunction<_FreeNative, _FreeDart>('p2p_free_string');
  }

  factory RustCryptoBridge() => _instance ??= RustCryptoBridge._();

  Map<String, dynamic> generateIdentity() {
    final ptr = _genId();
    final str = ptr.toDartString();
    _free(ptr);
    return jsonDecode(str) as Map<String, dynamic>;
  }

  String getIrohId(String mySecretB64) {
    final p1 = mySecretB64.toNativeUtf8();
    try {
      final resPtr = _getIrohId(p1);
      final out = resPtr.toDartString();
      _free(resPtr);
      return out;
    } finally {
      calloc.free(p1);
    }
  }

  Map<String, dynamic> startIrohNode(String mySecretB64, String inboxDir) {
    final p1 = mySecretB64.toNativeUtf8();
    final p2 = inboxDir.toNativeUtf8();
    try {
      final resPtr = _startIrohNode(p1, p2);
      final out = resPtr.toDartString();
      _free(resPtr);
      return jsonDecode(out) as Map<String, dynamic>;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
    }
  }

  Map<String, dynamic> sendIrohEnvelope(String peerIrohId, String envelopeJson) {
    final p1 = peerIrohId.toNativeUtf8();
    final p2 = envelopeJson.toNativeUtf8();
    try {
      final resPtr = _sendIrohEnvelope(p1, p2);
      final out = resPtr.toDartString();
      _free(resPtr);
      return jsonDecode(out) as Map<String, dynamic>;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
    }
  }

  String encryptText(String mySecretB64, String peerPublicB64, String plain) {
    final p1 = mySecretB64.toNativeUtf8();
    final p2 = peerPublicB64.toNativeUtf8();
    final p3 = plain.toNativeUtf8();
    try {
      final resPtr = _encrypt(p1, p2, p3);
      final out = resPtr.toDartString();
      _free(resPtr);
      return out;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
      calloc.free(p3);
    }
  }

  String decryptText(String mySecretB64, String peerPublicB64, String packetJson) {
    final p1 = mySecretB64.toNativeUtf8();
    final p2 = peerPublicB64.toNativeUtf8();
    final p3 = packetJson.toNativeUtf8();
    try {
      final resPtr = _decrypt(p1, p2, p3);
      final out = resPtr.toDartString();
      _free(resPtr);
      return out;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
      calloc.free(p3);
    }
  }
}

class PeerContact {
  final String nodeId;
  String name;
  String status;
  String avatarPath;
  final String publicKeyB64;
  String irohId;
  String lastIp;
  int port;
  int lastSeenMs;

  PeerContact({
    required this.nodeId,
    required this.name,
    this.status = '',
    this.avatarPath = '',
    required this.publicKeyB64,
    this.irohId = '',
    this.lastIp = '',
    this.port = 45889,
    this.lastSeenMs = 0,
  });

  bool get isOnline =>
      lastSeenMs > 0 &&
      (DateTime.now().millisecondsSinceEpoch - lastSeenMs) < 60000;

  String lastSeenLabel(bool ar) {
    if (isOnline) return ar ? 'متصل الآن' : 'Online';
    if (lastSeenMs <= 0) return ar ? 'غير متصل' : 'Offline';
    final dt = DateTime.fromMillisecondsSinceEpoch(lastSeenMs);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return ar ? 'غير متصل • آخر ظهور $hh:$mm' : 'Offline • Last seen $hh:$mm';
  }

  Map<String, dynamic> toJson() => {
        'nodeId': nodeId,
        'name': name,
        'status': status,
        'avatarPath': avatarPath,
        'publicKeyB64': publicKeyB64,
        'irohId': irohId,
        'lastIp': lastIp,
        'port': port,
        'lastSeenMs': lastSeenMs,
      };

  factory PeerContact.fromJson(Map<String, dynamic> j) => PeerContact(
        nodeId: j['nodeId'] ?? '',
        name: j['name'] ?? 'جهاز',
        status: j['status'] ?? '',
        avatarPath: j['avatarPath'] ?? '',
        publicKeyB64: j['publicKeyB64'] ?? '',
        irohId: j['irohId'] ?? '',
        lastIp: j['lastIp'] ?? '',
        port: j['port'] ?? 45889,
        lastSeenMs: j['lastSeenMs'] ?? 0,
      );
}

class ChatMessage {
  final String id;
  final String peerNodeId;
  final bool isMe;
  final String text;
  final String? fileName;
  final String? filePath;
  final int timestampMs;
  bool delivered;
  String? reaction;

  ChatMessage({
    required this.id,
    required this.peerNodeId,
    required this.isMe,
    required this.text,
    this.fileName,
    this.filePath,
    required this.timestampMs,
    this.delivered = false,
    this.reaction,
  });

  bool get isImage {
    final n = (fileName ?? filePath ?? '').toLowerCase();
    return n.endsWith('.jpg') ||
        n.endsWith('.jpeg') ||
        n.endsWith('.png') ||
        n.endsWith('.webp') ||
        n.endsWith('.gif');
  }

  bool get isAudio {
    final n = (fileName ?? filePath ?? '').toLowerCase();
    return n.endsWith('.m4a') ||
        n.endsWith('.aac') ||
        n.endsWith('.mp3') ||
        n.endsWith('.wav') ||
        n.endsWith('.ogg');
  }

  bool get isVideo {
    final n = (fileName ?? filePath ?? '').toLowerCase();
    return n.endsWith('.mp4') ||
        n.endsWith('.mov') ||
        n.endsWith('.mkv') ||
        n.endsWith('.webm');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'peerNodeId': peerNodeId,
        'isMe': isMe,
        'text': text,
        'fileName': fileName,
        'filePath': filePath,
        'timestampMs': timestampMs,
        'delivered': delivered,
        if (reaction != null) 'reaction': reaction,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] ?? '',
        peerNodeId: j['peerNodeId'] ?? '',
        isMe: j['isMe'] ?? false,
        text: j['text'] ?? '',
        fileName: j['fileName'],
        filePath: j['filePath'],
        timestampMs: j['timestampMs'] ?? 0,
        delivered: j['delivered'] ?? false,
      );
}


String _deriveWakeTopic(String nodeId) {
  final bytes = utf8.encode('p2p_direct_wake_v1:$nodeId');
  int h1 = 0x811c9dc5;
  int h2 = 0x1b873593;
  for (final b in bytes) {
    h1 ^= b;
    h1 = (h1 * 0x01000193) & 0xffffffff;
    h2 ^= (b + 17);
    h2 = (h2 * 0x85ebca6b) & 0xffffffff;
  }
  return 'p2pd_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
}

Future<void> _sendAnonymousWakePing(String targetNodeId) async {
  try {
    final topic = _deriveWakeTopic(targetNodeId);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    final req = await client.postUrl(Uri.https('ntfy.sh', topic));
    req.headers.set('Title', 'w');
    req.headers.set('Priority', 'high');
    req.write('wake');
    final resp = await req.close();
    await resp.drain();
    client.close();
  } catch (_) {}
}

void _startBackgroundWakeListener(
    String myNodeId, Future<void> Function() onWakeTriggered) {
  final topic = _deriveWakeTopic(myNodeId);
  Future<void> connectLoop() async {
    while (true) {
      HttpClient? client;
      try {
        client = HttpClient()..idleTimeout = const Duration(minutes: 5);
        final req = await client.getUrl(Uri.https('ntfy.sh', '$topic/json'));
        final resp = await req.close();
        await for (final line in resp.transform(utf8.decoder).transform(const LineSplitter())) {
          if (line.trim().isEmpty) continue;
          try {
            final obj = jsonDecode(line) as Map<String, dynamic>;
            if (obj['event'] == 'message') {
              await onWakeTriggered();
            }
          } catch (_) {}
        }
      } catch (_) {
        await Future.delayed(const Duration(seconds: 4));
      } finally {
        try { client?.close(force: true); } catch (_) {}
      }
    }
  }
  unawaited(connectLoop());
}

@pragma('vm:entry-point')
Future<void> p2pBackgroundServiceMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final sec = prefs.getString('sec_key') ?? '';
  final nid = prefs.getString('node_id') ?? '';
  if (sec.isEmpty || nid.isEmpty) return;

  final bridge = RustCryptoBridge();
  final docs = await getApplicationDocumentsDirectory();
  final inboxDir = Directory('${docs.path}/iroh_inbox');
  await inboxDir.create(recursive: true);

  final notifs = FlutterLocalNotificationsPlugin();
  const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'));
  await notifs.initialize(initSettings);

  final isAr = Platform.localeName.startsWith('ar');

  // Start Rust Iroh 1.7.0 global internet node inside background isolate
  try {
    final path = inboxDir.path;
    await Isolate.run(() => RustCryptoBridge().startIrohNode(sec, path));
  } catch (_) {}

  Future<void> handleBgEnvelope(String raw, String senderIp) async {
    try {
      final env = jsonDecode(raw) as Map<String, dynamic>;
      final kind = (env['kind'] ?? 'MSG').toString();
      final fromId = (env['fromNodeId'] ?? '').toString();
      final fromName = (env['fromName'] ?? fromId).toString();
      final fromPub = (env['fromPublicKey'] ?? '').toString();
      final fromIroh = (env['fromIrohId'] ?? '').toString();
      final packetJson = (env['packet'] ?? '').toString();
      if (fromId.isEmpty || fromPub.isEmpty) return;

      final decMap = jsonDecode(bridge.decryptText(sec, fromPub, packetJson))
          as Map<String, dynamic>;
      if (decMap.containsKey('error')) return;

      await prefs.reload();
      final contactsRaw = prefs.getString('contacts_json') ?? '[]';
      final contactsMap = <String, PeerContact>{};
      for (final item in (jsonDecode(contactsRaw) as List)) {
        final c = PeerContact.fromJson(item as Map<String, dynamic>);
        contactsMap[c.nodeId] = c;
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      if (!contactsMap.containsKey(fromId)) {
        contactsMap[fromId] = PeerContact(
          nodeId: fromId,
          name: fromName,
          publicKeyB64: fromPub,
          irohId: fromIroh,
          lastIp: senderIp,
          port: 45889,
          lastSeenMs: now,
        );
      } else {
        if (senderIp.isNotEmpty) contactsMap[fromId]!.lastIp = senderIp;
        if (fromIroh.isNotEmpty) contactsMap[fromId]!.irohId = fromIroh;
        contactsMap[fromId]!.lastSeenMs = now;
        if (fromName.isNotEmpty) contactsMap[fromId]!.name = fromName;
      }

      final fromStatus = (env['fromStatus'] ?? '').toString();
      final fromAvatarB64 = env['fromAvatarB64'] as String?;
      if (fromStatus.isNotEmpty) contactsMap[fromId]!.status = fromStatus;
      if (fromAvatarB64 != null && fromAvatarB64.isNotEmpty) {
        final oldPath = contactsMap[fromId]!.avatarPath;
        if (oldPath.isNotEmpty && File(oldPath).existsSync()) {
          try { await File(oldPath).delete(); } catch (_) {}
        }
        final avFile = File('${docs.path}/avatar_${fromId}_$now.jpg');
        await avFile.writeAsBytes(base64Decode(fromAvatarB64));
        contactsMap[fromId]!.avatarPath = avFile.path;
      }

      await prefs.setString('contacts_json',
          jsonEncode(contactsMap.values.map((e) => e.toJson()).toList()));

      if (kind == 'HELLO' || kind == 'PROFILE') return;
      if (kind == 'REACT') {
        final targetId = (decMap['targetMsgId'] ?? '').toString();
        final emoji = (decMap['emoji'] ?? '').toString();
        final msgsRaw = prefs.getString('messages_json') ?? '[]';
        final msgs = (jsonDecode(msgsRaw) as List)
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList();
        for (final m in msgs) {
          if (m.id == targetId) {
            m.reaction = emoji.isEmpty ? null : emoji;
          }
        }
        await prefs.setString(
            'messages_json', jsonEncode(msgs.map((e) => e.toJson()).toList()));
        return;
      }
      if (kind.startsWith('CALL_')) {
        final existingListRaw = prefs.getString('pending_call_signals') ?? '[]';
        final list = (jsonDecode(existingListRaw) as List).toList();
        list.add({
          'kind': kind,
          'fromId': fromId,
          'fromName': fromName,
          'data': decMap,
          'ts': now,
        });
        await prefs.setString('pending_call_signals', jsonEncode(list));
        if (kind == 'CALL_OFFER') {
          final isVid = decMap['video'] == true;
          await notifs.show(
            998877,
            contactsMap[fromId]?.name ?? fromName,
            isAr
                ? (isVid ? '📹 مكالمة فيديو واردة...' : '📞 مكالمة صوتية واردة...')
                : (isVid ? '📹 Incoming video call...' : '📞 Incoming voice call...'),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'p2p_calls_v1',
                'Direct P2P Calls',
                importance: Importance.max,
                priority: Priority.max,
                playSound: true,
                enableVibration: true,
                fullScreenIntent: true,
                category: AndroidNotificationCategory.call,
                visibility: NotificationVisibility.public,
              ),
            ),
          );
        }
        return;
      }

      final msgId = (env['msgId'] ?? '$now').toString();
      final plainText = (decMap['text'] ?? '').toString();
      final fileName = env['fileName'] as String?;
      final fileB64 = env['fileB64'] as String?;

      String? savedFilePath;
      if (fileName != null && fileB64 != null && fileB64.isNotEmpty) {
        final f = File('${docs.path}/recv_${now}_$fileName');
        await f.writeAsBytes(base64Decode(fileB64));
        savedFilePath = f.path;
      }

      final msgsRaw = prefs.getString('messages_json') ?? '[]';
      final msgs = (jsonDecode(msgsRaw) as List)
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!msgs.any((m) => m.id == msgId)) {
        msgs.add(ChatMessage(
          id: msgId,
          peerNodeId: fromId,
          isMe: false,
          text: plainText,
          fileName: fileName,
          filePath: savedFilePath,
          timestampMs: now,
          delivered: true,
        ));
        await prefs.setString(
            'messages_json', jsonEncode(msgs.map((e) => e.toJson()).toList()));

        final activePeer = prefs.getString('active_chat_peer') ?? '';
        if (activePeer != fromId) {
          String notifBody = plainText;
          if (fileName != null) {
            final lower = fileName.toLowerCase();
            if (lower.endsWith('.mp4') ||
                lower.endsWith('.mov') ||
                lower.endsWith('.mkv') ||
                lower.endsWith('.webm')) {
              notifBody = isAr ? '🎬 مقطع فيديو' : '🎬 Video';
            } else if (lower.endsWith('.jpg') ||
                lower.endsWith('.jpeg') ||
                lower.endsWith('.png') ||
                lower.endsWith('.webp')) {
              notifBody = isAr ? '📷 صورة' : '📷 Photo';
            } else if (lower.endsWith('.m4a') ||
                lower.endsWith('.aac') ||
                lower.endsWith('.mp3') ||
                lower.endsWith('.ogg')) {
              notifBody = isAr ? '🎤 رسالة صوتية' : '🎤 Voice message';
            } else {
              notifBody = '📄 $fileName';
            }
          }
          await notifs.show(
            fromId.hashCode & 0x7fffffff,
            contactsMap[fromId]?.name ?? fromName,
            notifBody,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'p2p_messages_v2',
                'Direct P2P Messages',
                channelDescription: 'Incoming P2P chat messages',
                importance: Importance.max,
                priority: Priority.max,
                playSound: true,
                enableVibration: true,
                category: AndroidNotificationCategory.message,
                visibility: NotificationVisibility.public,
              ),
            ),
          );
        }
      }
    } catch (_) {}
  }

  // Bind TCP listener inside background service 24/7
  try {
    final server =
        await ServerSocket.bind(InternetAddress.anyIPv4, 45889, shared: true);
    server.listen((client) {
      final chunks = <int>[];
      client.listen(
        (data) => chunks.addAll(data),
        onDone: () async {
          await handleBgEnvelope(utf8.decode(chunks, allowMalformed: true),
              client.remoteAddress.address);
          client.destroy();
        },
        onError: (_) => client.destroy(),
      );
    });
  } catch (_) {}

  Future<void> drainIrohInboxNow() async {
    if (!inboxDir.existsSync()) return;
    for (final f in inboxDir.listSync().whereType<File>()) {
      try {
        final raw = await f.readAsString();
        await f.delete();
        await handleBgEnvelope(raw, '');
      } catch (_) {
        try { await f.delete(); } catch (_) {}
      }
    }
  }

  _startBackgroundWakeListener(nid, () async {
    for (int k = 0; k < 8; k++) {
      await drainIrohInboxNow();
      await Future.delayed(const Duration(milliseconds: 500));
    }
  });

  // Poll Iroh inbox in background
  Timer.periodic(const Duration(milliseconds: 600), (_) async {
    if (!inboxDir.existsSync()) return;
    for (final f in inboxDir.listSync().whereType<File>()) {
      try {
        final raw = await f.readAsString();
        await f.delete();
        await handleBgEnvelope(raw, '');
      } catch (_) {
        try { await f.delete(); } catch (_) {}
      }
    }
  });
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const P2PMessengerApp());
}

class P2PMessengerApp extends StatelessWidget {
  const P2PMessengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isAr = Platform.localeName.startsWith('ar');
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'P2P Direct',
      locale: isAr ? const Locale('ar') : const Locale('en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        brightness: Brightness.light,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
          surface: const Color(0xFFF7F8FA),
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F8FA),
          foregroundColor: Color(0xFF0F172A),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0.5,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE5E7EB), width: 1),
          ),
        ),
      ),
      home: HomeHubScreen(isArabic: isAr),
    );
  }
}

class HomeHubScreen extends StatefulWidget {
  final bool isArabic;
  const HomeHubScreen({super.key, required this.isArabic});

  @override
  State<HomeHubScreen> createState() => _HomeHubScreenState();
}

class _HomeHubScreenState extends State<HomeHubScreen> with WidgetsBindingObserver {
  static const int discoveryPort = 45888;
  static const int messagePort = 45889;
  static const _deepLinkChannel = MethodChannel('p2p_direct/deeplink');

  final _crypto = RustCryptoBridge();
  final _notifications = FlutterLocalNotificationsPlugin();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _statusCtrl;

  int _tabIndex = 0;
  String _myNodeId = '';
  String _myPublicKey = '';
  String _mySecretKey = '';
  String _myIrohId = '';
  String _myName = '';
  String _myStatus = '';
  String _myAvatarPath = '';
  String _localIp = '';
  String? _activeChatPeerId;

  final Map<String, PeerContact> _contacts = {};
  final List<ChatMessage> _messages = [];

  RawDatagramSocket? _udpSocket;
  ServerSocket? _tcpServer;
  Timer? _privatePingTimer;
  Timer? _flushTimer;

  bool get ar => widget.isArabic;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nameCtrl = TextEditingController();
    _statusCtrl = TextEditingController();
    _initNotifications();
    _initNode().then((_) => _initDeepLinks());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reloadFromPrefsIfNeeded();
      _broadcastEncryptedPresence();
      _flushPendingMessages();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _privatePingTimer?.cancel();
    _flushTimer?.cancel();
    _udpSocket?.close();
    _tcpServer?.close();
    _nameCtrl.dispose();
    _statusCtrl.dispose();
    super.dispose();
  }

  Future<void> _reloadFromPrefsIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    bool changed = false;
    final contactsRaw = prefs.getString('contacts_json');
    if (contactsRaw != null && contactsRaw.isNotEmpty) {
      for (final item in (jsonDecode(contactsRaw) as List)) {
        final c = PeerContact.fromJson(item as Map<String, dynamic>);
        final existing = _contacts[c.nodeId];
        if (existing == null) {
          _contacts[c.nodeId] = c;
          changed = true;
        } else {
          if (c.lastSeenMs > existing.lastSeenMs) {
            existing.lastSeenMs = c.lastSeenMs;
            changed = true;
          }
          if (c.lastIp.isNotEmpty && c.lastIp != existing.lastIp) {
            existing.lastIp = c.lastIp;
            changed = true;
          }
          if (c.irohId.isNotEmpty && c.irohId != existing.irohId) {
            existing.irohId = c.irohId;
            changed = true;
          }
          if (c.avatarPath.isNotEmpty && c.avatarPath != existing.avatarPath) {
            existing.avatarPath = c.avatarPath;
            changed = true;
          }
          if (c.name.isNotEmpty && c.name != existing.name) {
            existing.name = c.name;
            changed = true;
          }
          if (c.status.isNotEmpty && c.status != existing.status) {
            existing.status = c.status;
            changed = true;
          }
        }
      }
    }
    final msgsRaw = prefs.getString('messages_json');
    if (msgsRaw != null && msgsRaw.isNotEmpty) {
      final list = (jsonDecode(msgsRaw) as List)
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .where((m) =>
              !m.text.startsWith('candidate:') &&
              !m.text.startsWith('{"candidate"') &&
              !m.text.startsWith('v=0'))
          .toList();
      for (final m in list) {
        if (!_messages.any((x) => x.id == m.id)) {
          _messages.add(m);
          changed = true;
        }
      }
    }
    final callListRaw = prefs.getString('pending_call_signals');
    if (callListRaw != null && callListRaw.isNotEmpty && callListRaw != '[]') {
      await prefs.remove('pending_call_signals');
      try {
        final items = jsonDecode(callListRaw) as List;
        for (final item in items) {
          final sig = item as Map<String, dynamic>;
          final sKind = (sig['kind'] ?? '').toString();
          final sFrom = (sig['fromId'] ?? '').toString();
          final sName = (sig['fromName'] ?? '').toString();
          final sData = (sig['data'] as Map<String, dynamic>?) ?? {};
          _handleCallSignal(sKind, sFrom, sName, sData);
        }
      } catch (_) {}
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> _initDeepLinks() async {
    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onLink' && call.arguments is String) {
        final ok = await _processInviteString(call.arguments as String);
        if (ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(ar ? '✅ تمت إضافة جهة الاتصال بنجاح!' : '✅ Contact added!'),
          ));
        }
      }
    });
    try {
      final initial = await _deepLinkChannel.invokeMethod<String>('getInitialLink');
      if (initial != null && initial.isNotEmpty) {
        await _processInviteString(initial);
      }
    } catch (_) {}
  }

  Future<void> _initNotifications() async {
    const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await _notifications.initialize(initSettings);
    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  int _peerNotifId(String peerNodeId) => peerNodeId.hashCode & 0x7fffffff;

  Future<void> _showIncomingNotification(
      String peerNodeId, String senderName, String body) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'p2p_messages_channel',
        'Direct P2P Messages',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
    );
    await _notifications.show(_peerNotifId(peerNodeId), senderName, body, details);
  }

  Future<void> _initNode() async {
    final prefs = await SharedPreferences.getInstance();
    var nid = prefs.getString('node_id') ?? '';
    var pub = prefs.getString('pub_key') ?? '';
    var sec = prefs.getString('sec_key') ?? '';
    var name = prefs.getString('display_name') ?? '';
    var status = prefs.getString('display_status') ?? (ar ? 'متاح للمحادثة' : 'Available');
    var avatarPath = prefs.getString('avatar_path') ?? '';

    if (nid.isEmpty || pub.isEmpty || sec.isEmpty) {
      final idMap = _crypto.generateIdentity();
      nid = idMap['node_id'] ?? '';
      pub = idMap['public_key_b64'] ?? '';
      sec = idMap['secret_key_b64'] ?? '';
      name = ar ? 'مستخدم (${nid.substring(0, 4)})' : 'User (${nid.substring(0, 4)})';
      await prefs.setString('node_id', nid);
      await prefs.setString('pub_key', pub);
      await prefs.setString('sec_key', sec);
      await prefs.setString('display_name', name);
    }

    final contactsRaw = prefs.getString('contacts_json');
    if (contactsRaw != null && contactsRaw.isNotEmpty) {
      for (final item in (jsonDecode(contactsRaw) as List)) {
        final c = PeerContact.fromJson(item as Map<String, dynamic>);
        _contacts[c.nodeId] = c;
      }
    }

    final msgsRaw = prefs.getString('messages_json');
    if (msgsRaw != null && msgsRaw.isNotEmpty) {
      _messages.addAll((jsonDecode(msgsRaw) as List)
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)));
    }

    _localIp = await _detectLocalIp();
    final irohId = _crypto.getIrohId(sec);
    _nameCtrl.text = name;
    _statusCtrl.text = status;
    setState(() {
      _myNodeId = nid;
      _myPublicKey = pub;
      _mySecretKey = sec;
      _myIrohId = irohId;
      _myName = name;
      _myStatus = status;
      _myAvatarPath = avatarPath;
    });

    await _startPrivateNetworkEngines();
    await _startIrohInternetEngine();
  }

  Future<String> _detectLocalIp() async {
    try {
      final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4, includeLoopback: false);
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (_) {}
    return '';
  }

  Future<void> _saveLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('contacts_json',
        jsonEncode(_contacts.values.map((e) => e.toJson()).toList()));
    await prefs.setString(
        'messages_json', jsonEncode(_messages.map((e) => e.toJson()).toList()));
  }

  Future<void> _startPrivateNetworkEngines() async {
    try {
      _tcpServer = await ServerSocket.bind(InternetAddress.anyIPv4, messagePort,
          shared: true);
      _tcpServer!.listen((client) {
        final chunks = <int>[];
        client.listen(
          (data) => chunks.addAll(data),
          onDone: () async {
            await _processIncomingEnvelope(
                utf8.decode(chunks, allowMalformed: true),
                client.remoteAddress.address);
            client.destroy();
          },
          onError: (_) => client.destroy(),
        );
      });
    } catch (_) {}

    try {
      _udpSocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4, discoveryPort,
          reuseAddress: true);
      _udpSocket!.broadcastEnabled = true;
      _udpSocket!.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = _udpSocket!.receive();
          if (dg == null || _contacts.isEmpty) return;
          try {
            final data = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
            if (data['type'] == 'P2P_ENC_PING') {
              final pkt = data['pkt'] as String? ?? '';
              if (pkt.isEmpty) return;
              for (final peer in _contacts.values) {
                final decMap = jsonDecode(
                    _crypto.decryptText(_mySecretKey, peer.publicKeyB64, pkt))
                    as Map<String, dynamic>;
                if (!decMap.containsKey('error')) {
                  final inner = jsonDecode(decMap['text'] ?? '{}')
                      as Map<String, dynamic>;
                  if (inner['nodeId'] == peer.nodeId) {
                    final newName = (inner['name'] ?? '').toString();
                    final newStatus = (inner['status'] ?? '').toString();
                    bool changed = false;
                    if (newName.isNotEmpty && newName != peer.name) {
                      peer.name = newName;
                      changed = true;
                    }
                    if (newStatus.isNotEmpty && newStatus != peer.status) {
                      peer.status = newStatus;
                      changed = true;
                    }
                    peer.lastIp = dg.address.address;
                    peer.lastSeenMs = DateTime.now().millisecondsSinceEpoch;
                    if (changed) _saveLocalData();
                    if (mounted) setState(() {});
                    break;
                  }
                }
              }
            }
          } catch (_) {}
        }
      });
    } catch (_) {}

    _privatePingTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      await _broadcastEncryptedPresence();
    });
    _flushTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      _reloadFromPrefsIfNeeded();
      _flushPendingMessages();
    });
  }

  Future<void> _startIrohInternetEngine() async {
    if (_mySecretKey.isEmpty) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final inboxDir = Directory('${docs.path}/iroh_inbox');
      await inboxDir.create(recursive: true);
      final sec = _mySecretKey;
      final path = inboxDir.path;
      await Isolate.run(() => RustCryptoBridge().startIrohNode(sec, path));

      Timer.periodic(const Duration(milliseconds: 800), (_) async {
        if (!inboxDir.existsSync()) return;
        for (final f in inboxDir.listSync().whereType<File>()) {
          try {
            final raw = await f.readAsString();
            await f.delete();
            await _processIncomingEnvelope(raw, '');
          } catch (_) {
            try { await f.delete(); } catch (_) {}
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _broadcastEncryptedPresence() async {
    if (_myNodeId.isEmpty || _udpSocket == null || _contacts.isEmpty) return;
    _localIp = await _detectLocalIp();
    final innerPlain = jsonEncode({
      'nodeId': _myNodeId,
      'name': _myName,
      'status': _myStatus,
      'port': messagePort,
    });
    for (final peer in _contacts.values) {
      final encPkt =
          _crypto.encryptText(_mySecretKey, peer.publicKeyB64, innerPlain);
      final payload = utf8.encode(jsonEncode({'type': 'P2P_ENC_PING', 'pkt': encPkt}));
      try {
        if (peer.lastIp.isNotEmpty) {
          _udpSocket!.send(payload, InternetAddress(peer.lastIp), discoveryPort);
        }
        _udpSocket!.send(payload, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _processIncomingEnvelope(String raw, String senderIp) async {
    try {
      final env = jsonDecode(raw) as Map<String, dynamic>;
      final kind = env['kind'] ?? 'MSG';
      final fromId = env['fromNodeId'] ?? '';
      final fromName = (env['fromName'] ?? fromId).toString();
      final fromPub = env['fromPublicKey'] ?? '';
      final fromIroh = (env['fromIrohId'] ?? '').toString();
      final packetJson = env['packet'] ?? '';
      if (fromId.isEmpty || fromPub.isEmpty) return;

      final decMap = jsonDecode(_crypto.decryptText(_mySecretKey, fromPub, packetJson))
          as Map<String, dynamic>;
      if (decMap.containsKey('error')) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      if (!_contacts.containsKey(fromId)) {
        _contacts[fromId] = PeerContact(
          nodeId: fromId,
          name: fromName,
          publicKeyB64: fromPub,
          irohId: fromIroh,
          lastIp: senderIp,
          port: messagePort,
          lastSeenMs: now,
        );
      } else {
        if (senderIp.isNotEmpty) _contacts[fromId]!.lastIp = senderIp;
        if (fromIroh.isNotEmpty) _contacts[fromId]!.irohId = fromIroh;
        _contacts[fromId]!.lastSeenMs = now;
        if (fromName.isNotEmpty) _contacts[fromId]!.name = fromName;
      }

      final fromStatus = (env['fromStatus'] ?? '').toString();
      final fromAvatarB64 = env['fromAvatarB64'] as String?;
      if (fromStatus.isNotEmpty) _contacts[fromId]!.status = fromStatus;
      if (fromAvatarB64 != null && fromAvatarB64.isNotEmpty) {
        final oldPath = _contacts[fromId]!.avatarPath;
        if (oldPath.isNotEmpty && File(oldPath).existsSync()) {
          await FileImage(File(oldPath)).evict();
          try { await File(oldPath).delete(); } catch (_) {}
        }
        final dir = await getApplicationDocumentsDirectory();
        final avFile = File('${dir.path}/avatar_${fromId}_$now.jpg');
        await avFile.writeAsBytes(base64Decode(fromAvatarB64));
        _contacts[fromId]!.avatarPath = avFile.path;
      }

      if (kind == 'HELLO' || kind == 'PROFILE') {
        await _saveLocalData();
        if (mounted) setState(() {});
        return;
      }
      if (kind == 'REACT') {
        final targetId = (decMap['targetMsgId'] ?? '').toString();
        final emoji = (decMap['emoji'] ?? '').toString();
        for (final m in _messages) {
          if (m.id == targetId) {
            m.reaction = emoji.isEmpty ? null : emoji;
          }
        }
        await _saveLocalData();
        if (mounted) setState(() {});
        return;
      }
      if (kind.startsWith('CALL_')) {
        _handleCallSignal(kind, fromId, fromName, decMap);
        return;
      }

      if (kind.startsWith('CALL_') || kind == 'REACT') return;
      final msgId = env['msgId'] ?? '$now';
      final plainText = (decMap['text'] ?? '').toString();
      if (plainText.startsWith('candidate:') ||
          plainText.startsWith('{"candidate"') ||
          plainText.startsWith('v=0')) return;
      final fileName = env['fileName'] as String?;
      final fileB64 = env['fileB64'] as String?;

      String? savedFilePath;
      if (fileName != null && fileB64 != null && fileB64.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/recv_${now}_$fileName');
        await f.writeAsBytes(base64Decode(fileB64));
        savedFilePath = f.path;
      }

      if (!_messages.any((m) => m.id == msgId)) {
        _messages.add(ChatMessage(
          id: msgId,
          peerNodeId: fromId,
          isMe: false,
          text: plainText,
          fileName: fileName,
          filePath: savedFilePath,
          timestampMs: now,
          delivered: true,
        ));
        await _saveLocalData();
        if (mounted) setState(() {});

        if (_activeChatPeerId != fromId) {
          String notifBody = plainText;
          if (fileName != null) {
            final lower = fileName.toLowerCase();
            if (lower.endsWith('.mp4') || lower.endsWith('.mov') || lower.endsWith('.mkv') || lower.endsWith('.webm')) {
              notifBody = ar ? '🎬 مقطع فيديو' : '🎬 Video';
            } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp')) {
              notifBody = ar ? '📷 صورة' : '📷 Photo';
            } else if (lower.endsWith('.m4a') || lower.endsWith('.aac') || lower.endsWith('.mp3') || lower.endsWith('.ogg')) {
              notifBody = ar ? '🎤 رسالة صوتية' : '🎤 Voice message';
            } else {
              notifBody = '📄 $fileName';
            }
          }
          await _showIncomingNotification(
              fromId, _contacts[fromId]?.name ?? fromName, notifBody);
        }
      }
    } catch (_) {}
  }

  Future<void> _sendEnvelopeDual(PeerContact peer, String envelope) async {
    unawaited(_sendAnonymousWakePing(peer.nodeId));
    if (peer.lastIp.isNotEmpty) {
      try {
        final socket = await Socket.connect(peer.lastIp, peer.port,
            timeout: const Duration(seconds: 2));
        socket.add(utf8.encode(envelope));
        await socket.flush();
        await socket.close();
        return;
      } catch (_) {}
    }
    if (peer.irohId.isNotEmpty) {
      try {
        final target = peer.irohId;
        await Isolate.run(() => RustCryptoBridge().sendIrohEnvelope(target, envelope));
      } catch (_) {}
    }
  }

  Future<void> _syncProfileToAllPeers() async {
    String? avatarB64;
    if (_myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync()) {
      final bytes = await File(_myAvatarPath).readAsBytes();
      avatarB64 = base64Encode(bytes);
    }
    for (final peer in _contacts.values) {
      final packetJson = _crypto.encryptText(
          _mySecretKey, peer.publicKeyB64, 'P2P_PROFILE_SYNC');
      final envelope = jsonEncode({
        'kind': 'PROFILE',
        'fromNodeId': _myNodeId,
        'fromName': _myName,
        'fromStatus': _myStatus,
        'fromAvatarB64': avatarB64,
        'fromPublicKey': _myPublicKey,
        'fromIrohId': _myIrohId,
        'packet': packetJson,
      });
      await _sendEnvelopeDual(peer, envelope);
    }
  }

  Future<void> _sendHandshakeToPeer(PeerContact peer) async {
    String? avatarB64;
    if (_myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync()) {
      avatarB64 = base64Encode(await File(_myAvatarPath).readAsBytes());
    }
    final packetJson =
        _crypto.encryptText(_mySecretKey, peer.publicKeyB64, 'P2P_HANDSHAKE');
    final envelope = jsonEncode({
      'kind': 'HELLO',
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromStatus': _myStatus,
      'fromAvatarB64': avatarB64,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'fromIp': _localIp,
      'packet': packetJson,
    });
    await _sendEnvelopeDual(peer, envelope);
  }

  Future<bool> _transmitMessage(PeerContact peer, ChatMessage msg) async {
    final packetJson =
        _crypto.encryptText(_mySecretKey, peer.publicKeyB64, msg.text);
    String? fileB64;
    if (msg.filePath != null && File(msg.filePath!).existsSync()) {
      fileB64 = base64Encode(await File(msg.filePath!).readAsBytes());
    }
    final envelope = jsonEncode({
      'kind': 'MSG',
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'msgId': msg.id,
      'packet': packetJson,
      'fileName': msg.fileName,
      'fileB64': fileB64,
    });
    if (peer.lastIp.isNotEmpty) {
      try {
        final socket = await Socket.connect(peer.lastIp, peer.port,
            timeout: const Duration(seconds: 2));
        socket.add(utf8.encode(envelope));
        await socket.flush();
        await socket.close();
        return true;
      } catch (_) {}
    }
    unawaited(_sendAnonymousWakePing(peer.nodeId));
    if (peer.irohId.isNotEmpty) {
      try {
        final target = peer.irohId;
        final res = await Isolate.run(
            () => RustCryptoBridge().sendIrohEnvelope(target, envelope));
        if (res['ok'] == true) return true;
      } catch (_) {}
    }
    return false;
  }

  Future<void> _flushPendingMessages() async {
    bool changed = false;
    for (final m in _messages) {
      if (m.isMe && !m.delivered) {
        final peer = _contacts[m.peerNodeId];
        if (peer != null) {
          if (await _transmitMessage(peer, m)) {
            m.delivered = true;
            changed = true;
          }
        }
      }
    }
    if (changed) {
      await _saveLocalData();
      if (mounted) setState(() {});
    }
  }

  Future<void> _sendMessageToPeer(PeerContact peer, String text,
      {String? fileName, String? filePath}) async {
    String? permanentPath = filePath;
    if (filePath != null && File(filePath).existsSync()) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final safeName = fileName ?? 'media_${DateTime.now().millisecondsSinceEpoch}.bin';
        final dest = File('${dir.path}/sent_${DateTime.now().microsecondsSinceEpoch}_$safeName');
        await File(filePath).copy(dest.path);
        permanentPath = dest.path;
      } catch (_) {}
    }
    final msg = ChatMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      peerNodeId: peer.nodeId,
      isMe: true,
      text: text,
      fileName: fileName,
      filePath: permanentPath,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      delivered: false,
    );
    setState(() {
      _contacts[peer.nodeId] = peer;
      _messages.add(msg);
    });
    await _saveLocalData();
    if (await _transmitMessage(peer, msg) && mounted) {
      setState(() => msg.delivered = true);
      await _saveLocalData();
    }
  }

  String _buildCompactQrPayload() {
    final raw = jsonEncode({
      'i': _myNodeId,
      'n': _myName,
      'k': _myPublicKey,
      'a': _localIp,
      'r': _myIrohId,
      'p': messagePort,
    });
    return 'p2pdirect://connect?d=${base64UrlEncode(utf8.encode(raw))}';
  }

  Future<bool> _processInviteString(String raw) async {
    final trimmed = raw.trim();
    String b64Part = '';
    if (trimmed.startsWith('p2pdirect://connect?d=')) {
      b64Part = trimmed.substring('p2pdirect://connect?d='.length);
    } else if (trimmed.startsWith('P2P://')) {
      b64Part = trimmed.substring(6);
    } else {
      return false;
    }
    try {
      final decoded = utf8.decode(base64Url.decode(base64Url.normalize(b64Part)));
      final map = jsonDecode(decoded) as Map<String, dynamic>;
      final peerId = (map['i'] ?? map['nodeId'] ?? '').toString();
      final pubKey = (map['k'] ?? map['publicKeyB64'] ?? '').toString();
      final peerName = (map['n'] ?? map['name'] ?? peerId).toString();
      final peerIp = (map['a'] ?? map['ip'] ?? '').toString();
      final peerIroh = (map['r'] ?? '').toString();
      final peerPort = (map['p'] ?? map['port'] ?? messagePort) as int;
      if (peerId.isEmpty || pubKey.isEmpty || peerId == _myNodeId) return false;
      final peer = PeerContact(
        nodeId: peerId,
        name: peerName,
        publicKeyB64: pubKey,
        irohId: peerIroh,
        lastIp: peerIp,
        port: peerPort,
        lastSeenMs: DateTime.now().millisecondsSinceEpoch,
      );
      setState(() {
        _contacts[peer.nodeId] = peer;
        _tabIndex = 0;
      });
      await _saveLocalData();
      await _sendHandshakeToPeer(peer);
      await _broadcastEncryptedPresence();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _openQrScanner() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) return;
    if (!mounted) return;
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => QrScannerScreen(isArabic: ar)),
    );
    if (scanned != null && scanned.isNotEmpty) {
      final ok = await _processInviteString(scanned);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? (ar ? '✅ تمت إضافة جهة الاتصال بنجاح!' : '✅ Contact added!')
            : (ar ? '❌ رمز QR غير صالح' : '❌ Invalid QR code')),
      ));
    }
  }

  void _showNewChatSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF2563EB)),
                ),
                title: Text(ar ? 'مسح باركود بالكاميرا' : 'Scan QR with Camera',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openQrScanner();
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.qr_code_2_rounded, color: Color(0xFF2563EB)),
                ),
                title: Text(ar ? 'إظهار باركودي' : 'Show My QR Code',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _tabIndex = 1);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.paste_rounded, color: Color(0xFF2563EB)),
                ),
                title: Text(ar ? 'لصق رابط أو كود دعوة' : 'Paste Invite Link',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showPasteCodeDialog();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPasteCodeDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ar ? 'لصق رابط الدعوة' : 'Paste Invite Link'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'p2pdirect://...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ar ? 'إلغاء' : 'Cancel')),
          FilledButton(
            onPressed: () async {
              final ok = await _processInviteString(ctrl.text);
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(ar ? 'إضافة' : 'Add'),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _compressAvatarBytes(Uint8List rawBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(rawBytes, targetWidth: 256);
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null) return byteData.buffer.asUint8List();
    } catch (_) {}
    return rawBytes;
  }

  Future<void> _pickMyAvatar() async {
    await Permission.photos.request();
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    if (res == null || res.files.single.path == null) return;
    final rawBytes = await File(res.files.single.path!).readAsBytes();
    final compactBytes = await _compressAvatarBytes(rawBytes);

    if (_myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync()) {
      await FileImage(File(_myAvatarPath)).evict();
      try { await File(_myAvatarPath).delete(); } catch (_) {}
    }
    final dir = await getApplicationDocumentsDirectory();
    final dest = File('${dir.path}/my_avatar_${DateTime.now().millisecondsSinceEpoch}.png');
    await dest.writeAsBytes(compactBytes);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('avatar_path', dest.path);
    setState(() => _myAvatarPath = dest.path);
    await _syncProfileToAllPeers();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ar ? '✅ تم تحديث صورتك الشخصية ومزامنتها فوراً!' : '✅ Profile photo updated & synced!'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.shield_rounded, color: Color(0xFF2563EB)),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ar ? 'المحادثات' : 'Chats',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  Text(
                    ar ? 'متصل مباشر' : 'Direct Connected',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF2563EB)),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              tooltip: ar ? 'مسح باركود صديق' : 'Scan Friend QR',
              onPressed: _openQrScanner,
            ),
            IconButton(
              icon: const Icon(Icons.paste_rounded),
              tooltip: ar ? 'لصق رابط' : 'Paste Link',
              onPressed: _showPasteCodeDialog,
            ),
          ],
        ),
        body: IndexedStack(
          index: _tabIndex,
          children: [_buildChatsTab(), _buildIdentityTab()],
        ),
        floatingActionButton: _tabIndex == 0
            ? FloatingActionButton.extended(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                onPressed: _showNewChatSheet,
                icon: const Icon(Icons.edit_square),
                label: Text(ar ? 'محادثة جديدة' : 'New Chat'),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          backgroundColor: const Color(0xFFF7F8FA),
          indicatorColor: const Color(0xFFDBEAFE),
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: const Icon(Icons.chat_bubble_rounded, color: Color(0xFF1E40AF)),
              label: ar ? 'المحادثات' : 'Chats',
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings_rounded, color: Color(0xFF1E40AF)),
              label: ar ? 'الإعدادات' : 'Settings',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendReactionToPeer(
      PeerContact peer, ChatMessage targetMsg, String? emoji) async {
    setState(() {
      targetMsg.reaction = emoji;
    });
    await _saveLocalData();
    await _sendCallSignal(peer, 'REACT', {
      'targetMsgId': targetMsg.id,
      'emoji': emoji ?? '',
    });
  }

  Future<void> _sendCallSignal(
      PeerContact peer, String signalKind, Map<String, dynamic> payload) async {
    final cipherJson =
        _crypto.encryptText(_mySecretKey, peer.publicKeyB64, jsonEncode(payload));
    final env = jsonEncode({
      'kind': signalKind,
      'msgId': 'call_${DateTime.now().microsecondsSinceEpoch}',
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'packet': cipherJson,
    });
    if (peer.lastIp.isNotEmpty) {
      try {
        final socket = await Socket.connect(peer.lastIp, peer.port,
            timeout: const Duration(seconds: 2));
        socket.add(utf8.encode(env));
        await socket.flush();
        await socket.close();
        return;
      } catch (_) {}
    }
    if (peer.irohId.isNotEmpty) {
      try {
        final target = peer.irohId;
        await Isolate.run(
            () => RustCryptoBridge().sendIrohEnvelope(target, env));
      } catch (_) {}
    }
  }

  void _handleCallSignal(
      String kind, String fromId, String fromName, Map<String, dynamic> data) {
    final peer = _contacts[fromId];
    if (peer == null || !mounted) return;
    if (kind == 'CALL_OFFER') {
      final isVideo = data['video'] == true;
      final sdp = (data['sdp'] ?? '').toString();
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => DirectCallScreen(
            peer: peer,
            isIncoming: true,
            isVideo: isVideo,
            remoteOfferSdp: sdp,
            isArabic: ar,
            onSendSignal: (k, p) => _sendCallSignal(peer, k, p),
          ),
        ),
      );
    } else {
      DirectCallBus.instance.dispatch(fromId, kind, data);
    }
  }

  void _startOutgoingCall(PeerContact peer, {required bool isVideo}) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => DirectCallScreen(
          peer: peer,
          isIncoming: false,
          isVideo: isVideo,
          isArabic: ar,
          onSendSignal: (k, p) => _sendCallSignal(peer, k, p),
        ),
      ),
    );
  }

  Widget _buildChatsTab() {
    final list = _contacts.values.toList();
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(
                  color: Color(0xFFDBEAFE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.qr_code_scanner_rounded,
                    size: 54, color: Color(0xFF1E40AF)),
              ),
              const SizedBox(height: 18),
              Text(
                ar ? 'لا توجد محادثات بعد' : 'No chats yet',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
              const SizedBox(height: 8),
              Text(
                ar
                    ? 'امسح باركود صديقك بالكاميرا لإضافته وبدء المحادثة فوراً'
                    : 'Scan your friend\'s QR code with the camera to start chatting',
                textAlign: TextAlign.center,
                style: const TextStyle(height: 1.5, color: Color(0xFF475569), fontSize: 13.5),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 6, bottom: 96),
      itemCount: list.length,
      separatorBuilder: (_, __) => const Divider(
        height: 1,
        thickness: 0.6,
        indent: 84,
        endIndent: 16,
        color: Color(0xFFD6D0C4),
      ),
      itemBuilder: (ctx, i) {
        final peer = list[i];
        final peerMsgs = _messages.where((m) => m.peerNodeId == peer.nodeId).toList();
        final lastMsg = peerMsgs.isNotEmpty ? peerMsgs.last : null;
        final hasPeerAv = peer.avatarPath.isNotEmpty && File(peer.avatarPath).existsSync();
        final preview = lastMsg != null
            ? (lastMsg.isAudio
                ? (ar ? '🎤 رسالة صوتية' : '🎤 Voice message')
                : lastMsg.isVideo
                    ? (ar ? '🎬 مقطع فيديو' : '🎬 Video')
                    : lastMsg.fileName != null
                        ? (ar ? '📷 صورة' : '📷 Photo')
                        : lastMsg.text)
            : (peer.status.isNotEmpty
                ? peer.status
                : (ar ? 'اضغط لبدء المحادثة' : 'Tap to start chat'));
        final timeStr = lastMsg != null
            ? '${DateTime.fromMillisecondsSinceEpoch(lastMsg.timestampMs).hour.toString().padLeft(2, '0')}:${DateTime.fromMillisecondsSinceEpoch(lastMsg.timestampMs).minute.toString().padLeft(2, '0')}'
            : '';

        return InkWell(
          onTap: () {
            _activeChatPeerId = peer.nodeId;
            SharedPreferences.getInstance()
                .then((p) => p.setString('active_chat_peer', peer.nodeId));
            _notifications.cancel(_peerNotifId(peer.nodeId));
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DirectChatScreen(
                  peer: peer,
                  allPeers: _contacts.values.toList(),
                  isArabic: ar,
                  messages: _messages,
                  onReactToMessage: (msg, emoji) => _sendReactionToPeer(peer, msg, emoji),
                  onVoiceCall: () => _startOutgoingCall(peer, isVideo: false),
                  onVideoCall: () => _startOutgoingCall(peer, isVideo: true),
                  onForwardToPeer: (targetPeer, fPath, fName) =>
                      _sendMessageToPeer(targetPeer, '',
                          fileName: fName, filePath: fPath),
                  onSend: (txt, {fileName, filePath}) => _sendMessageToPeer(
                      peer, txt,
                      fileName: fileName, filePath: filePath),
                ),
              ),
            ).then((_) {
              _activeChatPeerId = null;
              SharedPreferences.getInstance()
                  .then((p) => p.remove('active_chat_peer'));
              if (mounted) setState(() {});
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: const Color(0xFFDBEAFE),
                  backgroundImage:
                      hasPeerAv ? FileImage(File(peer.avatarPath)) : null,
                  child: hasPeerAv
                      ? null
                      : Text(
                          peer.name.isNotEmpty ? peer.name[0] : 'P',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 19,
                              color: Color(0xFF1E40AF)),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              peer.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16.5,
                                  color: Color(0xFF1E1B16)),
                            ),
                          ),
                          if (timeStr.isNotEmpty)
                            Text(
                              timeStr,
                              style: const TextStyle(
                                  fontSize: 12, color: Color(0xFF78716C)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (lastMsg != null && lastMsg.isMe) ...[
                            Icon(
                              lastMsg.delivered
                                  ? Icons.done_all_rounded
                                  : Icons.access_time_rounded,
                              size: 16,
                              color: lastMsg.delivered
                                  ? const Color(0xFF2563EB)
                                  : const Color(0xFF78716C),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xFF57534E), fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIdentityTab() {
    final qrData = _myNodeId.isEmpty ? 'P2P' : _buildCompactQrPayload();
    final hasAvatar = _myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync();
    final quickStatuses = ar
        ? ['متاح للمحادثة', 'مشغول حالياً', 'في العمل', 'في المنزل']
        : ['Available', 'Busy', 'At work', 'At home'];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickMyAvatar,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: const Color(0xFFDBEAFE),
                        backgroundImage: hasAvatar ? FileImage(File(_myAvatarPath)) : null,
                        child: hasAvatar
                            ? null
                            : Text(
                                _myName.isNotEmpty ? _myName[0] : 'A',
                                style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1E40AF)),
                              ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.camera_alt_rounded,
                              size: 16, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  ar ? 'اضغط على الصورة لتغيير صورتك الشخصية' : 'Tap photo to change avatar',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: ar ? 'الاسم الظاهر' : 'Display Name',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _statusCtrl,
                  decoration: InputDecoration(
                    labelText: ar ? 'رسالة الحالة' : 'Status Message',
                    prefixIcon: const Icon(Icons.info_outline_rounded),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: quickStatuses
                      .map((st) => ActionChip(
                            label: Text(st, style: const TextStyle(fontSize: 12)),
                            backgroundColor: const Color(0xFFF1F5F9),
                            onPressed: () => setState(() => _statusCtrl.text = st),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        padding: const EdgeInsets.symmetric(vertical: 12)),
                    onPressed: () async {
                      final newName = _nameCtrl.text.trim();
                      final newStatus = _statusCtrl.text.trim();
                      if (newName.isEmpty) return;
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString('display_name', newName);
                      await prefs.setString('display_status', newStatus);
                      setState(() {
                        _myName = newName;
                        _myStatus = newStatus;
                      });
                      await _broadcastEncryptedPresence();
                      await _syncProfileToAllPeers();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(ar
                              ? '✅ تم حفظ الملف الشخصي ومزامنته فوراً!'
                              : '✅ Profile saved & synced!')));
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: Text(ar ? 'حفظ الملف الشخصي' : 'Save Profile'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(
                  ar ? 'باركود الدعوة الخاص بك' : 'Your Invite QR Code',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.25), width: 2),
                  ),
                  child: QrImageView(
                    data: qrData,
                    version: QrVersions.auto,
                    size: 200,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  'ID: $_myNodeId',
                  style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 15,
                      color: Color(0xFF2563EB),
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: qrData));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(ar ? '✅ تم نسخ رابط الدعوة المباشر' : '✅ Invite link copied')));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(ar ? 'نسخ رابط الدعوة' : 'Copy Invite Link'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent),
            title: Text(ar ? 'حذف جميع الرسائل من الهاتف نهائياً' : 'Wipe All Local Messages'),
            onTap: () async {
              setState(() => _messages.clear());
              await _saveLocalData();
            },
          ),
        ),
      ],
    );
  }
}

class QrScannerScreen extends StatefulWidget {
  final bool isArabic;
  const QrScannerScreen({super.key, required this.isArabic});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _camCtrl = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    autoStart: true,
  );
  bool _done = false;

  @override
  void dispose() {
    _camCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickQrFromGallery() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    if (res == null || res.files.single.path == null) return;
    final capture = await _camCtrl.analyzeImage(res.files.single.path!);
    if (capture == null || _done) return;
    for (final barcode in capture.barcodes) {
      final val = barcode.rawValue ?? '';
      if (val.startsWith('p2pdirect://') || val.startsWith('P2P://')) {
        _done = true;
        if (mounted) Navigator.pop(context, val);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'وجّه الكاميرا نحو باركود صديقك' : 'Scan Friend QR Code'),
        actions: [
          IconButton(icon: const Icon(Icons.flash_on_rounded), onPressed: () => _camCtrl.toggleTorch()),
          IconButton(icon: const Icon(Icons.photo_library_rounded), onPressed: _pickQrFromGallery),
        ],
      ),
      body: MobileScanner(
        controller: _camCtrl,
        onDetect: (capture) {
          if (_done) return;
          for (final barcode in capture.barcodes) {
            final val = barcode.rawValue ?? '';
            if (val.startsWith('p2pdirect://') || val.startsWith('P2P://')) {
              _done = true;
              Navigator.pop(context, val);
              break;
            }
          }
        },
      ),
    );
  }
}

class AudioBubblePlayer extends StatefulWidget {
  final String filePath;
  final bool isMe;
  final bool isArabic;

  const AudioBubblePlayer({
    super.key,
    required this.filePath,
    required this.isMe,
    required this.isArabic,
  });

  @override
  State<AudioBubblePlayer> createState() => _AudioBubblePlayerState();
}

class _AudioBubblePlayerState extends State<AudioBubblePlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player.onPlayerStateChanged.listen((st) {
      if (mounted) setState(() => _playing = st == PlayerState.playing);
    });
    _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _pos = p);
    });
    _player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _pos = Duration.zero);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = _dur.inMilliseconds > 0 ? _dur.inMilliseconds.toDouble() : 1.0;
    final valMs = _pos.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(
            _playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
            color: const Color(0xFF2563EB),
            size: 34,
          ),
          onPressed: () async {
            if (_playing) {
              await _player.pause();
            } else {
              await _player.play(DeviceFileSource(widget.filePath));
            }
          },
        ),
        SizedBox(
          width: 140,
          child: Slider(
            value: valMs,
            max: maxMs,
            activeColor: const Color(0xFF2563EB),
            onChanged: (v) async {
              await _player.seek(Duration(milliseconds: v.toInt()));
            },
          ),
        ),
        Text(
          '${_pos.inMinutes}:${(_pos.inSeconds % 60).toString().padLeft(2, '0')}',
          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
        ),
      ],
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  final PeerContact peer;
  final List<PeerContact> allPeers;
  final bool isArabic;
  final List<ChatMessage> messages;
  final Future<void> Function(ChatMessage msg, String? emoji) onReactToMessage;
  final VoidCallback onVoiceCall;
  final VoidCallback onVideoCall;
  final Future<void> Function(PeerContact target, String filePath, String fileName)
      onForwardToPeer;
  final Future<void> Function(String text, {String? fileName, String? filePath}) onSend;

  const DirectChatScreen({
    super.key,
    required this.peer,
    required this.allPeers,
    required this.isArabic,
    required this.messages,
    required this.onReactToMessage,
    required this.onVoiceCall,
    required this.onVideoCall,
    required this.onForwardToPeer,
    required this.onSend,
  });

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _recorder = AudioRecorder();
  final _picker = ImagePicker();
  Timer? _refreshTimer;
  Timer? _recTimer;
  bool _isRecording = false;
  int _recSeconds = 0;

  void _jumpToLatest() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(0.0,
          duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    }
  }

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _recTimer?.cancel();
    _recorder.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _showBubbleReactionBar(ChatMessage m) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Center(
          heightFactor: 1,
          child: Container(
            margin: const EdgeInsets.only(bottom: 24),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [
                BoxShadow(color: Colors.black38, blurRadius: 14, offset: Offset(0, 6)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final emoji in ['❤️', '👍', '😂', '😮', '😢', '🙏'])
                  InkWell(
                    onTap: () async {
                      Navigator.pop(ctx);
                      final next = (m.reaction == emoji) ? null : emoji;
                      await widget.onReactToMessage(m, next);
                      if (mounted) setState(() {});
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: Text(emoji, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fmtTime(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _toggleVoiceRecord() async {
    if (_isRecording) {
      _recTimer?.cancel();
      final path = await _recorder.stop();
      setState(() {
        _isRecording = false;
        _recSeconds = 0;
      });
      if (path != null && File(path).existsSync()) {
        final name = 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await widget.onSend('', fileName: name, filePath: path);
        setState(() {});
        _jumpToLatest();
      }
    } else {
      final perm = await Permission.microphone.request();
      if (!perm.isGranted) return;
      final dir = await getTemporaryDirectory();
      final outPath = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: outPath);
      setState(() {
        _isRecording = true;
        _recSeconds = 0;
      });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recSeconds++);
      });
    }
  }

  Future<void> _cancelVoiceRecord() async {
    _recTimer?.cancel();
    final path = await _recorder.stop();
    if (path != null && File(path).existsSync()) {
      try { await File(path).delete(); } catch (_) {}
    }
    setState(() {
      _isRecording = false;
      _recSeconds = 0;
    });
  }

  void _openCameraOptions() {
    final ar = widget.isArabic;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.photo_camera_rounded, color: Color(0xFF2563EB)),
                ),
                title: Text(ar ? 'التقاط صورة بالكاميرا' : 'Take Photo',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final photo = await _picker.pickImage(
                      source: ImageSource.camera, imageQuality: 82);
                  if (photo != null) {
                    await widget.onSend(_msgCtrl.text.trim(),
                        fileName: photo.name, filePath: photo.path);
                    _msgCtrl.clear();
                    setState(() {});
                    _jumpToLatest();
                  }
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.videocam_rounded, color: Color(0xFF2563EB)),
                ),
                title: Text(ar ? 'تصوير فيديو بالكاميرا' : 'Record Video',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final vid = await _picker.pickVideo(
                      source: ImageSource.camera,
                      maxDuration: const Duration(seconds: 45));
                  if (vid != null) {
                    await widget.onSend(_msgCtrl.text.trim(),
                        fileName: vid.name, filePath: vid.path);
                    _msgCtrl.clear();
                    setState(() {});
                    _jumpToLatest();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final chatMsgs = widget.messages
        .where((m) => m.peerNodeId == widget.peer.nodeId)
        .toList()
        .reversed
        .toList();

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        title: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PeerMediaScreen(
                  peer: widget.peer, isArabic: ar, messages: widget.messages),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.peer.name, style: const TextStyle(fontSize: 16)),
              Text(
                widget.peer.isOnline
                    ? (ar ? 'متصل الآن • اضغط للوسائط' : 'Online • Tap for Media')
                    : (ar ? 'غير متصل حالياً • اضغط للوسائط' : 'Offline • Tap for Media'),
                style: TextStyle(
                    fontSize: 11,
                    color: widget.peer.isOnline
                        ? const Color(0xFF2563EB)
                        : const Color(0xFFD97706)),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.videocam_rounded, color: Color(0xFF2563EB)),
            tooltip: ar ? 'مكالمة فيديو' : 'Video Call',
            onPressed: widget.onVideoCall,
          ),
          IconButton(
            icon: const Icon(Icons.call_rounded, color: Color(0xFF2563EB)),
            tooltip: ar ? 'مكالمة صوتية' : 'Voice Call',
            onPressed: widget.onVoiceCall,
          ),
          IconButton(
            icon: const Icon(Icons.perm_media_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PeerMediaScreen(
                    peer: widget.peer, isArabic: ar, messages: widget.messages),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              reverse: true,
              padding: const EdgeInsets.all(14),
              itemCount: chatMsgs.length,
              itemBuilder: (ctx, i) {
                final m = chatMsgs[i];
                final fileExists = m.filePath != null && File(m.filePath!).existsSync();
                final hasValidImage = m.isImage && fileExists;
                final hasValidAudio = m.isAudio && fileExists;

                return Align(
                  alignment: m.isMe
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: GestureDetector(
                    onLongPress: () => _showBubbleReactionBar(m),
                    child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: (hasValidImage || m.isVideo)
                        ? const EdgeInsets.all(3)
                        : const EdgeInsets.all(10),
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.78),
                    decoration: BoxDecoration(
                      color: m.isMe ? const Color(0xFFDBEAFE) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: m.isMe
                          ? null
                          : Border.all(color: const Color(0xFFE5E7EB), width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (hasValidImage)
                          GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FullscreenImageViewer(
                                  imagePath: m.filePath!,
                                  senderName: m.isMe ? (ar ? 'أنت' : 'You') : widget.peer.name,
                                  sentTime: _fmtTime(m.timestampMs),
                                  isArabic: ar,
                                  allPeers: widget.allPeers,
                                  onForwardToPeer: (target) => widget.onForwardToPeer(
                                    target,
                                    m.filePath!,
                                    m.fileName ?? 'photo.jpg',
                                  ),
                                  currentReaction: m.reaction,
                                  onReact: (emoji) async {
                                    await widget.onReactToMessage(m, emoji);
                                    if (mounted) setState(() {});
                                  },
                                  onQuickReply: (replyTxt) async {
                                    await widget.onSend(
                                        '📷 ${ar ? "رد على صورة" : "Photo reply"}: $replyTxt');
                                    if (mounted) setState(() {});
                                    _jumpToLatest();
                                  },
                                  onSendEdited: (editedPath) async {
                                    await widget.onSend('',
                                        fileName: 'edited_${DateTime.now().millisecondsSinceEpoch}.jpg',
                                        filePath: editedPath);
                                    if (mounted) setState(() {});
                                    _jumpToLatest();
                                  },
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(File(m.filePath!),
                                  width: 230, height: 230, fit: BoxFit.cover),
                            ),
                          )
                        else if (hasValidAudio)
                          AudioBubblePlayer(
                              filePath: m.filePath!, isMe: m.isMe, isArabic: ar)
                        else if (m.isVideo && fileExists)
                          GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FullscreenVideoPlayer(
                                  videoPath: m.filePath!,
                                  senderName: m.isMe ? (ar ? 'أنت' : 'You') : widget.peer.name,
                                  sentTime: _fmtTime(m.timestampMs),
                                  isArabic: ar,
                                ),
                              ),
                            ),
                            child: Container(
                              width: 220,
                              height: 140,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  const Icon(Icons.play_circle_fill_rounded,
                                      size: 56, color: Colors.white),
                                  Positioned(
                                    bottom: 8,
                                    left: 10,
                                    right: 10,
                                    child: Text(
                                      ar ? 'اضغط لتشغيل الفيديو' : 'Tap to play video',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white70, fontSize: 11.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (m.fileName != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.insert_drive_file_rounded,
                                size: 20,
                                color: Color(0xFF2563EB),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(m.fileName!,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A))),
                              ),
                            ],
                          ),
                        if (m.text.isNotEmpty)
                          Padding(
                            padding: EdgeInsets.only(
                                top: (hasValidImage || hasValidAudio) ? 6 : 0,
                                left: 4,
                                right: 4),
                            child: Text(m.text,
                                style: const TextStyle(
                                    fontSize: 15.5, color: Color(0xFF0F172A))),
                          ),
                        const SizedBox(height: 3),
                        Padding(
                          padding: (hasValidImage || m.isVideo)
                              ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                              : EdgeInsets.zero,
                          child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_fmtTime(m.timestampMs),
                                style: const TextStyle(
                                    fontSize: 10.5, color: Color(0xFF64748B))),
                            if (m.isMe) ...[
                              const SizedBox(width: 4),
                              Icon(
                                m.delivered
                                    ? Icons.done_all_rounded
                                    : Icons.schedule_rounded,
                                size: 15,
                                color: m.delivered
                                    ? const Color(0xFF2563EB)
                                    : Colors.grey,
                              ),
                            ],
                          ],
                          ),
                        ),
                        if (m.reaction != null && m.reaction!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: GestureDetector(
                              onTap: () => widget.onReactToMessage(m, null),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: const Color(0xFFD6D0C4)),
                                ),
                                child: Text(m.reaction!,
                                    style: const TextStyle(fontSize: 15)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFF7F8FA),
                border: Border(top: BorderSide(color: Color(0xFFE5E7EB), width: 1)),
              ),
              child: Row(
                children: [
                  // 1. Attachment (+) button
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded,
                        color: Color(0xFF2563EB), size: 26),
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        backgroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                        ),
                        builder: (ctx) => SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFDBEAFE),
                                    child: Icon(Icons.photo_library_rounded, color: Color(0xFF2563EB)),
                                  ),
                                  title: Text(ar ? 'صورة أو فيديو من المعرض' : 'Gallery Photo or Video',
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    await Permission.photos.request();
                                    final res = await FilePicker.platform.pickFiles(type: FileType.media);
                                    if (res != null && res.files.single.path != null) {
                                      await widget.onSend(_msgCtrl.text.trim(),
                                          fileName: res.files.single.name,
                                          filePath: res.files.single.path);
                                      _msgCtrl.clear();
                                      setState(() {});
                                      _jumpToLatest();
                                    }
                                  },
                                ),
                                ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFDBEAFE),
                                    child: Icon(Icons.insert_drive_file_rounded, color: Color(0xFF2563EB)),
                                  ),
                                  title: Text(ar ? 'ملف أو مستند' : 'Document or File',
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    final res = await FilePicker.platform.pickFiles(type: FileType.any);
                                    if (res != null && res.files.single.path != null) {
                                      await widget.onSend(_msgCtrl.text.trim(),
                                          fileName: res.files.single.name,
                                          filePath: res.files.single.path);
                                      _msgCtrl.clear();
                                      setState(() {});
                                      _jumpToLatest();
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  // 2. Camera button (Photo & Video)
                  IconButton(
                    icon: const Icon(Icons.camera_alt_rounded,
                        color: Color(0xFF2563EB), size: 25),
                    onPressed: _openCameraOptions,
                  ),
                  // 3. Text input or Recording banner
                  Expanded(
                    child: _isRecording
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.fiber_manual_record_rounded,
                                    color: Colors.red, size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  '${ar ? 'جارٍ التسجيل' : 'Recording'} ${_recSeconds}s',
                                  style: const TextStyle(
                                      color: Colors.red, fontWeight: FontWeight.bold),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: _cancelVoiceRecord,
                                  child: Text(ar ? 'إلغاء' : 'Cancel',
                                      style: const TextStyle(color: Colors.black54)),
                                ),
                              ],
                            ),
                          )
                        : TextField(
                            controller: _msgCtrl,
                            onTap: _jumpToLatest,
                            style: const TextStyle(color: Color(0xFF0F172A)),
                            decoration: InputDecoration(
                              hintText: ar ? 'اكتب رسالة...' : 'Type a message...',
                              hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide.none),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                            ),
                          ),
                  ),
                  const SizedBox(width: 4),
                  // 4. Microphone button right next to Send button on the left side!
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: _isRecording
                        ? Colors.red
                        : const Color(0xFFDBEAFE),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                        color: _isRecording ? Colors.white : const Color(0xFF2563EB),
                        size: 22,
                      ),
                      onPressed: _toggleVoiceRecord,
                    ),
                  ),
                  const SizedBox(width: 6),
                  // 5. Send button on the far left side
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFF2563EB),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                      onPressed: () async {
                        if (_isRecording) {
                          await _toggleVoiceRecord();
                          return;
                        }
                        final t = _msgCtrl.text.trim();
                        if (t.isEmpty) return;
                        _msgCtrl.clear();
                        await widget.onSend(t);
                        setState(() {});
                        _jumpToLatest();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PeerMediaScreen extends StatelessWidget {
  final PeerContact peer;
  final bool isArabic;
  final List<ChatMessage> messages;

  const PeerMediaScreen({
    super.key,
    required this.peer,
    required this.isArabic,
    required this.messages,
  });

  @override
  Widget build(BuildContext context) {
    final ar = isArabic;
    final peerMsgs = messages.where((m) => m.peerNodeId == peer.nodeId).toList();
    final photos = peerMsgs
        .where((m) => m.isImage && m.filePath != null && File(m.filePath!).existsSync())
        .toList()
        .reversed
        .toList();
    final files = peerMsgs
        .where((m) => !m.isImage && m.fileName != null)
        .toList()
        .reversed
        .toList();
    final hasAv = peer.avatarPath.isNotEmpty && File(peer.avatarPath).existsSync();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(peer.name),
          bottom: TabBar(
            labelColor: const Color(0xFF2563EB),
            unselectedLabelColor: const Color(0xFF64748B),
            indicatorColor: const Color(0xFF2563EB),
            tabs: [
              Tab(text: ar ? 'الصور (${photos.length})' : 'Photos (${photos.length})'),
              Tab(text: ar ? 'الملفات والصوت (${files.length})' : 'Files & Audio (${files.length})'),
            ],
          ),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              color: Colors.white,
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: const Color(0xFFDBEAFE),
                    backgroundImage: hasAv ? FileImage(File(peer.avatarPath)) : null,
                    child: hasAv
                        ? null
                        : Text(
                            peer.name.isNotEmpty ? peer.name[0] : 'P',
                            style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E40AF)),
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(peer.name,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  if (peer.status.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(peer.status,
                        style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                  ],
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  photos.isEmpty
                      ? Center(child: Text(ar ? 'لا توجد صور مشتركة بعد' : 'No shared photos yet'))
                      : GridView.builder(
                          padding: const EdgeInsets.all(10),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 6,
                            mainAxisSpacing: 6,
                          ),
                          itemCount: photos.length,
                          itemBuilder: (ctx, i) {
                            final p = photos[i];
                            return GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => FullscreenImageViewer(
                                    imagePath: p.filePath!,
                                    senderName: p.isMe ? (ar ? 'أنت' : 'You') : peer.name,
                                    sentTime: '${DateTime.fromMillisecondsSinceEpoch(p.timestampMs).hour.toString().padLeft(2, '0')}:${DateTime.fromMillisecondsSinceEpoch(p.timestampMs).minute.toString().padLeft(2, '0')}',
                                    isArabic: ar,
                                  ),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(File(p.filePath!), fit: BoxFit.cover),
                              ),
                            );
                          },
                        ),
                  files.isEmpty
                      ? Center(child: Text(ar ? 'لا توجد ملفات مشتركة بعد' : 'No shared files yet'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: files.length,
                          itemBuilder: (ctx, i) {
                            final f = files[i];
                            final dt = DateTime.fromMillisecondsSinceEpoch(f.timestampMs);
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFFDBEAFE),
                                  child: Icon(
                                    f.isAudio
                                        ? Icons.mic_rounded
                                        : Icons.insert_drive_file_rounded,
                                    color: const Color(0xFF2563EB),
                                  ),
                                ),
                                title: Text(f.fileName ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'),
                              ),
                            );
                          },
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _saveMediaToPublicGallery(
    BuildContext context, String sourcePath, bool isVideo, bool ar) async {
  try {
    final folder = isVideo
        ? '/storage/emulated/0/Movies/P2P Direct'
        : '/storage/emulated/0/Pictures/P2P Direct';
    final dir = Directory(folder);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final ext = sourcePath.split('.').last;
    final dest = File('$folder/P2P_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await File(sourcePath).copy(dest.path);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ar ? '✅ تم الحفظ في معرض الهاتف بنجاح!' : '✅ Saved to phone gallery!'),
      ));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ar ? 'تعذر الحفظ، يرجى التحقق من إذن الوسائط' : 'Could not save media'),
      ));
    }
  }
}

class FullscreenImageViewer extends StatefulWidget {
  final String imagePath;
  final String senderName;
  final String sentTime;
  final bool isArabic;
  final List<PeerContact> allPeers;
  final String? currentReaction;
  final Future<void> Function(String? emoji)? onReact;
  final Future<void> Function(PeerContact target)? onForwardToPeer;
  final Future<void> Function(String replyText)? onQuickReply;
  final Future<void> Function(String editedPath)? onSendEdited;

  const FullscreenImageViewer({
    super.key,
    required this.imagePath,
    required this.senderName,
    required this.sentTime,
    required this.isArabic,
    this.allPeers = const [],
    this.currentReaction,
    this.onReact,
    this.onForwardToPeer,
    this.onQuickReply,
    this.onSendEdited,
  });

  @override
  State<FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<FullscreenImageViewer> {
  final TextEditingController _replyCtrl = TextEditingController();
  bool _showReactionPicker = false;
  String? _activeReaction;

  @override
  void initState() {
    super.initState();
    _activeReaction = widget.currentReaction;
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor(BuildContext context) async {
    final ar = widget.isArabic;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (editorCtx) => ProImageEditor.file(
          File(widget.imagePath),
          configs: ProImageEditorConfigs(
            i18n: ar
                ? const I18n(
                    various: I18nVarious(
                      loadingDialogMsg: 'جارٍ المعالجة...',
                      closeEditorWarningTitle: 'إغلاق المحرر؟',
                      closeEditorWarningMessage: 'هل تريد الخروج وتجاهل التعديلات؟',
                      closeEditorWarningConfirmBtn: 'نعم، خروج',
                      closeEditorWarningCancelBtn: 'إلغاء',
                    ),
                    paintEditor: I18nPaintEditor(
                      bottomNavigationBarText: 'رسم',
                      freestyle: 'حر',
                      arrow: 'سهم',
                      line: 'خط',
                      rectangle: 'مربع',
                      circle: 'دائرة',
                      dashLine: 'خط متقطع',
                      blur: 'تمويه',
                      pixelate: 'بكسلة',
                      lineWidth: 'السُمك',
                      eraser: 'ممحاة',
                      toggleFill: 'تعبئة',
                      changeOpacity: 'الشفافية',
                      undo: 'تراجع',
                      redo: 'إعادة',
                      done: 'تم',
                      back: 'رجوع',
                    ),
                    textEditor: I18nTextEditor(
                      inputHintText: 'اكتب نصاً...',
                      bottomNavigationBarText: 'نص',
                      back: 'رجوع',
                      done: 'تم',
                      textAlign: 'محاذاة',
                      fontScale: 'حجم الخط',
                      backgroundMode: 'الخلفية',
                    ),
                    cropRotateEditor: I18nCropRotateEditor(
                      bottomNavigationBarText: 'قص وتدوير',
                      rotate: 'تدوير',
                      flip: 'قلب',
                      ratio: 'الأبعاد',
                      back: 'رجوع',
                      done: 'تم',
                      reset: 'إعادة ضبط',
                    ),
                    tuneEditor: I18nTuneEditor(
                      bottomNavigationBarText: 'الألوان',
                      back: 'رجوع',
                      done: 'تم',
                      brightness: 'السطوع',
                      contrast: 'التباين',
                      saturation: 'التشبع',
                      exposure: 'التعريض',
                      hue: 'درجة اللون',
                      temperature: 'الحرارة',
                      sharpness: 'الحدة',
                      fade: 'بهتان',
                    ),
                    filterEditor: I18nFilterEditor(
                      bottomNavigationBarText: 'فلاتر',
                      back: 'رجوع',
                      done: 'تم',
                      filters: I18nFilters(none: 'أصلي'),
                    ),
                    blurEditor: I18nBlurEditor(
                      bottomNavigationBarText: 'تمويه',
                      back: 'رجوع',
                      done: 'تم',
                    ),
                  )
                : const I18n(),
            imageGeneration: const ImageGenerationConfigs(
              outputFormat: OutputFormat.jpg,
              jpegQuality: 88,
              maxOutputSize: Size(1920, 1920),
            ),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List bytes) async {
              try {
                final dir = await getTemporaryDirectory();
                final outFile = File(
                    '${dir.path}/edited_${DateTime.now().millisecondsSinceEpoch}.jpg');
                await outFile.writeAsBytes(bytes);
                if (editorCtx.mounted) Navigator.of(editorCtx).pop();
                if (widget.onSendEdited != null) {
                  await widget.onSendEdited!(outFile.path);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(ar
                          ? '✅ تم إرسال الصورة المعدّلة!'
                          : '✅ Edited image sent!'),
                    ));
                  }
                } else if (context.mounted) {
                  await _saveMediaToPublicGallery(context, outFile.path, false, ar);
                }
              } catch (_) {
                if (editorCtx.mounted) Navigator.of(editorCtx).pop();
              }
            },
          ),
        ),
      ),
    );
  }

  void _showForwardSheet(BuildContext context) {
    final ar = widget.isArabic;
    if (widget.allPeers.isEmpty || widget.onForwardToPeer == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFF5F2EB),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(ar ? 'إعادة توجيه إلى...' : 'Forward to...',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            ...widget.allPeers.map((p) => ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF2563EB),
                    child: Text(p.name.isNotEmpty ? p.name[0] : '?',
                        style: const TextStyle(color: Colors.white)),
                  ),
                  title: Text(p.name),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await widget.onForwardToPeer!(p);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(ar
                            ? '✅ تمت إعادة التوجيه إلى ${p.name}'
                            : '✅ Forwarded to ${p.name}'),
                      ));
                    }
                  },
                )),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.senderName,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Text(widget.sentTime,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          ],
        ),
        actions: [
          if (widget.allPeers.isNotEmpty && widget.onForwardToPeer != null)
            IconButton(
              icon: const Icon(Icons.forward_rounded),
              tooltip: ar ? 'إعادة توجيه' : 'Forward',
              onPressed: () => _showForwardSheet(context),
            ),
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            tooltip: ar ? 'تعديل الصورة' : 'Edit Image',
            onPressed: () => _openEditor(context),
          ),
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: ar ? 'حفظ في المعرض' : 'Save to Gallery',
            onPressed: () => _saveMediaToPublicGallery(context, widget.imagePath, false, ar),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (_showReactionPicker) {
                      setState(() => _showReactionPicker = false);
                    }
                  },
                  child: Center(
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 4.5,
                      child: Image.file(File(widget.imagePath)),
                    ),
                  ),
                ),
              ),
              if (widget.onQuickReply != null)
                Container(
                  color: Colors.black87,
                  padding: EdgeInsets.fromLTRB(
                      12, 8, 12, MediaQuery.of(context).padding.bottom + 8),
                  child: Row(
                    children: [
                      if (widget.onReact != null)
                        InkWell(
                          onTap: () => setState(
                              () => _showReactionPicker = !_showReactionPicker),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _activeReaction != null
                                  ? const Color(0xFF2563EB).withOpacity(0.35)
                                  : Colors.white12,
                              shape: BoxShape.circle,
                            ),
                            child: _activeReaction != null
                                ? Text(_activeReaction!,
                                    style: const TextStyle(fontSize: 18))
                                : const Icon(Icons.add_reaction_outlined,
                                    color: Colors.white, size: 21),
                          ),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _replyCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: ar ? 'رد على الصورة...' : 'Reply to photo...',
                            hintStyle: const TextStyle(color: Colors.white54, fontSize: 13.5),
                            filled: true,
                            fillColor: Colors.white12,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.send_rounded, color: Color(0xFF38BDF8)),
                        onPressed: () async {
                          final txt = _replyCtrl.text.trim();
                          if (txt.isEmpty) return;
                          await widget.onQuickReply!(txt);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
          // Floating upward reaction popup above the input bar
          if (_showReactionPicker && widget.onReact != null)
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 66,
              left: 16,
              right: 16,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: Colors.white24),
                    boxShadow: const [
                      BoxShadow(
                          color: Colors.black54,
                          blurRadius: 16,
                          offset: Offset(0, 6)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final emoji in ['❤️', '👍', '😂', '😮', '😢', '🙏'])
                        InkWell(
                          onTap: () async {
                            final next = (_activeReaction == emoji) ? null : emoji;
                            setState(() {
                              _activeReaction = next;
                              _showReactionPicker = false;
                            });
                            await widget.onReact!(next);
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: _activeReaction == emoji
                                  ? const Color(0xFF2563EB).withOpacity(0.45)
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(emoji, style: const TextStyle(fontSize: 24)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class FullscreenVideoPlayer extends StatefulWidget {
  final String videoPath;
  final String senderName;
  final String sentTime;
  final bool isArabic;

  const FullscreenVideoPlayer({
    super.key,
    required this.videoPath,
    required this.senderName,
    required this.sentTime,
    required this.isArabic,
  });

  @override
  State<FullscreenVideoPlayer> createState() => _FullscreenVideoPlayerState();
}

class _FullscreenVideoPlayerState extends State<FullscreenVideoPlayer> {
  late final VideoPlayerController _ctrl;
  bool _ready = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _ctrl = VideoPlayerController.file(File(widget.videoPath))
      ..initialize().then((_) {
        if (mounted) {
          setState(() => _ready = true);
          _ctrl.play();
        }
      });
    _ctrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.senderName,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Text(widget.sentTime,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: ar ? 'حفظ في المعرض' : 'Save to Gallery',
            onPressed: () => _saveMediaToPublicGallery(context, widget.videoPath, true, ar),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: _ready
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: SizedBox.expand(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _ctrl.value.size.width > 0 ? _ctrl.value.size.width : 1080,
                            height: _ctrl.value.size.height > 0 ? _ctrl.value.size.height : 1920,
                            child: VideoPlayer(_ctrl),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Text(_fmt(_ctrl.value.position),
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: VideoProgressIndicator(
                                _ctrl,
                                allowScrubbing: true,
                                colors: const VideoProgressColors(
                                  playedColor: Color(0xFF2563EB),
                                  bufferedColor: Colors.white24,
                                  backgroundColor: Colors.white12,
                                ),
                              ),
                            ),
                          ),
                          Text(_fmt(_ctrl.value.duration),
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            iconSize: 32,
                            color: Colors.white,
                            icon: const Icon(Icons.replay_10_rounded),
                            onPressed: () {
                              final target = _ctrl.value.position - const Duration(seconds: 10);
                              _ctrl.seekTo(target < Duration.zero ? Duration.zero : target);
                            },
                          ),
                          IconButton(
                            iconSize: 52,
                            color: Colors.white,
                            icon: Icon(_ctrl.value.isPlaying
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_fill_rounded),
                            onPressed: () {
                              setState(() {
                                _ctrl.value.isPlaying ? _ctrl.pause() : _ctrl.play();
                              });
                            },
                          ),
                          IconButton(
                            iconSize: 32,
                            color: Colors.white,
                            icon: const Icon(Icons.forward_10_rounded),
                            onPressed: () {
                              final target = _ctrl.value.position + const Duration(seconds: 10);
                              _ctrl.seekTo(target > _ctrl.value.duration ? _ctrl.value.duration : target);
                            },
                          ),
                          IconButton(
                            iconSize: 28,
                            color: Colors.white,
                            icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                            onPressed: () {
                              setState(() {
                                _ctrl.setVolume(_muted ? 0.0 : 1.0);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : const CircularProgressIndicator(color: Colors.white),
        ),
      ),
    );
  }
}


class DirectCallBus {
  DirectCallBus._();
  static final DirectCallBus instance = DirectCallBus._();
  final List<Map<String, dynamic>> _earlyQueue = [];
  void Function(String peerId, String kind, Map<String, dynamic> data)? _listener;

  set listener(void Function(String peerId, String kind, Map<String, dynamic> data)? fn) {
    _listener = fn;
    if (fn != null && _earlyQueue.isNotEmpty) {
      final copy = List<Map<String, dynamic>>.from(_earlyQueue);
      _earlyQueue.clear();
      for (final item in copy) {
        fn(item['peerId'] as String, item['kind'] as String,
            item['data'] as Map<String, dynamic>);
      }
    }
  }

  void dispatch(String peerId, String kind, Map<String, dynamic> data) {
    if (_listener != null) {
      _listener!(peerId, kind, data);
    } else if (kind == 'CALL_ICE' || kind == 'CALL_ANSWER') {
      _earlyQueue.add({'peerId': peerId, 'kind': kind, 'data': data});
    }
  }
}

class DirectCallScreen extends StatefulWidget {
  final PeerContact peer;
  final bool isIncoming;
  final bool isVideo;
  final String? remoteOfferSdp;
  final bool isArabic;
  final Future<void> Function(String kind, Map<String, dynamic> payload) onSendSignal;

  const DirectCallScreen({
    super.key,
    required this.peer,
    required this.isIncoming,
    required this.isVideo,
    this.remoteOfferSdp,
    required this.isArabic,
    required this.onSendSignal,
  });

  @override
  State<DirectCallScreen> createState() => _DirectCallScreenState();
}

class _DirectCallScreenState extends State<DirectCallScreen> {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  final List<RTCIceCandidate> _pendingRemoteCandidates = [];
  bool _remoteDescSet = false;
  bool _connected = false;
  bool _ringingIncoming = false;
  bool _muted = false;
  bool _speakerOn = true;
  int _seconds = 0;
  Timer? _callTimer;
  Timer? _ringToneTimer;

  void _startRingingFeedback() {
    _ringToneTimer?.cancel();
    _ringToneTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      if (!mounted || _connected) {
        _ringToneTimer?.cancel();
        return;
      }
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
    });
  }

  @override
  void initState() {
    super.initState();
    _ringingIncoming = widget.isIncoming;
    _speakerOn = widget.isVideo;
    _startRingingFeedback();
    _initRenderersAndSignals();
  }

  Future<void> _flushPendingCandidates() async {
    if (_pc == null || !_remoteDescSet) return;
    final list = List<RTCIceCandidate>.from(_pendingRemoteCandidates);
    _pendingRemoteCandidates.clear();
    for (final c in list) {
      try {
        await _pc!.addCandidate(c);
      } catch (_) {}
    }
  }

  Future<void> _initRenderersAndSignals() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    await Permission.microphone.request();
    if (widget.isVideo) {
      await Permission.camera.request();
    }

    DirectCallBus.instance.listener = (peerId, kind, data) async {
      if (peerId != widget.peer.nodeId || !mounted) return;
      if (kind == 'CALL_ANSWER') {
        final sdp = (data['sdp'] ?? '').toString();
        if (_pc != null && sdp.isNotEmpty) {
          await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
          _remoteDescSet = true;
          await _flushPendingCandidates();
          _markConnected();
        }
      } else if (kind == 'CALL_ICE') {
        final cand = data['candidate'] as Map<String, dynamic>?;
        if (cand != null) {
          final ice = RTCIceCandidate(
            cand['candidate']?.toString(),
            cand['sdpMid']?.toString(),
            cand['sdpMLineIndex'] as int?,
          );
          if (_pc != null && _remoteDescSet) {
            await _pc!.addCandidate(ice);
          } else {
            _pendingRemoteCandidates.add(ice);
          }
        }
      } else if (kind == 'CALL_END') {
        _hangup(sendSignal: false);
      }
    };

    if (!widget.isIncoming) {
      await _setupPeerConnection(isCaller: true);
    }
  }

  void _markConnected() {
    if (_connected) return;
    _ringToneTimer?.cancel();
    setState(() {
      _connected = true;
      _ringingIncoming = false;
    });
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  Future<void> _setupPeerConnection({required bool isCaller}) async {
    await WebRTC.initialize(options: {
      'androidAudioConfiguration': AndroidAudioConfiguration.communication.toMap(),
    });

    final config = {
      'iceServers': [
        {'urls': 'stun:google.com'},
        {'urls': 'stun:google.com'},
        {'urls': 'stun:cloudflare.com'},
      ],
      'sdpSemantics': 'unified-plan',
    };
    _pc = await createPeerConnection(config);

    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': widget.isVideo ? {'facingMode': 'user'} : false,
    });
    _localRenderer.srcObject = _localStream;

    for (final track in _localStream!.getTracks()) {
      track.enabled = true;
      await _pc!.addTrack(track, _localStream!);
    }

    _pc!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty && mounted) {
        final stream = event.streams[0];
        for (final at in stream.getAudioTracks()) {
          at.enabled = true;
        }
        setState(() {
          _remoteRenderer.srcObject = stream;
        });
        _markConnected();
      }
    };

    _pc!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        widget.onSendSignal('CALL_ICE', {
          'candidate': {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          }
        });
      }
    };

    _pc!.onConnectionState = (RTCPeerConnectionState state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _markConnected();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _hangup(sendSignal: false);
      }
    };

    for (final t in _localStream!.getAudioTracks()) { await Helper.setMicrophoneMute(false, t); }
    await Helper.setSpeakerphoneOn(_speakerOn);

    if (isCaller) {
      final offer = await _pc!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.isVideo,
      });
      await _pc!.setLocalDescription(offer);
      await widget.onSendSignal('CALL_OFFER', {
        'video': widget.isVideo,
        'sdp': offer.sdp,
      });
    } else if (widget.remoteOfferSdp != null) {
      await _pc!.setRemoteDescription(
          RTCSessionDescription(widget.remoteOfferSdp!, 'offer'));
      _remoteDescSet = true;
      await _flushPendingCandidates();
      final answer = await _pc!.createAnswer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.isVideo,
      });
      await _pc!.setLocalDescription(answer);
      await widget.onSendSignal('CALL_ANSWER', {
        'sdp': answer.sdp,
      });
      _markConnected();
    }
  }

  Future<void> _acceptIncoming() async {
    _ringToneTimer?.cancel();
    setState(() => _ringingIncoming = false);
    await _setupPeerConnection(isCaller: false);
  }

  Future<void> _hangup({bool sendSignal = true}) async {
    if (sendSignal) {
      unawaited(widget.onSendSignal('CALL_END', {}));
    }
    DirectCallBus.instance.listener = null;
    _ringToneTimer?.cancel();
    _callTimer?.cancel();
    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localStream?.dispose();
      await _pc?.close();
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    DirectCallBus.instance.listener = null;
    _ringToneTimer?.cancel();
    _callTimer?.cancel();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  String _formatDuration(int sec) =>
      '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final statusText = _ringingIncoming
        ? (ar
            ? (widget.isVideo ? 'مكالمة فيديو واردة...' : 'مكالمة صوتية واردة...')
            : (widget.isVideo ? 'Incoming video call...' : 'Incoming voice call...'))
        : (_connected
            ? _formatDuration(_seconds)
            : (ar ? 'جارٍ الاتصال المباشر المشفر...' : 'Connecting P2P encrypted...'));

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Stack(
          children: [
            if (!widget.isVideo)
              SizedBox(
                width: 1,
                height: 1,
                child: RTCVideoView(_remoteRenderer),
              ),
            if (widget.isVideo && _connected)
              Positioned.fill(
                child: RTCVideoView(
                  _remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            if (widget.isVideo && !_ringingIncoming)
              Positioned(
                top: 20,
                right: 20,
                width: 110,
                height: 155,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: RTCVideoView(
                    _localRenderer,
                    mirror: true,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: const Color(0xFF2563EB),
                        backgroundImage: (widget.peer.avatarPath.isNotEmpty &&
                                File(widget.peer.avatarPath).existsSync())
                            ? FileImage(File(widget.peer.avatarPath))
                            : null,
                        child: (widget.peer.avatarPath.isEmpty ||
                                !File(widget.peer.avatarPath).existsSync())
                            ? Text(
                                widget.peer.name.isNotEmpty
                                    ? widget.peer.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                    fontSize: 34,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold),
                              )
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text(widget.peer.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(statusText,
                          style: const TextStyle(
                              color: Color(0xFF93C5FD), fontSize: 15)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 40),
                  child: _ringingIncoming
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            FloatingActionButton.large(
                              heroTag: 'reject_call',
                              backgroundColor: Colors.redAccent,
                              onPressed: () => _hangup(sendSignal: true),
                              child: const Icon(Icons.call_end_rounded,
                                  color: Colors.white, size: 32),
                            ),
                            FloatingActionButton.large(
                              heroTag: 'accept_call',
                              backgroundColor: const Color(0xFF16A34A),
                              onPressed: _acceptIncoming,
                              child: Icon(
                                widget.isVideo
                                    ? Icons.videocam_rounded
                                    : Icons.call_rounded,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton.filled(
                              style: IconButton.styleFrom(
                                  backgroundColor: Colors.white12,
                                  padding: const EdgeInsets.all(16)),
                              icon: Icon(
                                  _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                                  color: Colors.white),
                              onPressed: () async {
                                setState(() => _muted = !_muted);
                                for (final t in _localStream?.getAudioTracks() ??
                                    <MediaStreamTrack>[]) {
                                  t.enabled = !_muted;
                                  await Helper.setMicrophoneMute(_muted, t);
                                }
                              },
                            ),
                            if (widget.isVideo)
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor: Colors.white12,
                                    padding: const EdgeInsets.all(16)),
                                icon: const Icon(Icons.cameraswitch_rounded,
                                    color: Colors.white),
                                onPressed: () async {
                                  final tracks = _localStream?.getVideoTracks() ??
                                      <MediaStreamTrack>[];
                                  if (tracks.isNotEmpty) {
                                    await Helper.switchCamera(tracks.first);
                                  }
                                },
                              )
                            else
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor: Colors.white12,
                                    padding: const EdgeInsets.all(16)),
                                icon: Icon(
                                    _speakerOn
                                        ? Icons.volume_up_rounded
                                        : Icons.hearing_rounded,
                                    color: Colors.white),
                                onPressed: () async {
                                  setState(() => _speakerOn = !_speakerOn);
                                  await Helper.setSpeakerphoneOn(_speakerOn);
                                },
                              ),
                            FloatingActionButton.large(
                              heroTag: 'end_call',
                              backgroundColor: Colors.redAccent,
                              onPressed: () => _hangup(sendSignal: true),
                              child: const Icon(Icons.call_end_rounded,
                                  color: Colors.white, size: 32),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
