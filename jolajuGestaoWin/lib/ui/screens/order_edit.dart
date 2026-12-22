import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/delivery.dart';
import '../../data/models/order.dart';
import '../widgets/confirm_dialog.dart';

/// Altera a encomenda [orderId] (e a data da entrega, se ainda por fazer).
/// Devolve `true` se gravou.
Future<bool> showEditOrderDialog(BuildContext context, String orderId) async {
  final deps = context.read<AppDependencies>();
  final order = await deps.orders.findById(orderId);
  if (order == null || !context.mounted) return false;
  final delivery = order.deliveryId == null
      ? null
      : await deps.deliveries.findById(order.deliveryId!);
  if (!context.mounted) return false;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _EditOrderDialog(order: order, delivery: delivery),
  );
  return saved == true;
}

/// Pergunta e apaga a encomenda [orderId] com a entrega dela.
/// Devolve `true` se apagou.
Future<bool> confirmDeleteOrder(
  BuildContext context, {
  required String orderId,
  required String code,
}) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Apagar a encomenda $code?',
    message:
        'A encomenda e a entrega dela deixam de existir. Os pagamentos já '
        'registados ficam nas Finanças (pode apagá-los lá).',
    confirmLabel: 'Apagar encomenda',
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  await context.read<AppDependencies>().orders.deleteLocal(orderId);
  return true;
}

class _EditOrderDialog extends StatefulWidget {
  const _EditOrderDialog({required this.order, this.delivery});

  final Order order;
  final Delivery? delivery;

  @override
  State<_EditOrderDialog> createState() => _EditOrderDialogState();
}

class _EditOrderDialogState extends State<_EditOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _full = TextEditingController(text: '${widget.order.bottlesFull}');
  late final _empty = TextEditingController(
    text: '${widget.order.bottlesEmpty}',
  );
  late final _total = TextEditingController(
    text: widget.order.totalAmount.toStringAsFixed(0),
  );
  late final _description = TextEditingController(
    text: widget.order.description,
  );
  late final _notes = TextEditingController(text: widget.order.notes ?? '');
  late DateTime? _scheduledAt = _deliveryOpen
      ? widget.delivery!.scheduledAt.toLocal()
      : null;
  bool _saving = false;
  String? _error;

  bool get _deliveryOpen =>
      widget.delivery != null &&
      (widget.delivery!.status == DeliveryStatus.agendada ||
          widget.delivery!.status == DeliveryStatus.remarcada);

  @override
  void dispose() {
    _full.dispose();
    _empty.dispose();
    _total.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final current = _scheduledAt ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        current.hour,
        current.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AppDependencies>().orders.updateLocal(
        widget.order,
        bottlesFull: int.parse(_full.text.trim()),
        bottlesEmpty: int.tryParse(_empty.text.trim()) ?? 0,
        totalAmount: double.parse(_total.text.trim().replaceAll(',', '.')),
        description: _description.text,
        notes: _notes.text,
        scheduledAt: _scheduledAt,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AppException catch (e) {
      setState(() {
        _error = e.message;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    String? whole(String? v, {int min = 0}) {
      final n = int.tryParse((v ?? '').trim());
      return n == null || n < min
          ? (min > 0 ? 'Mínimo $min.' : 'Número inválido.')
          : null;
    }

    return AlertDialog(
      scrollable: true,
      title: Text('Editar encomenda ${widget.order.code}'),
      content: SizedBox(
        width: JolajuSizes.dialogMd,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: tokens.danger)),
                const SizedBox(height: JolajuSpacing.x3),
              ],
              Text(
                widget.order.clientName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _full,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Cheios *'),
                      validator: (v) => whole(v, min: 1),
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _empty,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Vazios'),
                      validator: whole,
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _total,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Total (Kz) *',
                      ),
                      validator: (v) {
                        final n = double.tryParse(
                          (v ?? '').trim().replaceAll(',', '.'),
                        );
                        return n == null || n < 0 ? 'Valor inválido.' : null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Descrição *'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Indique a descrição.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Observações'),
              ),
              if (_scheduledAt != null) ...[
                const SizedBox(height: JolajuSpacing.x3),
                Row(
                  children: [
                    Expanded(
                      child: Text('Entrega: ${Formats.date(_scheduledAt)}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: const Text('Mudar data'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'A guardar…' : 'Guardar alterações'),
        ),
      ],
    );
  }
}
