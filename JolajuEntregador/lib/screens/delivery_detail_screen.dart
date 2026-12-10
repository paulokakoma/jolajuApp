import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';
import '../state/delivery_controller.dart';
import '../widgets/status_badge.dart';
import '../widgets/sync_action_button.dart';

class DeliveryDetailScreen extends StatefulWidget {
  const DeliveryDetailScreen({super.key, required this.deliveryId});

  final String deliveryId;

  @override
  State<DeliveryDetailScreen> createState() => _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends State<DeliveryDetailScreen> {
  late final TextEditingController _galaoReceberController;
  late final TextEditingController _observacoesController;
  bool _controllersInitialized = false;
  final Set<String> _selectedEmptyBottleCodes = {};

  @override
  void initState() {
    super.initState();
    _galaoReceberController = TextEditingController();
    _observacoesController = TextEditingController();
  }

  @override
  void dispose() {
    _galaoReceberController.dispose();
    _observacoesController.dispose();
    super.dispose();
  }

  void _initFieldsOnce(Delivery delivery) {
    if (_controllersInitialized) return;
    _galaoReceberController.text = delivery.galaoReceber;
    _observacoesController.text = delivery.observacoes ?? '';
    _selectedEmptyBottleCodes
      ..clear()
      ..addAll(
        delivery.galaoesVaziosRecolhidos.where(
          delivery.codigosGalaoesRegistados.contains,
        ),
      );
    _controllersInitialized = true;
  }

  Future<void> _confirmDelivery(Delivery delivery) async {
    final galaoReceber = _galaoReceberController.text.trim().isEmpty
        ? delivery.galaoReceber
        : _galaoReceberController.text.trim();
    final obs = _observacoesController.text.trim();
    final emptyBottleCodes = delivery.codigosGalaoesRegistados
        .where(_selectedEmptyBottleCodes.contains)
        .toList();

    final amountCtrl = TextEditingController(
      text: delivery.valorTotal > 0
          ? delivery.valorTotal.toStringAsFixed(0)
          : '',
    );
    var method = 'DINHEIRO';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Confirmar Entrega'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (delivery.descricao.isNotEmpty) ...[
                Text(
                  delivery.descricao,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                'Cliente: ${delivery.nomeCliente}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                'Morada (${delivery.tipoMorada.label}): ${delivery.enderecoFormatado}',
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.softAqua,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Galões registados do cliente: '
                      '${delivery.codigosGalaoesRegistados.join(', ')}',
                    ),
                    const SizedBox(height: 4),
                    Text('Garrafão entregue: $galaoReceber'),
                    const SizedBox(height: 6),
                    Text(
                      emptyBottleCodes.isEmpty
                          ? 'Nenhum galão vazio recolhido'
                          : 'Galões vazios recolhidos: ${emptyBottleCodes.join(', ')}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor recebido (Kz)',
                  helperText: 'Deixe vazio se o cliente não pagou agora.',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(
                  labelText: 'Forma de pagamento',
                ),
                items: const [
                  DropdownMenuItem(value: 'DINHEIRO', child: Text('Dinheiro')),
                  DropdownMenuItem(
                    value: 'MULTICAIXA',
                    child: Text('Multicaixa'),
                  ),
                  DropdownMenuItem(
                    value: 'TRANSFERENCIA',
                    child: Text('Transferência'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => method = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Voltar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
                minimumSize: const Size(120, 42),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );

    final amount = double.tryParse(
      amountCtrl.text.trim().replaceAll(' ', '').replaceAll(',', '.'),
    );
    amountCtrl.dispose();
    if (confirmed != true || !mounted) return;

    await context.read<DeliveryController>().markAsDelivered(
      deliveryId: delivery.id,
      galaoReceber: galaoReceber,
      galaoesVaziosRecolhidos: emptyBottleCodes,
      observacoes: obs.isEmpty ? null : obs,
      valorRecebido: amount != null && amount > 0 ? amount : null,
      metodoPagamento: method,
    );

    if (!mounted) return;
    await performSyncWithFeedback(context);
  }

  Future<void> _confirmNotDelivered(Delivery delivery) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) =>
          _NotDeliveredReasonDialog(clientName: delivery.nomeCliente),
    );

    if (reason == null || !mounted) return;

    await context.read<DeliveryController>().markAsNotDelivered(
      deliveryId: delivery.id,
      motivo: reason,
    );

    if (!mounted) return;
    await performSyncWithFeedback(context);
  }

  Future<void> _rescheduleDelivery(Delivery delivery) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final existingDate = delivery.dataAgendada;
    final existingDay = existingDate == null
        ? null
        : DateTime(existingDate.year, existingDate.month, existingDate.day);
    final initialDate = existingDay != null && !existingDay.isBefore(today)
        ? existingDay
        : DateTime(today.year, today.month, today.day + 1);
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
      helpText: 'Escolher nova data de entrega',
      cancelText: 'Cancelar',
      confirmText: 'Remarcar',
    );

    if (selectedDate == null || !mounted) return;

    await context.read<DeliveryController>().rescheduleDelivery(
      deliveryId: delivery.id,
      scheduledDate: selectedDate,
    );

    if (!mounted) return;
    await performSyncWithFeedback(context);
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  String _formatDateTime(DateTime dateTime) {
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$day/$month às $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final delivery = context.watch<DeliveryController>().findById(
      widget.deliveryId,
    );

    if (delivery == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalhes do Cliente')),
        body: const Center(child: Text('Entrega não encontrada.')),
      );
    }

    _initFieldsOnce(delivery);
    final isPending = delivery.status == DeliveryStatus.pendente;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes do Cliente'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: StatusBadge(status: delivery.status)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Informações do Cliente (já preenchidas)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Informações do Cliente',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _InfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Nome do cliente',
                      value: delivery.nomeCliente,
                    ),
                    const Divider(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.phone_outlined,
                            label: 'Telefone',
                            value: delivery.telefone,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copiar telefone',
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: delivery.telefone),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Telefone copiado'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.copy_rounded,
                            size: 20,
                            color: AppTheme.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 22),
                    _InfoRow(
                      icon: delivery.tipoMorada.usesCasaOnly
                          ? Icons.home_outlined
                          : Icons.apartment_rounded,
                      label: 'Tipo de morada',
                      value: delivery.tipoMorada.label,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.scaffoldBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: delivery.tipoMorada.usesCasaOnly
                          ? Row(
                              children: [
                                Expanded(
                                  child: _AddressItem(
                                    label: 'Quadra',
                                    value: delivery.quadra,
                                  ),
                                ),
                                Expanded(
                                  child: _AddressItem(
                                    label: 'Casa',
                                    value: delivery.numeroCasa ?? '-',
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: _AddressItem(
                                    label: 'Quadra',
                                    value: delivery.quadra,
                                  ),
                                ),
                                Expanded(
                                  child: _AddressItem(
                                    label: 'Prédio',
                                    value: delivery.predio ?? '-',
                                  ),
                                ),
                                Expanded(
                                  child: _AddressItem(
                                    label: 'Apartamento',
                                    value: delivery.apartamento ?? '-',
                                  ),
                                ),
                              ],
                            ),
                    ),
                    if (delivery.dataAgendada != null) ...[
                      const SizedBox(height: 12),
                      _InfoRow(
                        icon: Icons.event_outlined,
                        label: 'Data da entrega',
                        value: _formatDate(delivery.dataAgendada!),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Controlo de Garrafões e Recolha de Vazios
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.water_drop_outlined,
                          color: AppTheme.primaryBlue,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Controlo de Garrafões',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Galões registados do cliente',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (delivery.codigosGalaoesRegistados.isEmpty)
                      const Text(
                        'Este cliente não tem galões registados.',
                        style: TextStyle(
                          color: AppTheme.errorRed,
                          fontSize: 13,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: delivery.codigosGalaoesRegistados
                            .map((code) => Chip(label: Text(code)))
                            .toList(),
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _galaoReceberController,
                      enabled: isPending,
                      decoration: const InputDecoration(
                        labelText: 'Número do garrafão que vai receber',
                        prefixIcon: Icon(Icons.local_shipping_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: AppTheme.scaffoldBg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppTheme.cardBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Selecione os galões vazios recolhidos',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (delivery.codigosGalaoesRegistados.isEmpty)
                              const Text(
                                'Sem galões disponíveis para recolha.',
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13,
                                ),
                              )
                            else ...[
                              ...delivery.codigosGalaoesRegistados.map(
                                (code) => CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(code),
                                  value: _selectedEmptyBottleCodes.contains(
                                    code,
                                  ),
                                  onChanged: isPending
                                      ? (selected) {
                                          setState(() {
                                            if (selected == true) {
                                              _selectedEmptyBottleCodes.add(
                                                code,
                                              );
                                            } else {
                                              _selectedEmptyBottleCodes.remove(
                                                code,
                                              );
                                            }
                                          });
                                        }
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Selecionados: ${_selectedEmptyBottleCodes.length} de ${delivery.codigosGalaoesRegistados.length}',
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _observacoesController,
                      enabled: isPending,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Observações',
                        hintText: 'Notas adicionais da entrega...',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Opções de entrega
            const Text(
              'Opções de entrega',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            if (isPending) ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.successGreen,
                ),
                onPressed: () => _confirmDelivery(delivery),
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('Entregar'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _rescheduleDelivery(delivery),
                icon: const Icon(Icons.event_repeat_rounded),
                label: Text(
                  delivery.dataAgendada == null
                      ? 'Adiar e remarcar data'
                      : 'Remarcar data',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.errorRed,
                  side: const BorderSide(color: AppTheme.errorRed),
                ),
                onPressed: () => _confirmNotDelivered(delivery),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Entrega não realizada'),
              ),
            ] else ...[
              Card(
                color: delivery.status == DeliveryStatus.entregue
                    ? AppTheme.successBg
                    : AppTheme.errorBg,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            delivery.status == DeliveryStatus.entregue
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            color: delivery.status == DeliveryStatus.entregue
                                ? AppTheme.successGreen
                                : AppTheme.errorRed,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              delivery.status == DeliveryStatus.entregue
                                  ? 'Entrega concluída'
                                  : 'Entrega não realizada',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color:
                                    delivery.status == DeliveryStatus.entregue
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (delivery.atualizadoEm != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Registado em ${_formatDateTime(delivery.atualizadoEm!)}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                      if (delivery.status == DeliveryStatus.entregue) ...[
                        const SizedBox(height: 6),
                        Text(
                          delivery.garrafaoVazioRecolhido
                              ? 'Garrafões vazios recolhidos: ${delivery.qtdGarrafoesVaziosRecolhidos}${delivery.galaoesVaziosRecolhidos.isEmpty ? '' : ' (${delivery.galaoesVaziosRecolhidos.join(', ')})'}'
                              : 'Sem recolha de garrafão vazio',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                      if (delivery.motivoNaoRealizacao != null &&
                          delivery.motivoNaoRealizacao!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Motivo: ${delivery.motivoNaoRealizacao}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        delivery.isSynced ? 'Sincronizado com o sistema.' : 'Guardado localmente • Clique em Sync para atualizar o sistema.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppTheme.primaryBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddressItem extends StatelessWidget {
  const _AddressItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _NotDeliveredReasonDialog extends StatefulWidget {
  const _NotDeliveredReasonDialog({required this.clientName});

  final String clientName;

  @override
  State<_NotDeliveredReasonDialog> createState() =>
      _NotDeliveredReasonDialogState();
}

class _NotDeliveredReasonDialogState extends State<_NotDeliveredReasonDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  String? _selectedPreset;

  static const _presets = [
    'Cliente ausente',
    'Endereço não localizado',
    'Cliente recusou / desistiu do pedido',
    'Sem garrafão vazio para troca',
  ];

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Entrega não realizada'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Indique o motivo obrigatório para ${widget.clientName}:',
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _presets.map((preset) {
                  return ChoiceChip(
                    label: Text(preset),
                    selected: _selectedPreset == preset,
                    onSelected: (_) {
                      setState(() {
                        _selectedPreset = preset;
                        _reasonController.text = preset;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Motivo (obrigatório) *',
                  hintText: 'Descreva o motivo da não realização...',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Informe o motivo obrigatório';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Voltar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.errorRed,
            minimumSize: const Size(140, 42),
          ),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(_reasonController.text.trim());
          },
          child: const Text('Registar motivo'),
        ),
      ],
    );
  }
}
