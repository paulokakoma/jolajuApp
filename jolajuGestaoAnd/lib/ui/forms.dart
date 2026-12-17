import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../app/app_services.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../core/utils/phone_normalizer.dart';
import '../data/local/local_store.dart';
import '../data/models/finance.dart';
import '../data/remote/gestao_api.dart';
import 'labels.dart';
import 'screens/client_page.dart';
import 'widgets/common.dart';

const _uuid = Uuid();

/// Envia um evento pela outbox e mostra o resultado. Devolve `true` se não
/// foi recusado (aceite ou em fila para quando houver rede).
Future<bool> submitEvent(
  BuildContext context, {
  required String eventType,
  required String aggregateType,
  required String aggregateId,
  required Map<String, Object?> payload,
  required String success,
  Future<void> Function(LocalStore local)? saveLocal,
}) async {
  final services = context.read<AppServices>();
  // Aparece logo no telemóvel; a sincronização traz depois a versão do
  // servidor (com código e totais definitivos).
  if (saveLocal != null) await saveLocal(services.api.local);
  final error = await services.outbox.submit(
    eventType: eventType,
    aggregateType: aggregateType,
    aggregateId: aggregateId,
    payload: payload,
  );
  if (!context.mounted) return error == null;
  notify(context, error ?? success, error: error != null);
  return error == null;
}

/// Folha inferior com formulário e botão principal.
Future<T?> showFormSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(child: child),
    ),
  );
}

// -------------------------------------------------------------- Entregador

Future<Json?> pickCourier(BuildContext context, {String? currentId}) async {
  final api = context.read<AppServices>().api;
  List<Json> couriers;
  try {
    couriers = await api.couriers();
  } catch (error) {
    if (context.mounted) notify(context, errorText(error), error: true);
    return null;
  }
  if (!context.mounted) return null;
  if (couriers.isEmpty) {
    notify(context, 'Ainda não há entregadores. Crie-os na gestão Windows.');
    return null;
  }
  return showModalBottomSheet<Json>(
    context: context,
    showDragHandle: true,
    builder: (context) => ListView(
      shrinkWrap: true,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            'Escolher entregador',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        for (final c in couriers)
          ListTile(
            leading: CircleAvatar(
              child: Text(c.str('fullName', '?')[0].toUpperCase()),
            ),
            title: Text(c.str('fullName')),
            subtitle: Text(c.str('username')),
            trailing: c.str('id') == currentId
                ? const Icon(Icons.check_rounded, color: AppTheme.success)
                : null,
            onTap: () => Navigator.pop(context, c),
          ),
        const SizedBox(height: 12),
      ],
    ),
  );
}

Future<void> assignCourier(BuildContext context, Json delivery) async {
  final courier = await pickCourier(
    context,
    currentId: delivery.str('courierId'),
  );
  if (courier == null || !context.mounted) return;
  await submitEvent(
    context,
    eventType: 'DELIVERY_ASSIGNED',
    aggregateType: 'DELIVERY',
    aggregateId: delivery.str('id'),
    payload: {
      'delivery_id': delivery.str('id'),
      'courier_id': courier.str('id'),
    },
    saveLocal: (local) => local.merge(GestaoApi.delivery_, delivery.str('id'), {
      'courierId': courier.str('id'),
      'courierName': courier.str('fullName'),
    }),
    success: '${delivery.str('code')} atribuída a ${courier.str('fullName')}.',
  );
}

Future<void> rescheduleDelivery(BuildContext context, Json delivery) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: now.add(const Duration(days: 1)),
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 90)),
  );
  if (date == null || !context.mounted) return;
  final reason = await _askText(
    context,
    'Motivo da remarcação',
    'Ex.: cliente pediu amanhã',
  );
  if (reason == null || !context.mounted) return;
  final when = DateTime(date.year, date.month, date.day, 9).toUtc();
  await submitEvent(
    context,
    saveLocal: (local) => local.merge(GestaoApi.delivery_, delivery.str('id'), {
      'status': 'REMARCADA',
      'rescheduledFor': when.toIso8601String(),
      'failureReason': reason,
    }),
    eventType: 'DELIVERY_RESCHEDULED',
    aggregateType: 'DELIVERY',
    aggregateId: delivery.str('id'),
    payload: {
      'delivery_id': delivery.str('id'),
      'rescheduled_for': when.toIso8601String(),
      'reason': reason,
    },
    success: '${delivery.str('code')} remarcada para ${Formatters.date(date)}.',
  );
}

Future<void> cancelDelivery(BuildContext context, Json delivery) async {
  final reason = await _askText(
    context,
    'Cancelar ${delivery.str('code')}',
    'Motivo do cancelamento',
  );
  if (reason == null || !context.mounted) return;
  final services = context.read<AppServices>();
  try {
    await services.api.cancelDelivery(delivery.str('id'), reason);
    if (context.mounted) notify(context, 'Entrega cancelada.');
  } catch (error) {
    if (context.mounted) notify(context, errorText(error), error: true);
  }
}

/// Pede um motivo obrigatório (com explicação).
Future<String?> askReason(BuildContext context, String title, String message) =>
    _askText(context, title, message);

Future<String?> _askText(
  BuildContext context,
  String title,
  String hint,
) async {
  final controller = TextEditingController();
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: () {
            final text = controller.text.trim();
            if (text.isNotEmpty) Navigator.pop(context, text);
          },
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
  // Sem dispose aqui: o diálogo ainda está a fechar (animação) e usaria o
  // controlador já destruído.
  return value;
}

// ------------------------------------------------------------------ Cliente

class NewClientForm extends StatefulWidget {
  const NewClientForm({super.key});

  @override
  State<NewClientForm> createState() => _NewClientFormState();
}

class _NewClientFormState extends State<NewClientForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _block = TextEditingController();
  final _building = TextEditingController();
  final _apartment = TextEditingController();
  final _reference = TextEditingController();
  String _residence = 'CASA';
  bool _consent = true;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _block,
      _building,
      _apartment,
      _reference,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final phone = PhoneNormalizer.tryNormalize(_phone.text);
    final quadra = int.tryParse(_block.text.trim());
    final building = _building.text.trim();
    final isBuilding = _residence == 'PREDIO';
    if (_name.text.trim().isEmpty ||
        phone == null ||
        quadra == null ||
        quadra <= 0 ||
        building.isEmpty ||
        (isBuilding && _apartment.text.trim().isEmpty) ||
        _reference.text.trim().isEmpty) {
      setState(
        () => _error = isBuilding
            ? 'Preencha nome, telefone (+244), quadra nº, prédio, apartamento e referência.'
            : 'Preencha nome, telefone (+244), quadra nº, casa nº e referência.',
      );
      return;
    }
    if (!_consent) {
      setState(() => _error = 'O consentimento operacional é obrigatório.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final ok = await submitEvent(
      context,
      saveLocal: (local) => local.put(GestaoApi.client_, id, {
        'id': id,
        'code': '—',
        'name': _name.text.trim(),
        'phone': phone,
        'phoneRaw': _phone.text.trim(),
        'block': _block.text.trim(),
        'residenceType': _residence,
        'building': _building.text.trim(),
        'apartment': isBuilding ? _apartment.text.trim() : null,
        'locationReference': _reference.text.trim(),
        'status': 'INTERESSADO',
        'source': 'BALCAO',
        'createdAt': now,
        'updatedAt': now,
      }),
      eventType: 'CLIENT_CREATED',
      aggregateType: 'CLIENT',
      aggregateId: id,
      payload: {
        'client_id': id,
        'name': _name.text.trim(),
        'phone': phone,
        'phone_raw': _phone.text.trim(),
        'block': _block.text.trim(),
        'residence_type': _residence,
        if (_building.text.trim().isNotEmpty) 'building': _building.text.trim(),
        if (isBuilding && _apartment.text.trim().isNotEmpty)
          'apartment': _apartment.text.trim(),
        'location_reference': _reference.text.trim(),
        'consent_operational': true,
        'source': 'BALCAO',
        'status': 'INTERESSADO',
      },
      success: '${_name.text.trim()} registado.',
    );
    if (!mounted) return;
    if (ok) {
      // Propõe logo o primeiro garrafão (segue pela fila, depois do cliente).
      final navigator = Navigator.of(context);
      final root = navigator.context;
      navigator.pop(true);
      if (root.mounted) {
        await proposeFirstBottle(root, {
          'id': id,
          'name': _name.text.trim(),
          'status': 'INTERESSADO',
        });
      }
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apartment = _residence == 'PREDIO';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Novo cliente', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nome *'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Telefone *',
            hintText: '923 000 000',
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _residence,
          decoration: const InputDecoration(labelText: 'Tipo de morada'),
          items: [
            for (final e in Labels.residenceChoices.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => _residence = v ?? 'CASA'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _block,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quadra nº *'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _building,
                decoration: InputDecoration(
                  labelText: apartment ? 'Prédio *' : 'Casa nº *',
                ),
              ),
            ),
            if (apartment) ...[
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _apartment,
                  decoration: const InputDecoration(labelText: 'Apt. *'),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _reference,
          decoration: const InputDecoration(
            labelText: 'Referência de localização *',
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _consent,
          onChanged: (v) => setState(() => _consent = v ?? false),
          title: const Text('Cliente aceita contacto para entregas'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.danger),
            ),
          ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(_saving ? 'A guardar…' : 'Registar cliente'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Encomenda

class NewOrderForm extends StatefulWidget {
  const NewOrderForm({super.key, this.client});

  final Json? client;

  @override
  State<NewOrderForm> createState() => _NewOrderFormState();
}

class _NewOrderFormState extends State<NewOrderForm> {
  Json? _client;
  Json? _courier;
  // Recarga habitual: 1 garrafão a 1 000 Kz (900 da água + 100 da entrega).
  final _qty = TextEditingController(text: '1');
  final _price = TextEditingController(text: '1000');
  final _notes = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(hours: 2));
  PaymentMethod _paymentMethod = PaymentMethod.dinheiro;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _client = widget.client;
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _notes.dispose();
    super.dispose();
  }

  int get _quantity => int.tryParse(_qty.text.trim()) ?? 0;
  double get _total =>
      _quantity *
      (double.tryParse(_price.text.trim().replaceAll(',', '.')) ?? 0);

  bool get _anonymousClient =>
      const {'ANONIMO', 'INDEPENDENTE'}.contains(_client?.str('customerType'));

  Future<void> _pickClient() async {
    final api = context.read<AppServices>().api;
    final picked = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ClientPicker(api: api),
    );
    if (picked != null) setState(() => _client = picked);
  }

  Future<void> _save() async {
    if (_client == null || _quantity < 1) {
      setState(() => _error = 'Escolha o cliente e indique a quantidade.');
      return;
    }
    if (_anonymousClient && _total <= 0) {
      setState(
        () => _error =
            'Indique um total maior do que zero para cobrar no pedido.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final orderId = _uuid.v4();
    final deliveryId = _uuid.v4();
    final paymentId = _anonymousClient ? _uuid.v4() : null;
    final now = DateTime.now().toUtc().toIso8601String();
    final client = _client!;
    final courier = _courier;
    final paymentDescription = 'Pagamento da encomenda $orderId';
    final emptyBottles = _anonymousClient ? _quantity : 0;
    final ok = await submitEvent(
      context,
      saveLocal: (local) async {
        await local.put(GestaoApi.order_, orderId, {
          'id': orderId,
          'code': '—',
          'clientId': client.str('id'),
          'status': 'CONFIRMADA',
          'totalAmount': _total,
          'bottlesEmpty': emptyBottles,
          'notes': _notes.text.trim(),
          'items': [
            {'description': 'Água purificada 20L', 'quantity': _quantity},
          ],
          'createdAt': now,
          'updatedAt': now,
        });
        if (paymentId != null) {
          await local.put(GestaoApi.movement_, paymentId, {
            'id': paymentId,
            'movementType': 'ENTRADA',
            'amount': _total,
            'occurredAt': now,
            'category': 'Venda de água',
            'description': paymentDescription,
            'paymentMethod': _paymentMethod.apiValue,
            'clientId': client.str('id'),
            'orderId': orderId,
            'createdAt': now,
          });
        }
        await local.put(GestaoApi.delivery_, deliveryId, {
          'id': deliveryId,
          'code': '—',
          'orderId': orderId,
          'clientId': client.str('id'),
          'clientName': client.str('name'),
          'clientPhone': client.str('phone'),
          'courierId': courier?.str('id'),
          'courierName': courier?.str('fullName') ?? '',
          'status': 'PENDENTE',
          'scheduledFor': _date.toUtc().toIso8601String(),
          'emptyBottlesIn': emptyBottles,
          'amountCollected': paymentId == null ? 0 : _total,
          'createdAt': now,
          'updatedAt': now,
        });
      },
      eventType: 'ORDER_CREATED',
      aggregateType: 'ORDER',
      aggregateId: orderId,
      payload: {
        'order_id': orderId,
        'client_id': _client!.str('id'),
        'status': 'NOVA',
        'description': 'Água purificada 20L',
        'bottles_full': _quantity,
        'bottles_empty': emptyBottles,
        'total_amount': _total,
        'payment_required': _anonymousClient,
        if (paymentId != null)
          'payment': {
            'movement_id': paymentId,
            'amount': _total,
            'category': 'Venda de água',
            'description': paymentDescription,
            'payment_method': _paymentMethod.apiValue,
            'occurred_at': now,
          },
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        'delivery': {
          'delivery_id': deliveryId,
          'scheduled_at': _date.toUtc().toIso8601String(),
          if (_courier != null) 'courier_id': _courier!.str('id'),
        },
      },
      success: 'Encomenda criada para ${_client!.str('name')}.',
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Nova encomenda', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_outline),
          title: Text(_client?.str('name') ?? 'Escolher cliente *'),
          subtitle: _client == null ? null : Text(_client!.str('phone')),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickClient,
        ),
        if (_anonymousClient) ...[
          DropdownButtonFormField<PaymentMethod>(
            initialValue: _paymentMethod,
            decoration: const InputDecoration(
              labelText: 'Pagamento no pedido *',
            ),
            items: const [
              DropdownMenuItem(
                value: PaymentMethod.dinheiro,
                child: Text('Cash'),
              ),
              DropdownMenuItem(
                value: PaymentMethod.multicaxa,
                child: Text('TPA'),
              ),
              DropdownMenuItem(
                value: PaymentMethod.transferencia,
                child: Text('Transferência'),
              ),
            ],
            onChanged: (method) {
              if (method != null) {
                setState(() => _paymentMethod = method);
              }
            },
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _qty,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Garrafões 20L'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _price,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Preço unit. (Kz)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Total: ${Formatters.money(_total)}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text('Entrega: ${Formatters.dateTime(_date)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime.now().subtract(const Duration(days: 1)),
              lastDate: DateTime.now().add(const Duration(days: 90)),
            );
            if (d == null || !context.mounted) return;
            final t = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(_date),
            );
            setState(
              () => _date = DateTime(
                d.year,
                d.month,
                d.day,
                t?.hour ?? 9,
                t?.minute ?? 0,
              ),
            );
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.local_shipping_outlined),
          title: Text(
            _courier == null
                ? 'Entregador: por atribuir (opcional)'
                : 'Entregador: ${_courier!.str('fullName')}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final c = await pickCourier(
              context,
              currentId: _courier?.str('id'),
            );
            if (c != null) setState(() => _courier = c);
          },
        ),
        TextField(
          controller: _notes,
          decoration: const InputDecoration(labelText: 'Observações'),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.danger),
            ),
          ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(_saving ? 'A guardar…' : 'Criar encomenda'),
        ),
      ],
    );
  }
}

class _ClientPicker extends StatefulWidget {
  const _ClientPicker({required this.api});

  final GestaoApi api;

  @override
  State<_ClientPicker> createState() => _ClientPickerState();
}

class _ClientPickerState extends State<_ClientPicker> {
  String _query = '';
  late Future<List<Json>> _future = widget.api.clients();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Procurar por nome ou telefone',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() {
                _query = v;
                _future = widget.api.clients(query: v);
              }),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Json>>(
              key: ValueKey(_query),
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return MessageView(
                    icon: Icons.cloud_off_outlined,
                    title: errorText(snap.error!),
                  );
                }
                final list = snap.data;
                if (list == null)
                  return const Center(child: CircularProgressIndicator());
                if (list.isEmpty) {
                  return const MessageView(
                    icon: Icons.person_search,
                    title: 'Sem resultados',
                  );
                }
                return ListView(
                  children: [
                    for (final c in list)
                      ListTile(
                        title: Text(c.str('name')),
                        subtitle: Text(
                          '${c.str('phone')} · Quadra ${c.str('block')}',
                        ),
                        onTap: () => Navigator.pop(context, c),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- Financeiro

class NewMovementForm extends StatefulWidget {
  const NewMovementForm({super.key});

  @override
  State<NewMovementForm> createState() => _NewMovementFormState();
}

class _NewMovementFormState extends State<NewMovementForm> {
  String _type = 'ENTRADA';
  String _method = 'DINHEIRO';
  final _amount = TextEditingController();
  final _category = TextEditingController(text: 'Venda de água');
  final _description = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _category.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount =
        double.tryParse(_amount.text.trim().replaceAll(',', '.')) ?? 0;
    if (amount <= 0 || _description.text.trim().isEmpty) {
      setState(() => _error = 'Indique um valor positivo e a descrição.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final ok = await submitEvent(
      context,
      saveLocal: (local) => local.put(GestaoApi.movement_, id, {
        'id': id,
        'movementType': _type,
        'amount': amount,
        'occurredAt': now,
        'category': _category.text.trim().isEmpty
            ? 'Geral'
            : _category.text.trim(),
        'description': _description.text.trim(),
        'paymentMethod': _method,
        'createdAt': now,
      }),
      eventType: 'FINANCE_MOVEMENT_RECORDED',
      aggregateType: 'FINANCE_MOVEMENT',
      aggregateId: id,
      payload: {
        'movement_id': id,
        'movement_type': _type,
        'amount': amount,
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'category': _category.text.trim().isEmpty
            ? 'Geral'
            : _category.text.trim(),
        'description': _description.text.trim(),
        'payment_method': _method,
        'created_offline': false,
      },
      success:
          '${_type == 'ENTRADA' ? 'Entrada' : 'Saída'} de ${Formatters.money(amount)} registada.',
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Registar movimento',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'ENTRADA',
              label: Text('Entrada'),
              icon: Icon(Icons.south_west),
            ),
            ButtonSegment(
              value: 'SAIDA',
              label: Text('Saída'),
              icon: Icon(Icons.north_east),
            ),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() {
            _type = s.first;
            _category.text = _type == 'ENTRADA' ? 'Venda de água' : '';
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Valor (Kz) *'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _description,
          decoration: const InputDecoration(labelText: 'Descrição *'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _category,
          decoration: const InputDecoration(
            labelText: 'Categoria',
            hintText: 'Ex.: Combustível, Manutenção, Salários',
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _method,
          decoration: const InputDecoration(labelText: 'Forma de pagamento'),
          items: [
            for (final e in Labels.paymentMethods.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => _method = v ?? 'DINHEIRO'),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.danger),
            ),
          ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(_saving ? 'A guardar…' : 'Registar'),
        ),
      ],
    );
  }
}

/// Pagamento de uma prestação (exige ligação: o valor em falta é do servidor).
Future<void> payOccurrence(BuildContext context, Json item) async {
  final occurrence = Map<String, dynamic>.from(
    item['occurrence'] as Map? ?? const {},
  );
  final due = occurrence.amount('confirmedAmount') > 0
      ? occurrence.amount('confirmedAmount')
      : occurrence.amount('expectedAmount');
  final outstanding = (due - occurrence.amount('paidAmount')).clamp(
    0,
    double.infinity,
  );
  final amountCtrl = TextEditingController(
    text: outstanding.toStringAsFixed(0),
  );
  var method = 'TRANSFERENCIA';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Pagar ${item.str('payableName')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Em falta: ${Formatters.money(outstanding)}'),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Valor pago (Kz)'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: method,
              decoration: const InputDecoration(
                labelText: 'Forma de pagamento',
              ),
              items: [
                for (final e in Labels.paymentMethods.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => method = v ?? method),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Pagar'),
          ),
        ],
      ),
    ),
  );
  final amount =
      double.tryParse(amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
  amountCtrl.dispose();
  if (confirmed != true || !context.mounted) return;
  if (amount <= 0) {
    notify(context, 'Indique um valor positivo.', error: true);
    return;
  }
  await _payOffline(context, item, occurrence, amount, method);
}

/// Pagamento: fica no telemóvel e segue como `PAYABLE_PAID`.
Future<void> _payOffline(
  BuildContext context,
  Json item,
  Json occurrence,
  double amount,
  String method,
) async {
  final services = context.read<AppServices>();
  final movementId = _uuid.v4();
  final now = DateTime.now().toUtc().toIso8601String();
  final payableId = occurrence.str('payableId', item.str('payableId'));
  await submitEvent(
    context,
    saveLocal: (local) async {
      await local.put(GestaoApi.movement_, movementId, {
        'id': movementId,
        'movementType': 'SAIDA',
        'amount': amount,
        'occurredAt': now,
        'description': 'Pagamento conta a pagar: ${item.str('payableName')}',
        'paymentMethod': method,
        'createdAt': now,
      });
      // A prestação deixa de aparecer como em aberto se ficou paga.
      final saved = await local.snapshot('occurrences');
      if (saved is List) {
        final updated = [
          for (final o in saved)
            if (o is Map)
              _paidLocally(
                Map<String, dynamic>.from(o),
                occurrence.str('id'),
                amount,
              ),
        ].whereType<Json>().toList();
        await local.saveSnapshot('occurrences', updated);
      }
    },
    eventType: 'PAYABLE_PAID',
    aggregateType: 'PAYABLE',
    aggregateId: payableId,
    payload: {
      'payable_id': payableId,
      'paid_amount': amount,
      'payment_method': method,
      'movement_id': movementId,
      'occurred_at': now,
    },
    success: 'Pagamento de ${Formatters.money(amount)} registado.',
  );
  await services.outbox.refreshCounts();
}

Json? _paidLocally(Json item, String occurrenceId, double amount) {
  final occ = Map<String, dynamic>.from(item['occurrence'] as Map? ?? const {});
  if (occ.str('id') != occurrenceId) return item;
  final paid = occ.amount('paidAmount') + amount;
  final due = occ.amount('confirmedAmount') > 0
      ? occ.amount('confirmedAmount')
      : occ.amount('expectedAmount');
  if (paid >= due) return null;
  return {
    ...item,
    'occurrence': {...occ, 'paidAmount': paid},
  };
}
