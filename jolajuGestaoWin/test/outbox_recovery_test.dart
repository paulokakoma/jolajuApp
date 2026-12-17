import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/outbox/outbox_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('envio interrompido volta à fila sem reenviar o lote recente', () async {
    final database = await AppDatabase.openInMemory();
    addTearDown(database.db.close);
    final outbox = OutboxService(database: database);

    final stale = await outbox.enqueue(
      database.db,
      eventType: OutboxEvents.clientCreated,
      aggregateType: 'CLIENT',
      aggregateId: 'cliente-antigo',
      payload: {'name': 'Antigo'},
    );
    final recent = await outbox.enqueue(
      database.db,
      eventType: OutboxEvents.clientCreated,
      aggregateType: 'CLIENT',
      aggregateId: 'cliente-novo',
      payload: {'name': 'Novo'},
    );
    await outbox.markSent([stale, recent]);

    // Simula um processo que parou depois de marcar o envio: o antigo ficou
    // "enviado" durante mais de 5 minutos; o recente está em voo.
    await database.db.update(
      'outbox',
      {
        'updated_at': DateTime.now()
            .toUtc()
            .subtract(const Duration(minutes: 10))
            .toIso8601String(),
      },
      where: 'local_sequence = ?',
      whereArgs: [stale.localSequence],
    );

    expect(await outbox.requeueStaleSent(), 1);
    final pending = await outbox.pending();
    expect(pending.map((e) => e.localSequence), contains(stale.localSequence));
    expect(
      pending.map((e) => e.localSequence),
      isNot(contains(recent.localSequence)),
    );
  });
}
