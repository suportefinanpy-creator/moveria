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

  bool get ehHoje {
    final agora = DateTime.now();
    return data.year == agora.year &&
        data.month == agora.month &&
        data.day == agora.day;
  }

  /// Score geral de recuperação (0 a 100%)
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
        >= 80 => 'Pronto para evoluir',
        >= 55 => 'Recuperação moderada',
        _ => 'Recuperação insuficiente',
      };

  /// Recomendação prescritiva para o treino do dia
  String get recomendacaoTreinoHoje => switch (scoreRecuperacao) {
        >= 80 =>
          'Dia ideal para buscar progressão de carga, bater recordes ou fazer treinos intensos.',
        >= 55 =>
          'Mantenha o volume planejado, mas evite ir até a falha muscular absoluta hoje.',
        _ =>
          'Reduza a carga em 15–20%, foque em mobilidade/regenerativo ou tire o dia off.',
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

  RegistroBemEstar? get registroHoje {
    for (final item in historico) {
      if (item.ehHoje) return item;
    }
    return null;
  }

  RegistroBemEstar? get ultimoRegistro =>
      historico.isNotEmpty ? historico.first : null;

  /// Média individual histórica de FC de repouso (excluindo o registro de hoje)
  double? get mediaHistoricaFcRepouso {
    final anteriores = historico
        .where((r) => !r.ehHoje && r.fcRepousoBpm != null && r.fcRepousoBpm! > 0)
        .map((r) => r.fcRepousoBpm!)
        .toList();
    if (anteriores.isEmpty) return null;
    final soma = anteriores.fold<int>(0, (a, b) => a + b);
    return soma / anteriores.length;
  }

  /// Média individual histórica de HRV (excluindo o registro de hoje)
  double? get mediaHistoricaHrv {
    final anteriores = historico
        .where((r) => !r.ehHoje && r.hrvMs != null && r.hrvMs! > 0)
        .map((r) => r.hrvMs!)
        .toList();
    if (anteriores.isEmpty) return null;
    final soma = anteriores.fold<int>(0, (a, b) => a + b);
    return soma / anteriores.length;
  }

  /// Alertas automáticos de recuperação + baseline individual de FC/HRV
  List<String> get alertas {
    final lista = <String>[];
    final ref = registroHoje ?? ultimoRegistro;
    if (ref != null) {
      if (ref.scoreRecuperacao < 55) {
        lista.add(
          'Score de recuperação baixo (${ref.scoreRecuperacao}%). Considere um treino regenerativo ou descanso hoje.',
        );
      }
      if (ref.horasDormidas < 6.0) {
        lista.add(
          'Apenas ${ref.horasDormidas.toStringAsFixed(1)}h de sono registradas. A falta de sono aumenta o risco de lesão.',
        );
      }
      if (ref.dorMuscular >= 4) {
        lista.add(
          'Dor muscular elevada (${ref.dorMuscular}/5). Evite sobrecarga no mesmo grupo muscular hoje.',
        );
      }

      // Comparação com baseline individual de FC de repouso
      final mediaFc = mediaHistoricaFcRepouso;
      if (ref.fcRepousoBpm != null && mediaFc != null) {
        final diffFc = ref.fcRepousoBpm! - mediaFc;
        if (diffFc >= 5) {
          lista.add(
            'FC de repouso (${ref.fcRepousoBpm} bpm) está ${diffFc.round()} bpm acima da sua média (${mediaFc.round()} bpm) — sinal de fadiga ou estresse fisiológico.',
          );
        }
      }

      // Comparação com baseline individual de HRV
      final mediaHrv = mediaHistoricaHrv;
      if (ref.hrvMs != null && mediaHrv != null && mediaHrv > 0) {
        final quedaPercent = ((mediaHrv - ref.hrvMs!) / mediaHrv) * 100;
        if (quedaPercent >= 15) {
          lista.add(
            'HRV (${ref.hrvMs} ms) está ${quedaPercent.round()}% abaixo da sua média (${mediaHrv.round()} ms). Priorize recuperação hoje.',
          );
        }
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
