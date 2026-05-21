import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/websocket_service.dart';
import '../services/speech_service.dart';
import 'drive_mode_screen.dart';
import 'qr_scanner_screen.dart';

class PreDriveScreen extends StatefulWidget {
  const PreDriveScreen({super.key});

  @override
  State<PreDriveScreen> createState() => _PreDriveScreenState();
}

class _PreDriveScreenState extends State<PreDriveScreen> {
  final _wsUrlCtrl  = TextEditingController(text: 'ws://localhost:3001');
  final _tokenCtrl  = TextEditingController(text: 'devdrive-dev-token');
  final _dirCtrl    = TextEditingController();

  bool _flagAuto      = true;
  bool _flagDangerous = false;
  double _budget      = 3.0;

  static const _primaryColor = Color(0xFF00E5FF);
  static const _green = Color(0xFF00E676);
  static const _red   = Color(0xFFFF5252);
  static const _cardBg = Color(0xFF161921);
  static const _border = Color(0x0FFFFFFF);

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WebSocketService>();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(ws),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: Config
                  SizedBox(
                    width: 380,
                    child: _buildConfig(ws),
                  ),
                  const VerticalDivider(color: _border, width: 1),
                  // Right: Terminal
                  Expanded(child: _buildTerminal(ws)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Header ───────────────────────────────────────────────
  Widget _buildHeader(WebSocketService ws) {
    final (color, label) = switch (ws.state) {
      ConnectionState.disconnected => (Colors.grey,      'Niet verbonden'),
      ConnectionState.connecting   => (Colors.amber,     'Verbinden...'),
      ConnectionState.connected    => (_primaryColor,    'Verbonden'),
      ConnectionState.authenticated => (_green,          'Klaar'),
      ConnectionState.running      => (_primaryColor,    'Sessie actief'),
      ConnectionState.error        => (_red,             'Fout'),
    };

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Color(0xFF111318),
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          const Text('🚗', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          const Text('DevDrive', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          Container(
            width: 8, height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: color.withOpacity(0.4), blurRadius: 6)]),
          ),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(width: 16),
          if (ws.state == ConnectionState.running)
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DriveModeScreen())),
              icon: const Icon(Icons.directions_car, size: 16),
              label: const Text('Drive Mode', style: TextStyle(fontSize: 12)),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryColor,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Config Panel ─────────────────────────────────────────
  Widget _buildConfig(WebSocketService ws) {
    final canStart = ws.state == ConnectionState.authenticated;
    final isRunning = ws.state == ConnectionState.running;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Connection card
          _card('🔌', 'Verbinding', [
            // QR Scan button — primary method
            GestureDetector(
              onTap: _scanQr,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: _primaryColor.withOpacity(0.1),
                  border: Border.all(color: _primaryColor.withOpacity(0.4), width: 1.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.qr_code_scanner, color: _primaryColor, size: 32),
                    SizedBox(height: 8),
                    Text('Scan QR van tunnel.sh',
                      style: TextStyle(color: _primaryColor, fontWeight: FontWeight.w700, fontSize: 14)),
                    SizedBox(height: 4),
                    Text('Start tunnel.sh op je Mac — scan de QR code',
                      style: TextStyle(color: Colors.white38, fontSize: 11)),
                  ],
                ),
              ),
            ),

            const Row(children: [
              Expanded(child: Divider(color: Colors.white12)),
              Padding(padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text('of handmatig', style: TextStyle(fontSize: 10, color: Colors.white24))),
              Expanded(child: Divider(color: Colors.white12)),
            ]),

            _input(_wsUrlCtrl, 'WebSocket URL', 'wss://abc.trycloudflare.com'),
            const SizedBox(height: 8),
            _input(_tokenCtrl, 'Auth Token', 'devdrive-dev-token', obscure: true),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: ws.state == ConnectionState.connecting ? null : _connect,
              style: FilledButton.styleFrom(backgroundColor: _primaryColor, foregroundColor: Colors.black),
              child: Text(ws.state == ConnectionState.connecting ? 'Verbinden...' : 'Verbinden'),
            ),
          ]),

          const SizedBox(height: 16),

          // Project dir
          _card('📁', 'Projectmap', [
            _input(_dirCtrl, '/Users/jij/Sites/project', ''),
            const SizedBox(height: 4),
            Text('Absolute path naar de map waar Claude werkt',
              style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.3))),
          ]),

          const SizedBox(height: 16),

          // Flags
          _card('⚙️', 'Claude Instellingen', [
            _toggle('--auto', 'Aanbevolen voor rijden — Claude lost dingen zelf op', _flagAuto,
              (v) => setState(() => _flagAuto = v)),
            const SizedBox(height: 4),
            _toggle('--dangerously-allow-all', '⚠️ Volledige bestandstoegang', _flagDangerous,
              (v) => setState(() => _flagDangerous = v), danger: true),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('Budget', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const Spacer(),
                Text(_budget >= 20 ? 'Geen limiet' : '\$${_budget.toStringAsFixed(2)}',
                  style: const TextStyle(color: _primaryColor, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
              ],
            ),
            Slider(
              value: _budget, min: 0.5, max: 20, divisions: 39,
              activeColor: _primaryColor,
              onChanged: (v) => setState(() => _budget = v),
            ),
          ]),

          const SizedBox(height: 20),

          // Start/Stop
          if (!isRunning)
            FilledButton.icon(
              onPressed: canStart ? _startSession : null,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Sessie Starten'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryColor,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            )
          else
            FilledButton.icon(
              onPressed: () => context.read<WebSocketService>().stopSession(),
              icon: const Icon(Icons.stop),
              label: const Text('Sessie Stoppen'),
              style: FilledButton.styleFrom(backgroundColor: _red, padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
        ],
      ),
    );
  }

  // ─── Terminal Panel ───────────────────────────────────────
  Widget _buildTerminal(WebSocketService ws) {
    final lines = ws.outputLines;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
          child: Row(
            children: [
              const Text('Live Terminal', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton(icon: const Icon(Icons.delete_outline, size: 18), onPressed: () {},
                color: Colors.white30, tooltip: 'Leegmaken'),
            ],
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            decoration: BoxDecoration(
              color: const Color(0xFF0D0F14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: lines.isEmpty
              ? const Center(child: Text('Wacht op sessiestart...', style: TextStyle(color: Colors.white24, fontSize: 13)))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: lines.length,
                  itemBuilder: (_, i) => Text(
                    lines[i],
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Color(0xFFB8C4E0), height: 1.6),
                  ),
                ),
          ),
        ),
        // Prompt overlay if needed
        if (ws.promptPending) _buildPromptBanner(ws),
      ],
    );
  }

  Widget _buildPromptBanner(WebSocketService ws) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1914),
        border: Border.all(color: Colors.amber),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('🔔 Claude vraagt toestemming', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.w600, fontSize: 12)),
          const SizedBox(height: 8),
          Text(ws.promptMessage, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => ws.respondPrompt('no'),
                  icon: const Icon(Icons.skip_previous, size: 16),
                  label: const Text('Nee (Vorige)'),
                  style: OutlinedButton.styleFrom(foregroundColor: _red, side: const BorderSide(color: _red)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => ws.respondPrompt('yes'),
                  icon: const Icon(Icons.skip_next, size: 16),
                  label: const Text('Ja (Volgende)'),
                  style: FilledButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.black),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Widget Helpers ───────────────────────────────────────
  Widget _card(String icon, String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(icon, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
              color: Colors.white54, letterSpacing: 0.8)),
          ]),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _input(TextEditingController ctrl, String label, String hint, {bool obscure = false}) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        labelText: label, hintText: hint,
        filled: true, fillColor: Colors.white.withOpacity(0.04),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _primaryColor)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    );
  }

  Widget _toggle(String name, String desc, bool value, ValueChanged<bool> onChanged, {bool danger = false}) {
    final color = danger ? _red : _primaryColor;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: value ? color.withOpacity(0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: value ? color.withOpacity(0.3) : _border),
        ),
        child: Row(
          children: [
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: color, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(fontSize: 11, color: Colors.white38)),
              ],
            )),
            Switch(value: value, onChanged: onChanged, activeColor: color),
          ],
        ),
      ),
    );
  }

  // ─── Actions ──────────────────────────────────────────────
  Future<void> _scanQr() async {
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );

    if (result == null || !mounted) return;

    // Auto-fill the fields
    setState(() {
      _wsUrlCtrl.text = result['wsUrl'] ?? '';
      _tokenCtrl.text = result['token'] ?? '';
    });

    // Auto-connect immediately after scanning
    _connect();
  }

  void _connect() {
    context.read<WebSocketService>().connect(_wsUrlCtrl.text.trim(), _tokenCtrl.text.trim());
  }

  void _startSession() {
    final flags = <String>[];
    if (_flagAuto)      flags.add('--auto');
    if (_flagDangerous) flags.add('--dangerously-allow-all');
    if (_budget < 20)   flags.addAll(['--budget', _budget.toStringAsFixed(2)]);

    context.read<WebSocketService>().startSession(dir: _dirCtrl.text.trim(), flags: flags);
  }
}
