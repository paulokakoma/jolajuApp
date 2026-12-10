/// Estado de sincronização de uma entidade local.
enum LocalSyncState {
  synced('SINCRONIZADO', 'Sincronizado'),
  pending('PENDENTE', 'Pendente'),
  rejected('REJEITADO', 'Rejeitado'),
  conflict('CONFLITO', 'Conflito');

  const LocalSyncState(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static LocalSyncState fromDb(String? value) {
    return LocalSyncState.values.firstWhere(
      (state) => state.dbValue == value?.toUpperCase(),
      orElse: () => LocalSyncState.synced,
    );
  }
}
