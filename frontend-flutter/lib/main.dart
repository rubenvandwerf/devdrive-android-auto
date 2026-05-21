import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'services/websocket_service.dart';
import 'services/speech_service.dart';
import 'screens/pre_drive_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const DevDriveApp());
}

class DevDriveApp extends StatelessWidget {
  const DevDriveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => WebSocketService()),
        ChangeNotifierProvider(create: (_) => SpeechService()),
      ],
      child: MaterialApp(
        title: 'DevDrive',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: const ColorScheme.dark(
            primary:   Color(0xFF00E5FF),
            secondary: Color(0xFF00E676),
            error:     Color(0xFFFF5252),
            surface:   Color(0xFF111318),
          ),
          scaffoldBackgroundColor: const Color(0xFF0A0C10),
          useMaterial3: true,
          fontFamily: 'Inter',
        ),
        home: const PreDriveScreen(),
      ),
    );
  }
}
