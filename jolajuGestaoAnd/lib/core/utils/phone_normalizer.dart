/// Normalização de telefones angolanos, alinhada com o backend
/// (`PhoneNormalizer`): formato final `+244XXXXXXXXX`.
class PhoneValidationException implements Exception {
  const PhoneValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class PhoneNormalizer {
  PhoneNormalizer._();

  static final RegExp _angolaNumber = RegExp(r'^\+244\d{9}$');

  static String normalize(String raw) {
    if (raw.trim().isEmpty) {
      throw const PhoneValidationException('O telefone é obrigatório.');
    }

    var value = raw.replaceAll(RegExp(r'[^0-9+]'), '');

    if (value.startsWith('00')) {
      value = '+${value.substring(2)}';
    }

    if (value.startsWith('+')) {
      if (!value.startsWith('+244')) {
        throw const PhoneValidationException(
          'O telefone deve ser um número angolano (+244).',
        );
      }
      value = '+244${value.substring(4)}';
    } else if (value.startsWith('244') && value.length == 12) {
      value = '+$value';
    } else if (value.startsWith('0') && value.length == 10) {
      value = '+244${value.substring(1)}';
    } else if (value.length == 9) {
      value = '+244$value';
    }

    if (!_angolaNumber.hasMatch(value)) {
      throw const PhoneValidationException(
        'Telefone inválido. Use, por exemplo, +244923456789.',
      );
    }
    return value;
  }

  static String? tryNormalize(String raw) {
    try {
      return normalize(raw);
    } on PhoneValidationException {
      return null;
    }
  }

  /// Apresentação legível: `+244 923 456 789`.
  static String format(String? phone) {
    if (phone == null || phone.isEmpty) return '—';
    final normalized = tryNormalize(phone) ?? phone;
    if (normalized.startsWith('+244') && normalized.length == 13) {
      final local = normalized.substring(4);
      return '+244 ${local.substring(0, 3)} ${local.substring(3, 6)} '
          '${local.substring(6)}';
    }
    return normalized;
  }

  /// Versão mascarada para listas de duplicados: `+244 923 *** 789`.
  static String mask(String? phone) {
    if (phone == null || phone.isEmpty) return '—';
    final normalized = tryNormalize(phone) ?? phone;
    if (normalized.length >= 9) {
      final visibleStart = normalized.substring(0, normalized.length - 6);
      final visibleEnd = normalized.substring(normalized.length - 3);
      return '$visibleStart *** $visibleEnd';
    }
    return '***';
  }
}
