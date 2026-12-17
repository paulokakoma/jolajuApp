import 'package:flutter/foundation.dart';

/// Avisa que os dados locais mudaram, independentemente da sincronização.
///
/// É isto que faz as outras abas recarregar logo depois de uma escrita local,
/// sem exigir ligação ao servidor.
class LocalDataRevision extends ValueNotifier<int> {
  LocalDataRevision() : super(0);

  void changed() => value++;
}
