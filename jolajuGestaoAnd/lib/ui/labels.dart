import 'package:material_ui/material_ui.dart';

import '../data/remote/gestao_api.dart';
import 'widgets/common.dart';

/// Rótulos, tons e ícones dos estados devolvidos pela API.
abstract final class Labels {
  static (String, Tone, IconData) delivery(String status) => switch (status) {
    'PENDENTE' => ('Agendada', Tone.neutral, Icons.schedule),
    'EM_ROTA' => ('Em rota', Tone.info, Icons.local_shipping_outlined),
    'CONCLUIDA' => ('Concluída', Tone.success, Icons.check_circle_outline),
    'PARCIAL' => ('Parcial', Tone.warning, Icons.rule),
    'FALHADA' => ('Falhada', Tone.danger, Icons.error_outline),
    'REMARCADA' => ('Remarcada', Tone.info, Icons.event_repeat),
    'CANCELADA' => ('Cancelada', Tone.neutral, Icons.cancel_outlined),
    _ => (status, Tone.neutral, Icons.help_outline),
  };

  /// Prazo de uma entrega por fazer: expira às 23:59 do dia agendado;
  /// nas 24 h antes fica "A expirar". `null` quando está em dia.
  static (String, Tone, IconData)? deadline(Json delivery, [DateTime? now]) {
    if (!const {
      'PENDENTE',
      'EM_ROTA',
      'REMARCADA',
    }.contains(delivery.str('status'))) {
      return null;
    }
    final when =
        delivery.date('rescheduledFor') ?? delivery.date('scheduledFor');
    if (when == null) return null;
    final end = DateTime(when.year, when.month, when.day, 23, 59, 59);
    final clock = now ?? DateTime.now();
    if (clock.isAfter(end))
      return ('Expirada', Tone.danger, Icons.event_busy_outlined);
    if (!clock.isBefore(end.subtract(const Duration(hours: 24)))) {
      return ('A expirar', Tone.warning, Icons.alarm_rounded);
    }
    return null;
  }

  static (String, Tone) order(String status) => switch (status) {
    'RASCUNHO' => ('Nova', Tone.neutral),
    'CONFIRMADA' => ('Confirmada', Tone.info),
    'EM_PREPARACAO' => ('Em preparação', Tone.info),
    'EM_ROTA' => ('Em entrega', Tone.info),
    'CONCLUIDA' => ('Concluída', Tone.success),
    'CANCELADA' => ('Cancelada', Tone.neutral),
    _ => (status, Tone.neutral),
  };

  static (String, Tone) client(String status) => switch (status) {
    'ATIVO' => ('Ativo', Tone.success),
    'INTERESSADO' => ('Interessado', Tone.info),
    'PROSPECTO' => ('Prospecto', Tone.neutral),
    'INATIVO' => ('Inativo', Tone.warning),
    _ => (status, Tone.neutral),
  };

  static (String, Tone, IconData) occurrence(String status) => switch (status) {
    'VENCIDA' => ('Vencida', Tone.danger, Icons.warning_amber_rounded),
    'A_VENCER' => (
      'A vencer',
      Tone.warning,
      Icons.notifications_active_outlined,
    ),
    'PAGA' => ('Paga', Tone.success, Icons.check_circle_outline),
    _ => ('Pendente', Tone.neutral, Icons.event_note_outlined),
  };

  static const paymentMethods = {
    'DINHEIRO': 'Dinheiro',
    'MULTICAIXA': 'Multicaixa',
    'MULTICAXA': 'Multicaixa',
    'TRANSFERENCIA': 'Transferência',
    'OUTRO': 'Outro',
  };

  /// Nomes de todos os tipos (inclui os antigos, para ler registos).
  static const residenceTypes = {
    'CASA': 'Moradia Simplex',
    'DUPLEX': 'Duplex',
    'PREDIO': 'Prédio',
    'APARTAMENTO': 'Prédio',
    'CONDOMINIO': 'Condomínio',
    'OUTRO': 'Outro',
  };

  /// Moradas da Centralidade da Caála: os tipos que se podem escolher.
  static const residenceChoices = {
    'CASA': 'Moradia Simplex',
    'DUPLEX': 'Duplex',
    'PREDIO': 'Prédio',
  };
}
