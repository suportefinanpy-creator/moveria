class FatorScoreRecuperacao {
  const FatorScoreRecuperacao({
    required this.nome,
    required this.pontos,
    required this.maximo,
  });

  final String nome;
  final double pontos;
  final double maximo;

  double get proporcao =>
      maximo <= 0 ? 0.0 : (pontos / maximo).clamp(0.0, 1.0).toDouble();
}

class RegistroBemEstar {
  const RegistroBemEstar({
    required this.id,
    required this.data,
    required this.qualidadeSono, // 1 a 5
    required this.horasDormidas,
    required this.nivelFadiga, // 1 (baixa) a 5 (alta)
    required this.nivelEstresse, // 1 (baixo) a 5 (alto)
    required this.disposicaoFisica, // 1 a 5
    required this.recuperacaoMuscular, // 1 a 5
    required this.dorMuscular, // 1 (nenhuma) a 5 (intensa)
    this.fcRepousoBpm, // opcional
    this.hrvMs, // opcional
    this.observacao = '',
  });

  final String id;
  final DateTime data;
  final int qualidadeSono;
  final double horasDormidas;
  final int nivelFadiga;
  final int nivelEstresse;
  final int disposicaoFisica;
  final int recuperacaoMuscular;
  final int dorMuscular;
  final int? fcRepousoBpm;
  final int? hrvMs;
  final String observacao;

  /// Score geral de recuperação (0 a 100%)
  /// Pontos de cada componente tornam o score explicável na interface.
  List<FatorScoreRecuperacao> get fatoresScore => [
    FatorScoreRecuperacao(
      nome: 'Qualidade do sono',
      pontos: (qualidadeSono / 5) * 20,
      maximo: 20,
    ),
    FatorScoreRecuperacao(
      nome: 'Horas dormidas',
      pontos: (horasDormidas / 8.0).clamp(0.0, 1.0).toDouble() * 15,
      maximo: 15,
    ),
    FatorScoreRecuperacao(
      nome: 'Disposição física',
      pontos: (disposicaoFisica / 5) * 15,
      maximo: 15,
    ),
    FatorScoreRecuperacao(
      nome: 'Recuperação muscular',
      pontos: (recuperacaoMuscular / 5) * 20,
      maximo: 20,
    ),
    FatorScoreRecuperacao(
      nome: 'Fadiga',
      pontos: ((6 - nivelFadiga) / 5) * 12,
      maximo: 12,
    ),
    FatorScoreRecuperacao(
      nome: 'Estresse',
      pontos: ((6 - nivelEstresse) / 5) * 8,
      maximo: 8,
    ),
    FatorScoreRecuperacao(
      nome: 'Dor muscular',
      pontos: ((6 - dorMuscular) / 5) * 10,
      maximo: 10,
    ),
  ];

  int get scoreRecuperacao => fatoresScore
      .fold<double>(0, (total, fator) => total + fator.pontos)
      .round()
      .clamp(0, 100)
      .toInt();

  String get classificacao => switch (scoreRecuperacao) {
        >= 75 => 'Pronto para treinar',
        >= 55 => 'Recuperação moderada',
        _ => 'Recuperação insuficiente',
      };
}

class ResumoRecuperacao {
  const ResumoRecuperacao({
    required this.diasConsecutivosTreino,
    required this.descansosNaSemana,
    required this.historico,
  });

  final int diasConsecutivosTreino;
  final int descansosNaSemana;
  final List<RegistroBemEstar> historico;

  RegistroBemEstar? get registroHoje =>
      historico.isNotEmpty ? historico.first : null;

  /// 15. Alertas automáticos de recuperação insuficiente
  List<String> get alertas {
    final lista = <String>[];
    final hoje = registroHoje;
    if (hoje != null) {
      if (hoje.scoreRecuperacao < 55) {
        lista.add(
          'Score de recuperação baixo (${hoje.scoreRecuperacao}%). Considere um treino regenerativo ou descanso hoje.',
        );
      }
      if (hoje.horasDormidas < 6.0) {
        lista.add(
          'Apenas ${hoje.horasDormidas.toStringAsFixed(1)}h de sono registradas. A falta de sono aumenta o risco de lesão.',
        );
      }
      if (hoje.dorMuscular >= 4) {
        lista.add(
          'Dor muscular elevada (${hoje.dorMuscular}/5). Evite sobrecarga no mesmo grupo muscular hoje.',
        );
      }
    }
    if (diasConsecutivosTreino >= 5) {
      lista.add(
        '$diasConsecutivosTreino dias consecutivos de treino. Programe um dia de descanso ativo.',
      );
    }
    return lista;
  }

  factory ResumoRecuperacao.vazio() => const ResumoRecuperacao(
        diasConsecutivosTreino: 0,
        descansosNaSemana: 0,
        historico: [],
      );
}