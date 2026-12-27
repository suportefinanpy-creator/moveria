/// Resume the observed GPS stream quality without keeping coordinates.
class CorridaQualidadeGps {
  const CorridaQualidadeGps._({required this.pontuacao, required this.rotulo});

  final int pontuacao;
  final String rotulo;

  static CorridaQualidadeGps avaliar({
    required int recebidas,
    required int descartadas,
    required int lacunas,
  }) {
    if (recebidas <= 0) {
      return const CorridaQualidadeGps._(pontuacao: 0, rotulo: 'Sem dados');
    }
    final taxaDescarte = (descartadas / recebidas).clamp(0.0, 1.0);
    final penalidadeLacunas = lacunas.clamp(0, 12).toInt() * 8;
    final pontuacao =
        (100 - (taxaDescarte * 70).round() - penalidadeLacunas)
            .clamp(0, 100)
            .toInt();
    final rotulo = pontuacao >= 85 && lacunas == 0
        ? 'Boa'
        : pontuacao >= 60
        ? 'Atencao'
        : 'Fraca';
    return CorridaQualidadeGps._(
      pontuacao: pontuacao,
      rotulo: rotulo,
    );
  }
}
