import 'dart:async';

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

  /// Prefixo dos códigos de garrafão (GAR-<número>, 6 algarismos).
  static const _bottlePrefix = 'GAR-';
  String? _bottleError;
  String? _emptyBottleError;
  final Set<String> _selectedEmptyBottleCodes = {};

  /// Garrafões já indicados (um código de cada vez, até à quantidade da
  /// encomenda).
  final List<String> _deliveredCodes = [];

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
    // O campo guarda só o número; o prefixo GAR- é fixo. Os códigos já
    // indicados ficam na lista.
    _deliveredCodes
      ..clear()
      ..addAll(delivery.codigosEntregues.map((c) => c.toUpperCase()));
    _galaoReceberController.clear();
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

  /// Passa o número escrito para a lista. Devolve `false` se não foi
  /// possível (campo vazio, repetido ou lista já completa).
  bool _addCode(Delivery delivery) {
    final number = _galaoReceberController.text.trim();
    if (number.isEmpty) {
      setState(() => _bottleError = 'Indique o número do garrafão');
      return false;
    }
    final code = '$_bottlePrefix${number.padLeft(6, '0')}';
    if (_deliveredCodes.contains(code)) {
      setState(() => _bottleError = 'O $code já está na lista');
      return false;
    }
    if (_deliveredCodes.length >= delivery.qtdGarrafoes) {
      setState(
        () => _bottleError = 'Já tem os ${delivery.qtdGarrafoes} garrafões',
      );
      return false;
    }
    setState(() {
      _deliveredCodes.add(code);
      _galaoReceberController.clear();
      _bottleError = null;
    });
    return true;
  }

  Future<void> _confirmDelivery(Delivery delivery) async {
    // Não se entrega sem o número de cada garrafão. O que estiver escrito
    // no campo conta (numa encomenda de 1 garrafão basta escrevê-lo).
    if (_galaoReceberController.text.trim().isNotEmpty &&
        _deliveredCodes.length < delivery.qtdGarrafoes &&
        !_addCode(delivery)) {
      return;
    }
    final missing = delivery.qtdGarrafoes - _deliveredCodes.length;
    if (missing > 0) {
      setState(
        () => _bottleError = _deliveredCodes.isEmpty
            ? 'Indique o número do garrafão'
            : 'Falta${missing == 1 ? '' : 'm'} $missing '
                  'garraf${missing == 1 ? 'ão' : 'ões'} '
                  '(${_deliveredCodes.length} de ${delivery.qtdGarrafoes})',
      );
      return;
    }
    final galaoReceber = _deliveredCodes.join(', ');
    final obs = _observacoesController.text.trim();
    final emptyBottleCodes = delivery.codigosGalaoesRegistados
        .where(_selectedEmptyBottleCodes.contains)
        .toList();
    if (delivery.isAnonymousClient &&
        emptyBottleCodes.length != _deliveredCodes.length) {
      setState(
        () => _emptyBottleError =
            'Recolha um galão vazio por cada galão cheio entregue.',
      );
      return;
    }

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
                      '${delivery.codigosGalaoesRegistados.isEmpty ? 'nenhum' : delivery.codigosGalaoesRegistados.join(', ')}',
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_deliveredCodes.length == 1 ? 'Garrafão entregue' : 'Garrafões entregues'}: $galaoReceber',
                    ),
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

    if (confirmed != true || !mounted) return;

    await _record(
      () => context.read<DeliveryController>().markAsDelivered(
        deliveryId: delivery.id,
        galaoReceber: galaoReceber,
        galaoesVaziosRecolhidos: emptyBottleCodes,
        observacoes: obs.isEmpty ? null : obs,
      ),
      done: 'Entrega concluída.',
      failed: 'Não foi possível concluir a entrega.',
    );
  }

  Future<void> _confirmNotDelivered(Delivery delivery) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) =>
          _NotDeliveredReasonDialog(clientName: delivery.nomeCliente),
    );

    if (reason == null || !mounted) return;

    await _record(
      () => context.read<DeliveryController>().markAsNotDelivered(
        deliveryId: delivery.id,
        motivo: reason,
      ),
      done: 'Entrega registada como não realizada.',
      failed: 'Não foi possível registar a entrega.',
    );
  }

  /// Guarda a ação no telefone e mostra só o resultado dela. A
  /// sincronização corre depois, em segundo plano, sem mensagens.
  Future<void> _record(
    Future<void> Function() action, {
    required String done,
    required String failed,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(failed), backgroundColor: AppTheme.errorRed),
        );
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(done), backgroundColor: AppTheme.successGreen),
      );
    if (!mounted) return;
    unawaited(syncSilently(context));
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

    await _record(
      () => context.read<DeliveryController>().rescheduleDelivery(
        deliveryId: delivery.id,
        scheduledDate: selectedDate,
      ),
      done: 'Entrega remarcada.',
      failed: 'Não foi possível remarcar a entrega.',
    );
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
            child: Center(
              child: StatusBadge(
                status: delivery.status,
                prazo: delivery.prazo,
              ),
            ),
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
                        'Ainda sem garrafão em seu nome.',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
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
                    if (_deliveredCodes.isNotEmpty) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final code in _deliveredCodes)
                            InputChip(
                              avatar: const Icon(
                                Icons.water_drop_outlined,
                                size: 18,
                              ),
                              label: Text(code),
                              onDeleted: isPending
                                  ? () => setState(() {
                                      _deliveredCodes.remove(code);
                                      _bottleError = null;
                                    })
                                  : null,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (delivery.qtdGarrafoes > 1) ...[
                      Text(
                        'Garrafões indicados: ${_deliveredCodes.length} de ${delivery.qtdGarrafoes}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _deliveredCodes.length == delivery.qtdGarrafoes
                              ? AppTheme.successGreen
                              : AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (isPending &&
                        _deliveredCodes.length < delivery.qtdGarrafoes)
                      TextFormField(
                        controller: _galaoReceberController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) {
                          if (_bottleError != null) {
                            setState(() => _bottleError = null);
                          }
                        },
                        onFieldSubmitted: delivery.qtdGarrafoes > 1
                            ? (_) => _addCode(delivery)
                            : null,
                        decoration: InputDecoration(
                          labelText: delivery.qtdGarrafoes > 1
                              ? 'Garrafão ${_deliveredCodes.length + 1} de ${delivery.qtdGarrafoes} *'
                              : 'Número do garrafão que vai receber *',
                          prefixIcon: const Icon(Icons.local_shipping_outlined),
                          prefixText: _bottlePrefix,
                          errorText: _bottleError,
                          suffixIcon: delivery.qtdGarrafoes > 1
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: IconButton.filled(
                                    style: IconButton.styleFrom(
                                      backgroundColor: AppTheme.primaryBlue,
                                      foregroundColor: Colors.white,
                                    ),
                                    tooltip: 'Adicionar garrafão',
                                    onPressed: () => _addCode(delivery),
                                    icon: const Icon(Icons.add),
                                  ),
                                )
                              : null,
                        ),
                      )
                    else if (_bottleError != null)
                      Text(
                        _bottleError!,
                        style: const TextStyle(color: AppTheme.errorRed),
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
                            if (delivery.isAnonymousClient) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Cliente sem contrato: devolva um vazio por cada cheio.',
                                style: TextStyle(
                                  color: AppTheme.primaryBlue,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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
                                            _emptyBottleError = null;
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
                            if (_emptyBottleError != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _emptyBottleError!,
                                style: const TextStyle(
                                  color: AppTheme.errorRed,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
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
