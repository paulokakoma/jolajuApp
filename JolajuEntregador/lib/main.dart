import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/repositories/delivery_repository.dart';
import 'data/services/local_storage_service.dart';
import 'data/services/remote_api_service.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell_screen.dart';
import 'services/biometric_service.dart';
import 'services/connectivity_service.dart';
import 'state/auth_controller.dart';
import 'state/connectivity_controller.dart';
import 'state/delivery_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final localStorage = await LocalStorageService.create();
  final remoteApi = MockRemoteApiService();
  final biometricService = DeviceBiometricService();
  final connectivityService = DeviceConnectivityService();
  final deliveryRepository = DeliveryRepository(
    localStorage: localStorage,
    remoteApi: remoteApi,
  );

  final authController = AuthController(
    localStorage: localStorage,
    remoteApi: remoteApi,
    biometricService: biometricService,
  );
  final connectivityController = ConnectivityController(
    service: connectivityService,
  );

  await Future.wait([
    authController.initialize(),
    connectivityController.initialize(),
  ]);

  runApp(
    JolajuEntregadorApp(
      authController: authController,
      deliveryController: DeliveryController(repository: deliveryRepository),
      connectivityController: connectivityController,
    ),
  );
}

class JolajuEntregadorApp extends StatelessWidget {
  const JolajuEntregadorApp({
    super.key,
    required this.authController,
    required this.deliveryController,
    required this.connectivityController,
  });

  final AuthController authController;
  final DeliveryController deliveryController;
  final ConnectivityController connectivityController;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: authController),
        ChangeNotifierProvider<DeliveryController>.value(
          value: deliveryController,
        ),
        ChangeNotifierProvider<ConnectivityController>.value(
          value: connectivityController,
        ),
      ],
      child: MaterialApp(
        title: 'Jolaju Entregador',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    if (!auth.initialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return auth.isLoggedIn ? const MainShellScreen() : const LoginScreen();
  }
}
