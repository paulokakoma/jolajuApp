import 'package:flutter_test/flutter_test.dart';
import 'package:jolaju_entregador/data/services/local_storage_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('probe steps', (tester) async {
    void log(String s) => print('PROBE $s');
    log('create start');
    final storage = await LocalStorageService.create(
      factory: databaseFactoryFfi,
      dbPath: inMemoryDatabasePath,
      singleInstance: false,
    );
    addTearDown(storage.close);
    log('create done');
    log('active start');
    final a = await storage.getActiveDriver();
    log('active done ${a?.username}');
    log('bioDriver start');
    final b = await storage.getBiometricDriver();
    log('bioDriver done ${b?.username}');
    log('bioEnabled start');
    final c = await storage.isBiometricEnabled();
    log('bioEnabled done $c');
    log('ALL DONE');
  });
}
