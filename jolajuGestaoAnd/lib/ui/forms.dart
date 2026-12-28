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
    notify(
      context,
      'Ainda não há conta de entregador. Crie-a em Mais › Equipa.',
    );
    return null;
  }
  // Há um só entregador: fica logo esse.
  if (couriers.length == 1) return couriers.first;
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

/// Pergunta antes de apagar. Devolve `true` se confirmou.
Future<bool> confirmDelete(
  BuildContext context,
  String title,
  String message, {
  String label = 'Apagar',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Voltar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
          onPressed: () => Navigator.pop(context, true),
          child: Text(label),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Corre a ação e mostra o resultado (verde) ou o erro (vermelho).
Future<bool> runAndNotify(
  BuildContext context,
  Future<void> Function() action,
  String done,
) async {
  try {
    await action();
    if (context.mounted) notify(context, done);
    return true;
  } catch (error) {
    if (context.mounted) notify(context, errorText(error), error: true);
    return false;
  }
}

/// Apaga a encomenda (e a entrega dela), depois de confirmar.
Future<bool> deleteOrder(
  BuildContext context, {
  required String orderId,
  required String code,
}) async {
  final ok = await confirmDelete(
    context,
    'Apagar $code?',
    'A encomenda e a entrega dela deixam de existir. Os pagamentos já '
        'registados ficam nas Finanças (pode apagá-los lá).',
  );
  if (!ok || !context.mounted) return false;
  return runAndNotify(
    context,
    () => context.read<AppServices>().api.deleteOrder(orderId),
    '$code apagada.',
  );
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

// ------------------------------------------------- Encomenda: alterar

/// Corrige a encomenda [order] (e a data da entrega, se ainda por fazer).
class EditOrderForm extends StatefulWidget {
  const EditOrderForm({super.key, required this.order, this.delivery});

  final Json order;
  final Json? delivery;

  @override
  State<EditOrderForm> createState() => _EditOrderFormState();
}

class _EditOrderFormState extends State<EditOrderForm> {
  late final Map<String, dynamic>? _item = () {
    final items = widget.order['items'] as List? ?? const [];
    return items.isNotEmpty && items.first is Map
        ? Map<String, dynamic>.from(items.first as Map)
        : null;
  }();
  late final _full = TextEditingController(text: '${_item?['quantity'] ?? 1}');
  late final _total = TextEditingController(
    text: widget.order.amount('totalAmount').toStringAsFixed(0),
  );
  late final _description = TextEditingController(
    text: _item?['description']?.toString() ?? 'Água purificada 20L',
  );
  late final _notes = TextEditingController(text: widget.order.str('notes'));
  late DateTime? _when = _open
      ? widget.delivery!.date('rescheduledFor') ??
            widget.delivery!.date('scheduledFor')
      : null;
  String? _error;
  bool _saving = false;

  bool get _open =>
      widget.delivery != null &&
      const {'PENDENTE', 'REMARCADA'}.contains(widget.delivery!.str('status'));

  @override
  void dispose() {
    for (final c in [_full, _total, _description, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _when ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(now) ? now : current,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _when = DateTime(
        picked.year,
        picked.month,
        picked.day,
        current.hour,
        current.minute,
      ),
    );
  }

  Future<void> _save() async {
    final full = int.tryParse(_full.text.trim());
    final total = double.tryParse(_total.text.trim().replaceAll(',', '.'));
    if (full == null || full < 1 || total == null || total < 0) {
      setState(() => _error = 'Indique os garrafões (mínimo 1) e o total.');
      return;
    }
    if (_description.text.trim().isEmpty) {
      setState(() => _error = 'Indique a descrição.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = context.read<AppServices>().api;
    final code = widget.order.str('code');
    try {
      await api.updateOrder(
        widget.order.str('id'),
        bottlesFull: full,
        bottlesEmpty: full,
        totalAmount: total,
        description: _description.text.trim(),
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        scheduledAt: _when,
      );
      if (!mounted) return;
      notify(context, '$code guardada.');
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Editar ${widget.order.str('code')}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _full,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Garrafões *'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _total,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Total (Kz) *'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _description,
          decoration: const InputDecoration(labelText: 'Descrição *'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notes,
          decoration: const InputDecoration(labelText: 'Observações'),
        ),
        if (_when != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text('Entrega: ${Formatters.date(_when)}'),
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.danger),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(_saving ? 'A guardar…' : 'Guardar alterações'),
        ),
      ],
    );
  }
}

/// Abre a edição da encomenda [orderId] (com a entrega dela).
Future<void> editOrder(BuildContext context, String orderId) async {
  final api = context.read<AppServices>().api;
  final order = await api.local.get(GestaoApi.order_, orderId);
  if (order == null || !context.mounted) {
    if (context.mounted) {
      notify(
        context,
        'Esta encomenda ainda não chegou ao telemóvel.',
        error: true,
      );
    }
    return;
  }
  Json? delivery;
  for (final d in await api.local.all(GestaoApi.delivery_)) {
    if (d.str('orderId') == orderId) delivery = d;
  }
  if (!context.mounted) return;
  await showFormSheet<bool>(
    context,
    EditOrderForm(order: order, delivery: delivery),
  );
}

// ------------------------------------------------------------------ Cliente

class NewClientForm extends StatefulWidget {
  const NewClientForm({super.key, this.editing});

  /// Cliente a corrigir; `null` regista um novo.
  final Json? editing;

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
  void initState() {
    super.initState();
    final c = widget.editing;
    if (c != null) {
      _name.text = c.str('name');
      _phone.text = c.str('phoneRaw', c.str('phone'));
      _block.text = c.str('block');
      _building.text = c.str('building');
      _apartment.text = c.str('apartment');
      _reference.text = c.str('locationReference');
      final residence = c.str('residenceType', 'CASA');
      _residence = Labels.residenceChoices.containsKey(residence)
          ? residence
          : 'CASA';
    }
  }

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
    final editing = widget.editing;
    if (editing != null) {
      final services = context.read<AppServices>();
      try {
        await services.api.updateClient(
          editing.str('id'),
          name: _name.text.trim(),
          phone: phone,
          phoneRaw: _phone.text.trim(),
          block: _block.text.trim(),
          residenceType: _residence,
          building: building,
          apartment: isBuilding ? _apartment.text.trim() : null,
          reference: _reference.text.trim(),
          notes: editing['notes']?.toString(),
        );
        if (!mounted) return;
        notify(context, '${_name.text.trim()} guardado.');
        Navigator.of(context).pop(true);
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _error = errorText(error);
        });
      }
      return;
    }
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
        'status': 'ATIVO',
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
        'status': 'ATIVO',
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
          'status': 'ATIVO',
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
        Text(
          widget.editing == null ? 'Novo cliente' : 'Editar cliente',
          style: Theme.of(context).textTheme.titleLarge,
        ),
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
        if (widget.editing == null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            title: const Text('Cliente aceita contacto para entregas'),
          )
        else
          const SizedBox(height: 16),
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
          child: Text(
            _saving
                ? 'A guardar…'
                : (widget.editing == null
                      ? 'Registar cliente'
                      : 'Guardar alterações'),
          ),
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
    // Há um só entregador: a entrega segue logo para ele.
    final courier =
        (await context.read<AppServices>().api.couriers()).firstOrNull;
    if (!mounted) return;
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
          if (courier != null) 'courier_id': courier.str('id'),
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
          // Cliente que ainda não está registado: regista-o e escolhe-o logo.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final created = await showFormSheet<bool>(
                    context,
                    const NewClientForm(),
                  );
                  if (created != true) return;
                  final latest = await widget.api.clients(limit: 1);
                  if (latest.isNotEmpty && navigator.mounted) {
                    navigator.pop(latest.first);
                  }
                },
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Novo cliente'),
              ),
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
  const NewMovementForm({super.key, this.editing});

  /// Movimento a corrigir; `null` regista um novo.
  final Json? editing;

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
  void initState() {
    super.initState();
    final m = widget.editing;
    if (m != null) {
      _type = m.str('movementType', 'ENTRADA');
      final method = m.str('paymentMethod', 'DINHEIRO');
      _method = Labels.paymentMethods.containsKey(method) ? method : 'DINHEIRO';
      _amount.text = m.amount('amount').toStringAsFixed(0);
      _category.text = m.str('category', m.str('categoryName'));
      _description.text = m.str('description');
    }
  }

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
    final editing = widget.editing;
    if (editing != null) {
      final api = context.read<AppServices>().api;
      try {
        await api.updateMovement(
          editing.str('id'),
          amount: amount,
          category: _category.text.trim(),
          description: _description.text.trim(),
          paymentMethod: _method,
          reference: editing['reference']?.toString(),
        );
        if (!mounted) return;
        notify(context, 'Movimento guardado.');
        Navigator.pop(context, true);
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _error = errorText(error);
        });
      }
      return;
    }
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
          widget.editing == null ? 'Registar movimento' : 'Editar movimento',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        if (widget.editing == null)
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
          child: Text(
            _saving
                ? 'A guardar…'
                : (widget.editing == null ? 'Registar' : 'Guardar alterações'),
          ),
        ),
      ],
    );
  }
}

/// Escolha rápida numa folha de baixo: devolve o valor da opção tocada.
Future<String?> pickAction(
  BuildContext context,
  String title,
  List<(String, String, IconData, bool)> options,
) => showModalBottomSheet<String>(
  context: context,
  builder: (context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(title: Text(title)),
        for (final (value, label, icon, danger) in options)
          ListTile(
            leading: Icon(icon, color: danger ? AppTheme.danger : null),
            title: Text(
              label,
              style: danger ? const TextStyle(color: AppTheme.danger) : null,
            ),
            onTap: () => Navigator.pop(context, value),
          ),
      ],
    ),
  ),
);

/// Corrige a conta a pagar [item] (uma prestação em aberto).
class EditPayableForm extends StatefulWidget {
  const EditPayableForm({super.key, required this.item});

  final Json item;

  @override
  State<EditPayableForm> createState() => _EditPayableFormState();
}

class _EditPayableFormState extends State<EditPayableForm> {
  late final Json _occ = Map<String, dynamic>.from(
    widget.item['occurrence'] as Map? ?? const {},
  );
  late final _name = TextEditingController(
    text: widget.item.str('payableName'),
  );
  late final _payee = TextEditingController(text: widget.item.str('payee'));
  late final _amount = TextEditingController(
    text:
        (_occ.amount('confirmedAmount') > 0
                ? _occ.amount('confirmedAmount')
                : _occ.amount('expectedAmount'))
            .toStringAsFixed(0),
  );
  late DateTime _due = DateTime.tryParse(_occ.str('dueDate')) ?? DateTime.now();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _payee, _amount]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final amount =
        double.tryParse(_amount.text.trim().replaceAll(',', '.')) ?? 0;
    if (_name.text.trim().isEmpty ||
        _payee.text.trim().isEmpty ||
        amount <= 0) {
      setState(() => _error = 'Indique o nome, o beneficiário e um valor.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = context.read<AppServices>().api;
    try {
      await api.updatePayable(
        _occ.str('payableId'),
        occurrenceId: _occ.str('id'),
        name: _name.text.trim(),
        payee: _payee.text.trim(),
        amount: amount,
        dueDate: _due,
      );
      if (!mounted) return;
      notify(context, 'Conta ${_name.text.trim()} guardada.');
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Editar conta a pagar',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nome da conta *'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _payee,
          decoration: const InputDecoration(labelText: 'Beneficiário *'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Valor (Kz) *'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: _due,
              firstDate: now.subtract(const Duration(days: 365)),
              lastDate: now.add(const Duration(days: 365 * 2)),
            );
            if (picked != null && mounted) setState(() => _due = picked);
          },
          icon: const Icon(Icons.event_outlined, size: 18),
          label: Text('Vencimento: ${Formatters.date(_due)}'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.danger),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(_saving ? 'A guardar…' : 'Guardar alterações'),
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
