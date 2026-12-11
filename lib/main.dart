
import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'screens/car_list_screen.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AutoHelperApp());
}

class AutoHelperApp extends StatelessWidget {
  const AutoHelperApp({super.key});

  static final ApiClient _apiClient = ApiClient();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'АвтоПомощник',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1769AA),
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F6F9),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE0E4E9)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: Color(0xFF1769AA),
              width: 1.5,
            ),
          ),
        ),
      ),
      home: SessionGate(apiClient: _apiClient),
    );
  }
}

/// Private screens are opened only after the saved server session is checked.
/// If the server is unreachable on a cold launch, the app shows the login page
/// and does not reveal the local private snapshots.
class SessionGate extends StatefulWidget {
  final ApiClient apiClient;

  const SessionGate({super.key, required this.apiClient});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  bool _checking = true;
  bool _sessionRestored = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    var restored = false;
    try {
      restored = await widget.apiClient.restoreSession();
    } catch (_) {
      restored = false;
    }

    if (!mounted) return;
    setState(() {
      _sessionRestored = restored;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_sessionRestored) {
      return CarListScreen(apiClient: widget.apiClient);
    }

    return LoginScreen(apiClient: widget.apiClient);
  }
}
