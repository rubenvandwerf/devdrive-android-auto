import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/websocket_service.dart';
import '../services/speech_service.dart';

/// Drive Mode Screen — Minimal UI designed for glancing at while driving.
/// This also registers a MediaSession so steering wheel media buttons work.
class DriveModeScreen extends StatefulWidget {
  const DriveModeScreen({super.key});

  @override
  State<DriveModeScreen> createState() => _DriveModeScreenState();
}

class _DriveModeScreenState extends State<DriveModeScreen> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;

  static const _primaryColor = Color(0xFF00E5FF);
  static const _green = Color(0xFF00E676);
  static const _red   = Color(0xFFFF5252);
  static const _yellow = Color(0xFFFFD740);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));
    _pulseAnim = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));

    // Register steering wheel media button handler
    SystemChannels.keyEvent.setMessageHandler(_handleKeyEvent);
  }

  Future<String?> _handleKeyEvent(dynamic message) async {
    final ws     = context.read<WebSocketService>();
    final speech = context.read<SpeechService>();

    if (message is Map) {
      final keyCode = message['keyCode'];
      // Android key codes:
      // KEYCODE_MEDIA_NEXT     = 87  → JA / Volgende
      // KEYCODE_MEDIA_PREVIOUS = 88  → NEE / Vorige
      // KEYCODE_MEDIA_PLAY_PAUSE = 85 → Toggle STT

      if (keyCode == 87 && ws.promptPending) {
        ws.respondPrompt('yes');
        speech.speak('Ja, doorgaan');
      } else if (keyCode == 88 && ws.promptPending) {
        ws.respondPrompt('no');
        speech.speak('Geannuleerd');
      } else if (keyCode == 85) {
        speech.toggle(onResult: (text) {
          ws.sendCommand(text);
          speech.speak('Commando verstuurd: $text');
        });
      }
    }
    return null;
  }

  @override
  void dispose() {
    _pulseController.dispose();
    SystemChannels.keyEvent.setMessageHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ws     = context.watch<WebSocketService>();
    final speech = context.watch<SpeechService>();

    if (speech.isListening && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!speech.isListening) {
      _pulseController.stop();
      _pulseController.reset();
    }

    return Scaffold(
      backgroundColor: const Color(0xFF080A0E),
      body: SafeArea(
        child: ws.promptPending
          ? _buildPromptView(ws, speech)
          : _buildIdleView(ws, speech),
      ),
    );
  }

  // ─── Idle / Listening View ────────────────────────────────
  Widget _buildIdleView(WebSocketService ws, SpeechService speech) {
    final isRunning = ws.state == ConnectionState.running;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Status bar
          Row(
            children: [
              Container(width: 10, height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isRunning ? _green : _red,
                  boxShadow: [BoxShadow(color: (isRunning ? _green : _red).withOpacity(0.5), blurRadius: 8)]),
              ),
              const SizedBox(width: 10),
              Text(
                isRunning ? '🟢 Mac Verbonden  |  ${_shortPath(ws.activeDir)}' : '🔴 Niet verbonden',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ],
          ),

          const Spacer(),

          // Transcript display
          if (speech.transcript.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.only(bottom: 32),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _primaryColor.withOpacity(0.3)),
              ),
              child: Text(
                speech.transcript,
                style: const TextStyle(fontSize: 20, height: 1.4, color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),

          // Last output line
          if (ws.outputLines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 40),
              child: Text(
                ws.outputLines.last,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Colors.white38),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),

          // Big mic button
          Center(
            child: GestureDetector(
              onTap: () => speech.toggle(onResult: (text) {
                ws.sendCommand(text);
                speech.speak('Commando verstuurd');
              }),
              child: AnimatedBuilder(
                animation: _pulseAnim,
                builder: (_, child) => Transform.scale(scale: speech.isListening ? _pulseAnim.value : 1.0, child: child),
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: speech.isListening ? _primaryColor : const Color(0xFF1A1D25),
                    border: Border.all(color: speech.isListening ? _primaryColor : Colors.white24, width: 2),
                    boxShadow: speech.isListening
                      ? [BoxShadow(color: _primaryColor.withOpacity(0.4), blurRadius: 32, spreadRadius: 4)]
                      : [],
                  ),
                  child: Icon(
                    speech.isListening ? Icons.mic : Icons.mic_none,
                    size: 48,
                    color: speech.isListening ? Colors.black : Colors.white54,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 24),

          Text(
            speech.isListening ? 'Luistert... (Play/Pause om te stoppen)' : 'Tik of druk Play/Pause om te spreken',
            style: const TextStyle(color: Colors.white38, fontSize: 13),
            textAlign: TextAlign.center,
          ),

          const Spacer(),

          // Back button
          TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back, size: 16, color: Colors.white24),
            label: const Text('Terug naar Setup', style: TextStyle(color: Colors.white24, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  // ─── Prompt View ──────────────────────────────────────────
  Widget _buildPromptView(WebSocketService ws, SpeechService speech) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('🔔', style: TextStyle(fontSize: 56), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          const Text('Claude vraagt toestemming',
            style: TextStyle(color: _yellow, fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.8),
            textAlign: TextAlign.center),
          const SizedBox(height: 20),
          Text(
            ws.promptMessage,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.4),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 48),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    ws.respondPrompt('no');
                    speech.speak('Geannuleerd');
                  },
                  icon: const Icon(Icons.skip_previous, size: 24),
                  label: const Text('NEE', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    ws.respondPrompt('yes');
                    speech.speak('Ja, doorgaan');
                  },
                  icon: const Icon(Icons.skip_next, size: 24),
                  label: const Text('JA', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Stuur: Vorige = Nee  |  Volgende = Ja',
            style: TextStyle(color: Colors.white30, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String _shortPath(String? p) {
    if (p == null) return '—';
    return p.split('/').last;
  }
}
