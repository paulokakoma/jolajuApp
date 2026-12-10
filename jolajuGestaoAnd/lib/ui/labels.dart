import 'package:material_ui/material_ui.dart';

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
        'A_VENCER' => ('A vencer', Tone.warning, Icons.notifications_active_outlined),
        'PAGA' => ('Paga', Tone.success, Icons.check_circle_outline),
        _ => ('Pendente', Tone.neutral, Icons.event_note_outlined),
      };

  static const paymentMethods = {
    'DINHEIRO': 'Dinheiro',
    'MULTICAIXA': 'Multicaixa',
    'TRANSFERENCIA': 'Transferência',
    'OUTRO': 'Outro',
  };

  static const residenceTypes = {
    'CASA': 'Casa',
    'APARTAMENTO': 'Apartamento',
    'PREDIO': 'Prédio',
    'CONDOMINIO': 'Condomínio',
    'OUTRO': 'Outro',
  };
}
