import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// QR Scanner Screen
/// Scans the QR code shown in the terminal by tunnel.sh
/// and extracts the WebSocket URL + auth token.
///
/// QR payload format: devdrive://<host>/<path>|<auth_token>
/// Example: devdrive://abc123.trycloudflare.com|my-secret-token
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _scanned = false;

  static const _primaryColor = Color(0xFF00E5FF);
  static const _green = Color(0xFF00E676);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_scanned) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode?.rawValue == null) return;

    final raw = barcode!.rawValue!;

    // Validate our custom scheme
    if (!raw.startsWith('devdrive://')) {
      _showError('Geen geldig DevDrive QR code.\nStart tunnel.sh op je Mac.');
      return;
    }

    // Parse: devdrive://<wsHost>|<token>
    final stripped = raw.replaceFirst('devdrive://', '');
    final parts = stripped.split('|');

    if (parts.length < 2) {
      _showError('QR code formaat ongeldig.');
      return;
    }

    final wsUrl   = 'wss://${parts[0]}';
    final token   = parts[1];

    setState(() => _scanned = true);
    _controller.stop();

    // Return the parsed connection details to the caller
    Navigator.of(context).pop({
      'wsUrl': wsUrl,
      'token': token,
    });
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontFamily: 'monospace')),
        backgroundColor: const Color(0xFFFF5252),
        duration: const Duration(seconds: 3),
      ),
    );
    // Re-enable scanning after error
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _scanned = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0C10),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white54),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Scan Tunnel QR Code', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on, color: Colors.white54),
            onPressed: () => _controller.toggleTorch(),
            tooltip: 'Zaklamp',
          ),
        ],
      ),
      body: Stack(
        children: [
          // Camera feed
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),

          // Overlay: dim + frame
          CustomPaint(
            painter: _ScanOverlayPainter(frameColor: _scanned ? _green : _primaryColor),
            child: const SizedBox.expand(),
          ),

          // Instructions
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE5080A0E)],
                ),
              ),
              child: Column(
                children: [
                  const Text(
                    '📱 Richt de camera op de QR code',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Start tunnel.sh op je Mac — de QR code\nverschijnt direct in de terminal',
                    style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.5), height: 1.4),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: _primaryColor.withOpacity(0.1),
                      border: Border.all(color: _primaryColor.withOpacity(0.3)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'bash backend-pty/tunnel.sh',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: _primaryColor),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Scanned indicator
          if (_scanned)
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _green.withOpacity(0.15),
                  shape: BoxShape.circle,
                  border: Border.all(color: _green, width: 2),
                ),
                child: const Icon(Icons.check, color: _green, size: 48),
              ),
            ),
        ],
      ),
    );
  }
}

/// Paints a dimmed overlay with a clear scan frame in the center
class _ScanOverlayPainter extends CustomPainter {
  final Color frameColor;
  const _ScanOverlayPainter({required this.frameColor});

  @override
  void paint(Canvas canvas, Size size) {
    const frameSize = 240.0;
    const cornerLen = 28.0;
    const cornerWidth = 4.0;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final frame = Rect.fromCenter(center: Offset(cx, cy), width: frameSize, height: frameSize);

    // Dim everything outside the frame
    final dimPaint = Paint()..color = Colors.black.withOpacity(0.6);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
        Path()..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(12))),
      ),
      dimPaint,
    );

    // Corner brackets
    final cornerPaint = Paint()
      ..color = frameColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = cornerWidth
      ..strokeCap = StrokeCap.round;

    final corners = [
      // Top-left
      [frame.topLeft, Offset(frame.left + cornerLen, frame.top), Offset(frame.left, frame.top + cornerLen)],
      // Top-right
      [frame.topRight, Offset(frame.right - cornerLen, frame.top), Offset(frame.right, frame.top + cornerLen)],
      // Bottom-left
      [frame.bottomLeft, Offset(frame.left + cornerLen, frame.bottom), Offset(frame.left, frame.bottom - cornerLen)],
      // Bottom-right
      [frame.bottomRight, Offset(frame.right - cornerLen, frame.bottom), Offset(frame.right, frame.bottom - cornerLen)],
    ];

    for (final c in corners) {
      canvas.drawLine(c[1], c[0], cornerPaint);
      canvas.drawLine(c[0], c[2], cornerPaint);
    }
  }

  @override
  bool shouldRepaint(_ScanOverlayPainter old) => old.frameColor != frameColor;
}
