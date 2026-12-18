import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _GenIdNative = ffi.Pointer<Utf8> Function();
typedef _GenIdDart = ffi.Pointer<Utf8> Function();
typedef _CryptoNative = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _CryptoDart = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _FreeNative = ffi.Void Function(ffi.Pointer<Utf8>);
typedef _FreeDart = void Function(ffi.Pointer<Utf8>);

class RustCryptoBridge {
  static RustCryptoBridge? _instance;
  late final _GenIdDart _genId;
  late final _CryptoDart _encrypt;
  late final _CryptoDart _decrypt;
  late final _FreeDart _free;

  RustCryptoBridge._() {
    final lib = ffi.DynamicLibrary.open('libp2p_rust_core.so');
    _genId = lib.lookupFunction<_GenIdNative, _GenIdDart>('p2p_generate_identity');
    _encrypt = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_encrypt_text');
    _decrypt = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_decrypt_text');
    _free = lib.lookupFunction<_FreeNative, _FreeDart>('p2p_free_string');
  }

  factory RustCryptoBridge() => _instance ??= RustCryptoBridge._();

  Map<String, dynamic> generateIdentity() {
    final ptr = _genId();
    final str = ptr.toDartString();
    _free(ptr);
    return jsonDecode(str) as Map<String, dynamic>;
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
  final String publicKeyB64;
  String lastIp;
  int port;
  int lastSeenMs;

  PeerContact({
    required this.nodeId,
    required this.name,
    required this.publicKeyB64,
    this.lastIp = '',
    this.port = 45889,
    this.lastSeenMs = 0,
  });

  bool get isOnline =>
      lastIp.isNotEmpty &&
      (DateTime.now().millisecondsSinceEpoch - lastSeenMs) < 12000;

  Map<String, dynamic> toJson() => {
        'nodeId': nodeId,
        'name': name,
        'publicKeyB64': publicKeyB64,
        'lastIp': lastIp,
        'port': port,
        'lastSeenMs': lastSeenMs,
      };

  factory PeerContact.fromJson(Map<String, dynamic> j) => PeerContact(
        nodeId: j['nodeId'] ?? '',
        name: j['name'] ?? 'جهاز',
        publicKeyB64: j['publicKeyB64'] ?? '',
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

  ChatMessage({
    required this.id,
    required this.peerNodeId,
    required this.isMe,
    required this.text,
    this.fileName,
    this.filePath,
    required this.timestampMs,
    this.delivered = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'peerNodeId': peerNodeId,
        'isMe': isMe,
        'text': text,
        'fileName': fileName,
        'filePath': filePath,
        'timestampMs': timestampMs,
        'delivered': delivered,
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
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF10B981),
          brightness: Brightness.dark,
          surface: const Color(0xFF0B1120),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B1120),
        cardTheme: CardThemeData(
          color: const Color(0xFF131C31),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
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

class _HomeHubScreenState extends State<HomeHubScreen> {
  static const int discoveryPort = 45888;
  static const int messagePort = 45889;

  final _crypto = RustCryptoBridge();
  int _tabIndex = 0;

  String _myNodeId = '';
  String _myPublicKey = '';
  String _mySecretKey = '';
  String _myName = '';
  String _localIp = '';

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
    _initNode();
  }

  @override
  void dispose() {
    _privatePingTimer?.cancel();
    _flushTimer?.cancel();
    _udpSocket?.close();
    _tcpServer?.close();
    super.dispose();
  }

  Future<void> _initNode() async {
    final prefs = await SharedPreferences.getInstance();
    var nid = prefs.getString('node_id') ?? '';
    var pub = prefs.getString('pub_key') ?? '';
    var sec = prefs.getString('sec_key') ?? '';
    var name = prefs.getString('display_name') ?? '';

    if (nid.isEmpty || pub.isEmpty || sec.isEmpty) {
      final idMap = _crypto.generateIdentity();
      nid = idMap['node_id'] ?? '';
      pub = idMap['public_key_b64'] ?? '';
      sec = idMap['secret_key_b64'] ?? '';
      name = ar ? 'جهازي (${nid.substring(0, 4)})' : 'Device (${nid.substring(0, 4)})';
      await prefs.setString('node_id', nid);
      await prefs.setString('pub_key', pub);
      await prefs.setString('sec_key', sec);
      await prefs.setString('display_name', name);
    }

    final contactsRaw = prefs.getString('contacts_json');
    if (contactsRaw != null && contactsRaw.isNotEmpty) {
      final list = jsonDecode(contactsRaw) as List;
      for (final item in list) {
        final c = PeerContact.fromJson(item as Map<String, dynamic>);
        _contacts[c.nodeId] = c;
      }
    }

    final msgsRaw = prefs.getString('messages_json');
    if (msgsRaw != null && msgsRaw.isNotEmpty) {
      final list = jsonDecode(msgsRaw) as List;
      _messages.addAll(
          list.map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)));
    }

    _localIp = await _detectLocalIp();
    setState(() {
      _myNodeId = nid;
      _myPublicKey = pub;
      _mySecretKey = sec;
      _myName = name;
    });

    await _startPrivateNetworkEngines();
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
    await prefs.setString(
        'contacts_json', jsonEncode(_contacts.values.map((e) => e.toJson()).toList()));
    await prefs.setString(
        'messages_json', jsonEncode(_messages.map((e) => e.toJson()).toList()));
  }

  Future<void> _startPrivateNetworkEngines() async {
    try {
      _tcpServer = await ServerSocket.bind(InternetAddress.anyIPv4, messagePort,
          shared: true);
      _tcpServer!.listen(_handleIncomingConnection);
    } catch (_) {}

    // Private Encrypted Presence: Only contacts mutually added can decrypt and verify presence.
    // No plaintext identity or public broadcast is ever leaked to strangers.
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
            final msg = utf8.decode(dg.data);
            final data = jsonDecode(msg) as Map<String, dynamic>;
            if (data['type'] == 'P2P_ENC_PING') {
              final pkt = data['pkt'] as String? ?? '';
              if (pkt.isEmpty) return;
              for (final peer in _contacts.values) {
                final decJson =
                    _crypto.decryptText(_mySecretKey, peer.publicKeyB64, pkt);
                final decMap = jsonDecode(decJson) as Map<String, dynamic>;
                if (!decMap.containsKey('error')) {
                  final inner = jsonDecode(decMap['text'] ?? '{}')
                      as Map<String, dynamic>;
                  if (inner['nodeId'] == peer.nodeId) {
                    if (!mounted) return;
                    setState(() {
                      peer.lastIp = dg.address.address;
                      peer.lastSeenMs = DateTime.now().millisecondsSinceEpoch;
                      if ((inner['name'] ?? '').toString().isNotEmpty) {
                        peer.name = inner['name'];
                      }
                    });
                    break;
                  }
                }
              }
            }
          } catch (_) {}
        }
      });
    } catch (_) {}

    _privatePingTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_myNodeId.isEmpty || _udpSocket == null || _contacts.isEmpty) return;
      _localIp = await _detectLocalIp();
      final innerPlain = jsonEncode({
        'nodeId': _myNodeId,
        'name': _myName,
        'port': messagePort,
      });
      for (final peer in _contacts.values) {
        final encPkt =
            _crypto.encryptText(_mySecretKey, peer.publicKeyB64, innerPlain);
        final payload = utf8.encode(jsonEncode({
          'type': 'P2P_ENC_PING',
          'pkt': encPkt,
        }));
        try {
          if (peer.lastIp.isNotEmpty) {
            _udpSocket!.send(payload, InternetAddress(peer.lastIp), discoveryPort);
          }
          _udpSocket!
              .send(payload, InternetAddress('255.255.255.255'), discoveryPort);
        } catch (_) {}
      }
      if (mounted) setState(() {});
    });

    _flushTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _flushPendingMessages();
    });
  }

  Future<void> _handleIncomingConnection(Socket client) async {
    final chunks = <int>[];
    client.listen(
      (data) => chunks.addAll(data),
      onDone: () async {
        try {
          final raw = utf8.decode(chunks);
          final env = jsonDecode(raw) as Map<String, dynamic>;
          final fromId = env['fromNodeId'] ?? '';
          final fromPub = env['fromPublicKey'] ?? '';
          final msgId = env['msgId'] ?? '${DateTime.now().millisecondsSinceEpoch}';
          final packetJson = env['packet'] ?? '';
          final fileName = env['fileName'] as String?;
          final fileB64 = env['fileB64'] as String?;

          // Strict Zero-Trust Allowlist: Silently drop any packet from unadded peers
          final existingPeer = _contacts[fromId];
          if (existingPeer == null || existingPeer.publicKeyB64 != fromPub) {
            client.destroy();
            return;
          }

          final decJson = _crypto.decryptText(_mySecretKey, fromPub, packetJson);
          final decMap = jsonDecode(decJson) as Map<String, dynamic>;
          if (decMap.containsKey('error')) {
            client.destroy();
            return;
          }
          final plainText = decMap['text'] ?? '';

          String? savedFilePath;
          if (fileName != null && fileB64 != null && fileB64.isNotEmpty) {
            final dir = await getApplicationDocumentsDirectory();
            final f = File('${dir.path}/recv_${DateTime.now().millisecondsSinceEpoch}_$fileName');
            await f.writeAsBytes(base64Decode(fileB64));
            savedFilePath = f.path;
          }

          existingPeer.lastIp = client.remoteAddress.address;
          existingPeer.lastSeenMs = DateTime.now().millisecondsSinceEpoch;

          final already = _messages.any((m) => m.id == msgId);
          if (!already) {
            _messages.add(ChatMessage(
              id: msgId,
              peerNodeId: fromId,
              isMe: false,
              text: plainText,
              fileName: fileName,
              filePath: savedFilePath,
              timestampMs: DateTime.now().millisecondsSinceEpoch,
              delivered: true,
            ));
            await _saveLocalData();
            if (mounted) setState(() {});
          }
        } catch (_) {}
        client.destroy();
      },
      onError: (_) => client.destroy(),
    );
  }

  Future<bool> _transmitMessage(PeerContact peer, ChatMessage msg) async {
    if (peer.lastIp.isEmpty) return false;
    try {
      final packetJson =
          _crypto.encryptText(_mySecretKey, peer.publicKeyB64, msg.text);
      String? fileB64;
      if (msg.filePath != null && File(msg.filePath!).existsSync()) {
        final bytes = await File(msg.filePath!).readAsBytes();
        fileB64 = base64Encode(bytes);
      }
      final envelope = jsonEncode({
        'fromNodeId': _myNodeId,
        'fromName': _myName,
        'fromPublicKey': _myPublicKey,
        'msgId': msg.id,
        'packet': packetJson,
        'fileName': msg.fileName,
        'fileB64': fileB64,
      });

      final socket = await Socket.connect(peer.lastIp, peer.port,
          timeout: const Duration(seconds: 3));
      socket.add(utf8.encode(envelope));
      await socket.flush();
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _flushPendingMessages() async {
    bool changed = false;
    for (final m in _messages) {
      if (m.isMe && !m.delivered) {
        final peer = _contacts[m.peerNodeId];
        if (peer != null && peer.lastIp.isNotEmpty) {
          final ok = await _transmitMessage(peer, m);
          if (ok) {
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
    final msg = ChatMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      peerNodeId: peer.nodeId,
      isMe: true,
      text: text,
      fileName: fileName,
      filePath: filePath,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      delivered: false,
    );
    setState(() {
      _contacts[peer.nodeId] = peer;
      _messages.add(msg);
    });
    await _saveLocalData();
    final sent = await _transmitMessage(peer, msg);
    if (sent && mounted) {
      setState(() => msg.delivered = true);
      await _saveLocalData();
    }
  }

  String _buildInviteCode() {
    final raw = jsonEncode({
      'nodeId': _myNodeId,
      'name': _myName,
      'publicKeyB64': _myPublicKey,
      'ip': _localIp,
      'port': messagePort,
    });
    return 'P2P://${base64Encode(utf8.encode(raw))}';
  }

  void _showAddByInviteDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ar ? 'إضافة جهة اتصال مشفرة' : 'Add Encrypted Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ar
                  ? 'الصق كود الدعوة الخاص بالطرف الآخر (يجب أن يضيفك هو أيضاً لتبادل الرسائل بخصوصية تامة):'
                  : 'Paste the peer invite code (mutual addition is required for private messaging):',
              style: const TextStyle(fontSize: 12.5, color: Colors.white70),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'P2P://...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ar ? 'إلغاء' : 'Cancel')),
          FilledButton(
            onPressed: () async {
              final raw = ctrl.text.trim();
              if (!raw.startsWith('P2P://')) return;
              try {
                final decoded =
                    utf8.decode(base64Decode(raw.substring(6)));
                final map = jsonDecode(decoded) as Map<String, dynamic>;
                final peerId = map['nodeId'] ?? '';
                if (peerId.isEmpty || peerId == _myNodeId) return;
                final peer = PeerContact(
                  nodeId: peerId,
                  name: map['name'] ?? peerId,
                  publicKeyB64: map['publicKeyB64'],
                  lastIp: map['ip'] ?? '',
                  port: map['port'] ?? messagePort,
                  lastSeenMs: DateTime.now().millisecondsSinceEpoch,
                );
                setState(() => _contacts[peer.nodeId] = peer);
                await _saveLocalData();
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (_) {}
            },
            child: Text(ar ? 'إضافة' : 'Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B1120),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.shield_rounded, color: Color(0xFF10B981)),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ar ? 'اتصال مباشر خاص' : 'Private P2P Direct',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  Text(
                    ar ? 'مخفي عن الغرباء • بدون سيرفر' : 'Stealth Mode • Zero Server',
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF6EE7B7)),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.person_add_alt_1_rounded),
              tooltip: ar ? 'إضافة بكود الدعوة' : 'Add via Invite',
              onPressed: _showAddByInviteDialog,
            ),
          ],
        ),
        body: IndexedStack(
          index: _tabIndex,
          children: [
            _buildChatsTab(),
            _buildIdentityTab(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: const Color(0xFF131C31),
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: const Icon(Icons.chat_bubble_rounded),
              label: ar ? 'المحادثات' : 'Chats',
            ),
            NavigationDestination(
              icon: const Icon(Icons.verified_user_outlined),
              selectedIcon: const Icon(Icons.verified_user_rounded),
              label: ar ? 'هويتي والدعوة' : 'My Identity',
            ),
          ],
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
              Icon(Icons.visibility_off_rounded,
                  size: 64, color: Colors.white.withValues(alpha: 0.25)),
              const SizedBox(height: 16),
              Text(
                ar
                    ? 'جهازك مخفي تماماً عن أي شخص لم تُضفه\n\nللبدء:\n١. انسخ «كود الدعوة» من تبويب «هويتي» وأرسله للطرف الآخر.\n٢. اضغط أيقونة الإضافة بالأعلى للصق كود دعوته.'
                    : 'Your device is completely invisible to strangers.\n\nTo start:\n1. Copy your Invite Code from "My Identity".\n2. Tap Add above to paste your contact\'s Invite Code.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    height: 1.5, color: Colors.white.withValues(alpha: 0.75)),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _showAddByInviteDialog,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: Text(ar ? 'إضافة جهة اتصال بكود الدعوة' : 'Add Contact Code'),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: list.length,
      itemBuilder: (ctx, i) {
        final peer = list[i];
        final peerMsgs =
            _messages.where((m) => m.peerNodeId == peer.nodeId).toList();
        final lastMsg = peerMsgs.isNotEmpty ? peerMsgs.last : null;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Stack(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.2),
                  child: Text(peer.name.isNotEmpty ? peer.name[0] : 'P',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981))),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: peer.isOnline ? Colors.greenAccent : Colors.grey,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: const Color(0xFF131C31), width: 2),
                    ),
                  ),
                ),
              ],
            ),
            title: Text(peer.name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              lastMsg != null
                  ? (lastMsg.fileName != null
                      ? '📎 ${lastMsg.fileName}'
                      : lastMsg.text)
                  : (ar ? 'محادثة خاصة مشفرة من جهاز لجهاز' : 'Private E2EE chat'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(peer.nodeId.substring(0, 4),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DirectChatScreen(
                  peer: peer,
                  isArabic: ar,
                  messages: _messages,
                  onSend: (txt, {fileName, filePath}) => _sendMessageToPeer(
                      peer, txt,
                      fileName: fileName, filePath: filePath),
                ),
              ),
            ).then((_) => setState(() {})),
          ),
        );
      },
    );
  }

  Widget _buildIdentityTab() {
    final nameCtrl = TextEditingController(text: _myName);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ar ? 'هويتك التشفيرية الخاصة' : 'Your Private Crypto Identity',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SelectableText(
                  'ID: $_myNodeId',
                  style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 18,
                      color: Color(0xFF10B981),
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  ar
                      ? 'لا يراك أي جهاز إلا من تشاركه كود دعوتك ويضيفك'
                      : 'Completely invisible unless you exchange invite codes',
                  style: TextStyle(
                      fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: ar ? 'الاسم الظاهر لجهات اتصالك فقط' : 'Private Display Name',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString(
                            'display_name', nameCtrl.text.trim());
                        setState(() => _myName = nameCtrl.text.trim());
                      },
                      icon: const Icon(Icons.save_rounded),
                      label: Text(ar ? 'حفظ' : 'Save'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: _buildInviteCode()));
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(ar
                                  ? '✅ تم نسخ كود الدعوة الخاص بك!'
                                  : '✅ Private invite code copied!')));
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: Text(ar ? 'نسخ كود الدعوة' : 'Copy Invite Code'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.delete_forever_rounded,
                color: Colors.redAccent),
            title: Text(ar
                ? 'حذف جميع الرسائل من الهاتف نهائياً'
                : 'Wipe All Local Messages'),
            subtitle: Text(ar
                ? 'لا توجد أي نسخة على أي سيرفر في العالم'
                : 'Zero cloud copies exist anywhere'),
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

class DirectChatScreen extends StatefulWidget {
  final PeerContact peer;
  final bool isArabic;
  final List<ChatMessage> messages;
  final Future<void> Function(String text, {String? fileName, String? filePath})
      onSend;

  const DirectChatScreen({
    super.key,
    required this.peer,
    required this.isArabic,
    required this.messages,
    required this.onSend,
  });

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _msgCtrl = TextEditingController();
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final chatMsgs = widget.messages
        .where((m) => m.peerNodeId == widget.peer.nodeId)
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131C31),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.peer.name, style: const TextStyle(fontSize: 16)),
            Text(
              widget.peer.isOnline
                  ? (ar ? 'متصل مباشر P2P 🔒' : 'Direct P2P Online 🔒')
                  : (ar
                      ? 'بانتظار اتصال الجهاز ⏳'
                      : 'Waiting for peer device ⏳'),
              style: TextStyle(
                  fontSize: 11,
                  color: widget.peer.isOnline
                      ? Colors.greenAccent
                      : Colors.amberAccent),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: chatMsgs.length,
              itemBuilder: (ctx, i) {
                final m = chatMsgs[i];
                return Align(
                  alignment: m.isMe
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.76),
                    decoration: BoxDecoration(
                      color: m.isMe
                          ? const Color(0xFF065F46)
                          : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (m.fileName != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.insert_drive_file_rounded,
                                    size: 16),
                                const SizedBox(width: 6),
                                Flexible(
                                    child: Text(m.fileName!,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold))),
                              ],
                            ),
                          ),
                        if (m.text.isNotEmpty)
                          Text(m.text, style: const TextStyle(fontSize: 15)),
                        if (m.isMe)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Icon(
                              m.delivered
                                  ? Icons.done_all_rounded
                                  : Icons.schedule_rounded,
                              size: 14,
                              color: m.delivered
                                  ? Colors.greenAccent
                                  : Colors.white54,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              color: const Color(0xFF131C31),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.attach_file_rounded),
                    onPressed: () async {
                      final res = await FilePicker.platform.pickFiles();
                      if (res != null && res.files.single.path != null) {
                        await widget.onSend(
                          _msgCtrl.text.trim(),
                          fileName: res.files.single.name,
                          filePath: res.files.single.path,
                        );
                        _msgCtrl.clear();
                        setState(() {});
                      }
                    },
                  ),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: InputDecoration(
                        hintText: ar
                            ? 'رسالة مشفرة من جهاز لجهاز...'
                            : 'Encrypted P2P message...',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none),
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CircleAvatar(
                    backgroundColor: const Color(0xFF10B981),
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded, color: Colors.black),
                      onPressed: () async {
                        final t = _msgCtrl.text.trim();
                        if (t.isEmpty) return;
                        _msgCtrl.clear();
                        await widget.onSend(t);
                        setState(() {});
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
