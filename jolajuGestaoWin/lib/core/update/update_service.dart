import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../config/app_config.dart';

/// Versão nova publicada no GitHub (Releases com a etiqueta
/// `gestao-win-vX.Y.Z` e o instalador `.exe` anexado).
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.downloadUrl,
    required this.fileName,
    required this.notes,
  });

  final String version;
  final String downloadUrl;
  final String fileName;
  final String notes;
}

/// Procura atualizações e descarrega o instalador. O utilizador decide quando
/// instalar; sem rede, simplesmente não há aviso.
class UpdateService {
  UpdateService._();

  static const _releases =
      'https://api.github.com/repos/paulokakoma/jolajuApp/releases?per_page=30';
  static const tagPrefix = 'gestao-win-v';

  static final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/vnd.github+json'},
    ),
  );

  static Future<AppUpdate?>? _check;

  /// Uma verificação por arranque da app (partilhada pelos ecrãs).
  static Future<AppUpdate?> check() => _check ??= _fetch();

  static Future<AppUpdate?> _fetch() async {
    try {
      final response = await _dio.get<List<dynamic>>(_releases);
      AppUpdate? best;
      for (final r in response.data ?? const []) {
        if (r is! Map || r['draft'] == true || r['prerelease'] == true) {
          continue;
        }
        final tag = r['tag_name']?.toString() ?? '';
        if (!tag.startsWith(tagPrefix)) continue;
        final version = tag.substring(tagPrefix.length);
        if (!isNewer(version, best?.version ?? AppConfig.appVersion)) continue;
        final asset = (r['assets'] as List? ?? const [])
            .whereType<Map>()
            .where((a) => a['name'].toString().toLowerCase().endsWith('.exe'))
            .firstOrNull;
        if (asset == null) continue;
        best = AppUpdate(
          version: version,
          downloadUrl: asset['browser_download_url'].toString(),
          fileName: asset['name'].toString(),
          notes: (r['body'] ?? '').toString().trim(),
        );
      }
      return best;
    } catch (_) {
      _check = null; // Sem rede: tenta outra vez na próxima vez.
      return null;
    }
  }

  /// `1.2.10` > `1.2.9`.
  static bool isNewer(String candidate, String current) {
    List<int> parts(String v) =>
        v.split('+').first.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    final a = parts(candidate), b = parts(current);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Descarrega o instalador para a pasta temporária; devolve o caminho.
  static Future<String> download(
    AppUpdate update,
    void Function(double progress) onProgress,
  ) async {
    final path = p.join(Directory.systemTemp.path, update.fileName);
    await _dio.download(
      update.downloadUrl,
      path,
      options: Options(receiveTimeout: const Duration(minutes: 10)),
      onReceiveProgress: (done, total) {
        if (total > 0) onProgress(done / total);
      },
    );
    return path;
  }

  /// Certificado de assinatura da Jolaju (autoassinado; thumbprint SHA-1).
  static const signerThumbprint = 'BE5C569101D628468491AF4ADE975E0BD3DB8254';

  /// Só se abre um instalador assinado pela Jolaju: um `.exe` trocado ou
  /// sem assinatura é recusado.
  static Future<bool> isSignedByJolaju(String path) async {
    final result = await Process.run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      "(Get-AuthenticodeSignature -LiteralPath '${path.replaceAll("'", "''")}')"
          '.SignerCertificate.Thumbprint',
    ]);
    return result.exitCode == 0 &&
        result.stdout.toString().trim().toUpperCase() == signerThumbprint;
  }

  /// Abre o instalador e fecha a app, para ele poder substituir os ficheiros.
  /// Os dados locais (base e sessão) ficam fora da pasta do programa.
  static Future<void> install(String installerPath) async {
    await Process.start(
      installerPath,
      const [],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}
