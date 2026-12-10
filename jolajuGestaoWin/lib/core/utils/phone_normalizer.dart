/// Normalização de números angolanos, alinhada com
/// `com.jolaju.backend.common.util.PhoneNormalizer`.
class PhoneNormalizer {
  PhoneNormalizer._();

  static final RegExp _angolaNumber = RegExp(r'^\+244\d{9}$');

  /// Normaliza para E.164 (`+244XXXXXXXXX`).
  ///
  /// Lança [FormatException] com mensagem em português quando o número é inválido.
  static String normalize(String raw) {
    if (raw.trim().isEmpty) {
      throw const FormatException('O telefone é obrigatório.');
    }

    var value = raw.replaceAll(RegExp(r'[^0-9+]'), '');

    if (value.startsWith('00')) {
      value = '+${value.substring(2)}';
    }

    if (value.startsWith('+')) {
      if (!value.startsWith('+244')) {
        throw const FormatException(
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
      throw const FormatException(
        'Telefone inválido. Use, por exemplo, +244923456789.',
      );
    }
    return value;
  }

  /// Devolve o número normalizado ou `null` se for inválido.
  static String? tryNormalize(String raw) {
    try {
      return normalize(raw);
    } on FormatException {
      return null;
    }
  }

  /// Formata para leitura: `+244 923 456 789`.
  static String display(String raw) {
    final normalized = tryNormalize(raw) ?? raw;
    if (normalized.length == 13 && normalized.startsWith('+244')) {
      return '+244 ${normalized.substring(4, 7)} '
          '${normalized.substring(7, 10)} ${normalized.substring(10)}';
    }
    return normalized;
  }

  /// Mascara para listas partilhadas: `+244 923 *** 789`.
  static String mask(String raw) {
    final normalized = tryNormalize(raw) ?? raw;
    if (normalized.length == 13 && normalized.startsWith('+244')) {
      return '+244 ${normalized.substring(4, 7)} *** '
          '${normalized.substring(10)}';
    }
    return normalized;
  }
}
