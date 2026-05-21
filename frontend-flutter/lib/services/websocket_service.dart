import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

enum ConnectionState { disconnected, connecting, connected, authenticated, running, error }

class WebSocketService extends ChangeNotifier {
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;

  ConnectionState _state = ConnectionState.disconnected;
  ConnectionState get state => _state;

  String? _activeDir;
  String? get activeDir => _activeDir;

  List<String> _outputLines = [];
  List<String> get outputLines => List.unmodifiable(_outputLines);

  bool _promptPending = false;
  bool get promptPending => _promptPending;

  String _promptMessage = '';
  String get promptMessage => _promptMessage;

  String _promptType = '';
  String get promptType => _promptType;

  // Callbacks for Flutter/Android Auto UI
  VoidCallback? onPromptReceived;
  VoidCallback? onSessionEnded;

  // ─── Connect ──────────────────────────────────────────────
  Future<void> connect(String url, String token) async {
    _setState(ConnectionState.connecting);
    _addLine('Verbinden met $url...');

    try {
      _channel = WebSocketChannel.connect(Uri.parse(url));
      _subscription = _channel!.stream.listen(
        (raw) => _handleMessage(raw as String, token),
        onDone: _onDisconnected,
        onError: (_) => _setState(ConnectionState.error),
      );
    } catch (e) {
      _setState(ConnectionState.error);
      _addLine('Verbindingsfout: $e');
    }
  }

  void _handleMessage(String raw, String token) {
    final msg = jsonDecode(raw) as Map<String, dynamic>;

    switch (msg['type']) {
      case 'auth_required':
        _send({'type': 'auth', 'token': token});
        break;

      case 'auth_ok':
        _setState(ConnectionState.authenticated);
        _addLine('✓ Geauthenticeerd');
        if (msg['status']?['isRunning'] == true) {
          _setState(ConnectionState.running);
          _activeDir = msg['status']['projectDir'];
        }
        break;

      case 'auth_error':
        _setState(ConnectionState.error);
        _addLine('✗ Auth mislukt: ${msg['message']}');
        break;

      case 'session_started':
        _setState(ConnectionState.running);
        _activeDir = msg['dir'];
        _addLine('▶ Sessie gestart in: ${msg['dir']}');
        break;

      case 'session_stopped':
        _setState(ConnectionState.authenticated);
        _activeDir = null;
        _addLine('⏹ Sessie gestopt');
        onSessionEnded?.call();
        break;

      case 'output':
        _addLine(msg['text'] ?? '');
        break;

      case 'prompt':
        _promptPending = true;
        _promptMessage = msg['message'] ?? '';
        _promptType = msg['prompt_type'] ?? 'confirm';
        _addLine('🔔 ${_promptMessage}');
        notifyListeners();
        onPromptReceived?.call();
        break;

      case 'prompt_resolved':
        _promptPending = false;
        notifyListeners();
        break;

      case 'error':
        _addLine('✗ ${msg['message']}');
        break;
    }
  }

  // ─── Actions ──────────────────────────────────────────────
  void startSession({required String dir, required List<String> flags}) {
    _send({'type': 'start_session', 'dir': dir, 'flags': flags});
  }

  void stopSession() {
    _send({'type': 'stop_session'});
  }

  void sendCommand(String text) {
    _send({'type': 'send_command', 'text': text});
  }

  void respondPrompt(String response) {
    _send({'type': 'respond_prompt', 'response': response});
    _promptPending = false;
    notifyListeners();
  }

  // ─── Internals ────────────────────────────────────────────
  void _send(Map<String, dynamic> payload) {
    _channel?.sink.add(jsonEncode(payload));
  }

  void _setState(ConnectionState s) {
    _state = s;
    notifyListeners();
  }

  void _addLine(String line) {
    if (line.isEmpty) return;
    _outputLines = [..._outputLines, line];
    // Keep last 500 lines
    if (_outputLines.length > 500) {
      _outputLines = _outputLines.sublist(_outputLines.length - 500);
    }
    notifyListeners();
  }

  void _onDisconnected() {
    _setState(ConnectionState.disconnected);
    _addLine('Verbinding verbroken');
    onSessionEnded?.call();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}
