/// Gate that requires a short run of fresh, usable GPS stream samples.
class CorridaGpsReadiness {
  static const int amostrasNecessarias = 3;
  static const Duration intervaloMaximo = Duration(seconds: 10);

  DateTime? _ultimaAmostra;
  int _amostrasConsecutivas = 0;

  bool get pronto => _amostrasConsecutivas >= amostrasNecessarias;
  int get amostrasValidas => _amostrasConsecutivas;

  /// Returns true when [timestamp] extends a fresh sequence of valid fixes.
  bool observar({required bool utilizavel, required DateTime timestamp}) {
    if (!utilizavel) {
      reset();
      return false;
    }

    final anterior = _ultimaAmostra;
    _ultimaAmostra = timestamp;
    if (anterior == null) {
      _amostrasConsecutivas = 1;
      return pronto;
    }

    final intervalo = timestamp.difference(anterior);
    if (intervalo <= Duration.zero) {
      _amostrasConsecutivas = 0;
      return false;
    }
    if (intervalo > intervaloMaximo) {
      _amostrasConsecutivas = 1;
      return false;
    }

    _amostrasConsecutivas++;
    return pronto;
  }

  void reset() {
    _ultimaAmostra = null;
    _amostrasConsecutivas = 0;
  }
}
