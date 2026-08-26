import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Ana uzaktan kontrol ekranı.
/// - Sunucudan gelen JPEG kareleri Image.memory ile gösterir.
/// - GestureDetector ile dokunma/sürükleme hareketlerini yakalar.
/// - Koordinatları 0.0-1.0 oranına çevirerek JSON komut gönderir.
class RemoteScreen extends StatefulWidget {
  final String wsUrl;
  final String pin;

  const RemoteScreen({super.key, required this.wsUrl, required this.pin});

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  WebSocketChannel? _channel;
  Uint8List? _currentFrame;
  bool _authenticated = false;
  bool _connected = false;
  String _statusMsg = 'Bağlanılıyor...';

  // Performans metrikleri
  int _fps = 0;
  int _frameCount = 0;
  DateTime _lastFpsCheck = DateTime.now();
  int _frameKB = 0;

  // Drag başlangıç noktası (sürükleme takibi için)

  // Klavye paneli görünürlüğü
  bool _showKeyboard = false;
  final _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _connect();
  }

  // ─── WebSocket Bağlantısı ────────────────────────────────────────────────
  void _connect() {
    try {
      _channel = WebSocketChannel.connect(Uri.parse(widget.wsUrl));
      setState(() {
        _connected = true;
        _statusMsg = 'Kimlik doğrulanıyor...';
      });

      _channel!.stream.listen(
        _onData,
        onDone: _onDisconnect,
        onError: _onError,
        cancelOnError: false,
      );

      // Bağlantı kurulur kurulmaz PIN gönder
      Future.delayed(const Duration(milliseconds: 300), () {
        _send({'type': 'auth', 'pin': widget.pin});
      });
    } catch (e) {
      setState(() => _statusMsg = 'Bağlantı hatası: $e');
    }
  }

  void _onData(dynamic data) {
    if (data is List<int>) {
      // Binary veri → JPEG kare
      final bytes = Uint8List.fromList(data);
      setState(() {
        _currentFrame = bytes;
        _frameKB = bytes.length ~/ 1024;
      });
      _countFrame();
    } else if (data is String) {
      // JSON kontrol mesajı
      _handleJson(data);
    }
  }

  void _handleJson(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    switch (json['type']) {
      case 'auth_ok':
        setState(() {
          _authenticated = true;
          _statusMsg = 'Bağlandı';
        });
        break;
      case 'auth_fail':
        setState(() => _statusMsg = 'Yanlış PIN!');
        _disconnect();
        break;
      case 'error':
        setState(() => _statusMsg = json['msg'] ?? 'Hata');
        break;
    }
  }

  void _onDisconnect() {
    setState(() {
      _connected = false;
      _authenticated = false;
      _statusMsg = 'Bağlantı kesildi';
    });
  }

  void _onError(dynamic error) {
    setState(() => _statusMsg = 'Hata: $error');
  }

  void _disconnect() {
    _channel?.sink.close();
  }

  void _send(Map<String, dynamic> msg) {
    if (_channel != null) {
      _channel!.sink.add(jsonEncode(msg));
    }
  }

  void _countFrame() {
    _frameCount++;
    final now = DateTime.now();
    final diff = now.difference(_lastFpsCheck).inMilliseconds;
    if (diff >= 1000) {
      setState(() {
        _fps = (_frameCount * 1000 / diff).round();
        _frameCount = 0;
        _lastFpsCheck = now;
      });
    }
  }

  // ─── Koordinat Dönüşüm Matematiği (Mapping) ─────────────────────────────
  /// Telefon ekranındaki piksel konumunu (RenderBox boyutuna göre)
  /// 0.0-1.0 oranına çevirir.
  /// Formül: ratio = telefon_px / render_boyut
  /// PC tarafı bunu kendi çözünürlüğüyle çarpar.
  Map<String, double> _toRatio(Offset localPos, Size boxSize) {
    return {
      'x': (localPos.dx / boxSize.width).clamp(0.0, 1.0),
      'y': (localPos.dy / boxSize.height).clamp(0.0, 1.0),
    };
  }

  // ─── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Ekran Görüntüsü Alanı ───────────────────────────────────────
          _buildScreenArea(),

          // ── Üst Durum Çubuğu ─────────────────────────────────────────────
          _buildStatusBar(),

          // ── Alt Kontrol Çubuğu ────────────────────────────────────────────
          _buildControlBar(),

          // ── Klavye Paneli ─────────────────────────────────────────────────
          if (_showKeyboard) _buildKeyboardPanel(),
        ],
      ),
    );
  }

  Widget _buildScreenArea() {
    if (_currentFrame == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Color(0xFF6C63FF)),
            const SizedBox(height: 16),
            Text(
              _statusMsg,
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(builder: (ctx, constraints) {
      final boxSize = Size(constraints.maxWidth, constraints.maxHeight);
      return GestureDetector(
        // ── Tek Tıklama ──────────────────────────────────────────────────
        onTapDown: (details) {
          if (!_authenticated) return;
          final r = _toRatio(details.localPosition, boxSize);
          _send({
            'type': 'mouse_click',
            'x': r['x'],
            'y': r['y'],
            'button': 'left',
          });
        },

        // ── Çift Tıklama ─────────────────────────────────────────────────
        onDoubleTapDown: (details) {
          if (!_authenticated) return;
          final r = _toRatio(details.localPosition, boxSize);
          _send({'type': 'mouse_click', 'x': r['x'], 'y': r['y'], 'button': 'left'});
          _send({'type': 'mouse_click', 'x': r['x'], 'y': r['y'], 'button': 'left'});
        },

        // ── Sağ Tıklama (uzun basma) ─────────────────────────────────────
        onLongPressStart: (details) {
          if (!_authenticated) return;
          final r = _toRatio(details.localPosition, boxSize);
          _send({
            'type': 'mouse_click',
            'x': r['x'],
            'y': r['y'],
            'button': 'right',
          });
        },

        // ── Sürükleme (Pan = Drag) ───────────────────────────────────────
        onPanStart: (details) {
          if (!_authenticated) return;
          final r = _toRatio(details.localPosition, boxSize);
          _send({'type': 'mouse_move', 'x': r['x'], 'y': r['y']});
        },
        onPanUpdate: (details) {
          if (!_authenticated) return;
          final r = _toRatio(details.localPosition, boxSize);
          _send({'type': 'mouse_move', 'x': r['x'], 'y': r['y']});
        },
        onPanEnd: (_) {},

        // ── Kaydırma (iki parmak olmadığından scale ile) ─────────────────
        onScaleUpdate: (details) {
          // Yakınlaştırma yerine scroll olarak yorumla
          if (!_authenticated) return;
          final dy = details.focalPointDelta.dy;
          if (dy.abs() > 2) {
            final r = _toRatio(details.focalPoint, boxSize);
            _send({
              'type': 'scroll',
              'x': r['x'],
              'y': r['y'],
              'direction': dy < 0 ? 'up' : 'down',
            });
          }
        },

        child: Image.memory(
          _currentFrame!,
          fit: BoxFit.contain,
          width: boxSize.width,
          height: boxSize.height,
          gaplessPlayback: true, // Titreşimi önler
        ),
      );
    });
  }

  Widget _buildStatusBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        color: Colors.black.withValues(alpha: 0.6),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _authenticated
                      ? Colors.greenAccent
                      : _connected
                          ? Colors.orange
                          : Colors.red,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _statusMsg,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
              const Spacer(),
              if (_authenticated) ...[
                Text(
                  '$_fps FPS  $_frameKB KB',
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControlBar() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: Colors.black.withValues(alpha: 0.7),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _controlBtn(Icons.arrow_back, 'Geri', () => Navigator.pop(context)),
              _controlBtn(Icons.keyboard, 'Klavye', () {
                setState(() => _showKeyboard = !_showKeyboard);
              }),
              _controlBtn(Icons.copy, 'Kopyala', () {
                _send({'type': 'key', 'key': 'ctrl+c'});
              }),
              _controlBtn(Icons.content_paste, 'Yapıştır', () {
                _send({'type': 'key', 'key': 'ctrl+v'});
              }),
              _controlBtn(Icons.undo, 'Geri Al', () {
                _send({'type': 'key', 'key': 'ctrl+z'});
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controlBtn(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 22),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 9)),
        ],
      ),
    );
  }

  Widget _buildKeyboardPanel() {
    return Positioned(
      bottom: 70,
      left: 0,
      right: 0,
      child: Container(
        color: Colors.black87,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _textController,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Yazın...',
                  hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4)),
                  filled: true,
                  fillColor: Colors.white10,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (text) {
                  if (text.isNotEmpty) {
                    _send({'type': 'text', 'text': text});
                    _textController.clear();
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.send, color: Color(0xFF6C63FF)),
              onPressed: () {
                final text = _textController.text;
                if (text.isNotEmpty) {
                  _send({'type': 'text', 'text': text});
                  _textController.clear();
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.keyboard_return, color: Colors.white54),
              onPressed: () => _send({'type': 'key', 'key': 'enter'}),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disconnect();
    _textController.dispose();
    super.dispose();
  }
}
