import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../data/moveria_store.dart';
import '../../theme/moveria_design.dart';
import '../corrida/corrida_registro_modelos.dart';
import '../treinos/treinos_modelos.dart';
import 'check_in_bem_estar_sheet.dart';
import 'recuperacao_modelos.dart';

const Color _moveriaCard = Color(0xFF151E28);
const Color _moveriaBorda = Color(0xFF2B3946);
const Color _moveriaTextoSuave = Color(0xFFA0ADB9);
const Color _moveriaLima = Color(0xFF70D8CB);

class RecuperacaoPage extends StatefulWidget {
  const RecuperacaoPage({super.key, this.resumo});

  final ResumoRecuperacao? resumo;

  @override
  State<RecuperacaoPage> createState() => _RecuperacaoPageState();
}

class _RecuperacaoPageState extends State<RecuperacaoPage> {
  late int _diasConsecutivos;
  late int _descansosSemana;
  late List<RegistroBemEstar> _historico;
  bool _descansoRegistradoHoje = false;

  @override
  void initState() {
    super.initState();
    MoveriaStore.revision.addListener(_aoMudarDados);
    final dados = widget.resumo ?? ResumoRecuperacao.vazio();
    _diasConsecutivos = dados.diasConsecutivosTreino;
    _descansosSemana = dados.descansosNaSemana;
    _historico = List<RegistroBemEstar>.from(dados.historico);
    _carregarDadosLocais();
  }

  @override
  void dispose() {
    MoveriaStore.revision.removeListener(_aoMudarDados);
    super.dispose();
  }

  void _aoMudarDados() => _carregarDadosLocais();

  int _calcularDiasConsecutivosReais(
    List<RegistroTreino> treinos,
    List<SessaoCorrida> corridas,
  ) {
    if (_descansoRegistradoHoje) return 0;

    final diasAtivos = <String>{};
    for (final t in treinos) {
      if (t.status == StatusTreino.concluido) {
        diasAtivos.add(
          '${t.dataHora.year}-${t.dataHora.month}-${t.dataHora.day}',
        );
      }
    }
    for (final c in corridas) {
      diasAtivos.add(
        '${c.dataHora.year}-${c.dataHora.month}-${c.dataHora.day}',
      );
    }

    if (diasAtivos.isEmpty) return 0;

    final hoje = DateTime.now();
    var cursor = DateTime(hoje.year, hoje.month, hoje.day);
    String chave(DateTime d) => '${d.year}-${d.month}-${d.day}';

    if (!diasAtivos.contains(chave(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }

    var streak = 0;
    while (diasAtivos.contains(chave(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Future<void> _carregarDadosLocais() async {
    try {
      final resultados = await Future.wait([
        MoveriaStore.instance.listarCheckIns(),
        MoveriaStore.instance.carregarEstadoRecuperacao(),
        MoveriaStore.instance.listarTreinos(),
        MoveriaStore.instance.listarCorridas(),
      ]);
      if (!mounted) return;

      final historico = resultados[0] as List<RegistroBemEstar>;
      final estado = resultados[1] as Map<String, int>?;
      final treinos = resultados[2] as List<RegistroTreino>;
      final corridas = resultados[3] as List<SessaoCorrida>;

      final streakCalculado = _calcularDiasConsecutivosReais(treinos, corridas);

      setState(() {
        _historico
          ..clear()
          ..addAll(historico);
        _diasConsecutivos = streakCalculado;
        if (estado != null) {
          _descansosSemana = estado['descansosNaSemana'] ?? _descansosSemana;
        }
      });
    } catch (erro) {
      if (mounted) {
        showFToast(
          context: context,
          title: Text('Não foi possível carregar os dados locais: $erro'),
        );
      }
    }
  }

  ResumoRecuperacao get _resumoAtual => ResumoRecuperacao(
        diasConsecutivosTreino: _diasConsecutivos,
        descansosNaSemana: _descansosSemana,
        historico: _historico,
      );

  String _formatarData(DateTime d) {
    final dia = d.day.toString().padLeft(2, '0');
    final mes = d.month.toString().padLeft(2, '0');
    return '$dia/$mes';
  }

  Color _corScore(int score) {
    if (score >= 80) return _moveriaLima;
    if (score >= 55) return Colors.amberAccent;
    return Colors.redAccent;
  }

  Future<void> _fazerOuEditarCheckIn() async {
    final existenteHoje = _resumoAtual.registroHoje;
    final atualizado = await abrirCheckInBemEstar(
      context,
      registroExistente: existenteHoje,
    );

    if (atualizado != null && mounted) {
      try {
        await MoveriaStore.instance.salvarCheckIn(atualizado);
      } catch (erro) {
        if (!mounted) return;
        showFToast(
          context: context,
          title: Text('Check-in não foi salvo no aparelho: $erro'),
        );
        return;
      }
      if (!mounted) return;
      setState(() {
        _historico.removeWhere((item) => item.id == atualizado.id);
        _historico.insert(0, atualizado);
      });
      showFToast(
        context: context,
        title: Text(
          existenteHoje != null
              ? 'Check-in de hoje atualizado! Score: ${atualizado.scoreRecuperacao}%'
              : 'Check-in salvo! Score de recuperação: ${atualizado.scoreRecuperacao}%',
        ),
      );
    }
  }

  Future<void> _registrarDescanso() async {
    final novosDescansos = _descansosSemana + 1;
    try {
      await MoveriaStore.instance.salvarEstadoRecuperacao(
        diasConsecutivos: 0,
        descansosNaSemana: novosDescansos,
      );
    } catch (erro) {
      if (mounted) {
        showFToast(
          context: context,
          title: Text('Dia de descanso não foi salvo: $erro'),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _descansoRegistradoHoje = true;
      _diasConsecutivos = 0;
      _descansosSemana = novosDescansos;
    });
    showFToast(
      context: context,
      title: const Text('Dia de descanso registrado! Sequência zerada.'),
    );
  }

  Future<void> _excluirCheckIn(RegistroBemEstar item) async {
    final confirmar = await showFDialog<bool>(
      context: context,
      builder: (dialogContext, style, animation) => MoveriaDialog(
        title: const Text('Excluir check-in?'),
        content: const Text('O registro será removido deste aparelho.'),
        actions: [
          FButton(
            variant: .ghost,
            onPress: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FButton(
            variant: .primary,
            onPress: () => Navigator.pop(dialogContext, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await MoveriaStore.instance.excluirCheckIn(item.id);
      if (!mounted) return;
      setState(
        () => _historico.removeWhere((registro) => registro.id == item.id),
      );
      showFToast(context: context, title: const Text('Check-in excluído.'));
    } catch (erro) {
      if (mounted) {
        showFToast(
          context: context,
          title: Text('Não foi possível excluir o check-in: $erro'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final resumo = _resumoAtual;
    final hoje = resumo.registroHoje ?? resumo.ultimoRegistro;
    final jaFezHoje = resumo.registroHoje != null;
    final alertas = resumo.alertas;
    final corHoje = _corScore(hoje?.scoreRecuperacao ?? 0);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Recuperação e bem-estar',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800, color: Colors.white),
        ),
        const SizedBox(height: 4),
        const Text(
          'Acompanhe sono, fadiga, estresse e sinais do seu corpo.',
          style: TextStyle(fontSize: 13, color: _moveriaTextoSuave),
        ),
        const SizedBox(height: 16),

        // Questionário diário (cria ou edita o de hoje) + Registro de descanso
        Row(
          children: [
            Expanded(
              child: FButton(
                variant: .primary,
                onPress: _fazerOuEditarCheckIn,
                prefix: Icon(
                  jaFezHoje ? FLucideIcons.pencil : FLucideIcons.clipboardCheck,
                ),
                child: Text(jaFezHoje ? 'Editar hoje' : 'Check-in diário'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FButton(
                variant: .outline,
                onPress: _registrarDescanso,
                prefix: const Icon(FLucideIcons.moon),
                child: const Text('Registrar descanso'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Alertas automáticos de recuperação e baseline fisiológico
        if (alertas.isNotEmpty) ...[
          for (final alerta in alertas)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF2B1C19),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    FLucideIcons.triangleAlert,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      alerta,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
        ],

        // Estado vazio orientado caso ainda não haja check-ins
        if (hoje == null) ...[
          _EstadoVazioRecuperacao(onFazerCheckIn: _fazerOuEditarCheckIn),
          const SizedBox(height: 16),
        ] else ...[
          // Score principal + Recomendação Prescritiva do Dia
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _moveriaCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: corHoje.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: hoje.scoreRecuperacao / 100,
                            strokeWidth: 7,
                            color: corHoje,
                            backgroundColor: const Color(0xFF262D38),
                          ),
                          Center(
                            child: Text(
                              '${hoje.scoreRecuperacao}%',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: corHoje,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            jaFezHoje
                                ? 'SCORE DE HOJE'
                                : 'ÚLTIMO SCORE (${_formatarData(hoje.data)})',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w800,
                              color: corHoje,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            hoje.classificacao,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          if (hoje.observacao.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              hoje.observacao,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _moveriaTextoSuave,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: corHoje.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: corHoje.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(FLucideIcons.sparkles, size: 16, color: corHoje),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hoje.recomendacaoTreinoHoje,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Gráfico de tendência dos últimos 7 check-ins
          if (_historico.length >= 2) ...[
            _GraficoTendenciaRecuperacao(
              registros: _historico.take(7).toList().reversed.toList(),
              corScore: _corScore,
              formatarData: _formatarData,
            ),
            const SizedBox(height: 16),
          ],

          // Explicabilidade do Score
          ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text(
              'Como o score foi calculado',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            children: [
              for (final fator in hoje.fatoresScore)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          fator.nome,
                          style: const TextStyle(
                            color: _moveriaTextoSuave,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 88,
                        child: LinearProgressIndicator(
                          value: fator.proporcao,
                          color: corHoje,
                          backgroundColor: const Color(0xFF262D38),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 42,
                        child: Text(
                          '${fator.pontos.round()}/${fator.maximo.round()}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const _SecaoTitulo('Indicadores recentes'),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.55,
            children: [
              _CardIndicador(
                titulo: 'Qualidade do sono',
                valor: '${hoje.qualidadeSono} / 5',
                icone: FLucideIcons.moon,
                cor: Colors.lightBlueAccent,
              ),
              _CardIndicador(
                titulo: 'Horas dormidas',
                valor: '${hoje.horasDormidas.toStringAsFixed(1)} h',
                icone: FLucideIcons.clock,
                cor: Colors.lightBlueAccent,
              ),
              _CardIndicador(
                titulo: 'Fadiga',
                valor: '${hoje.nivelFadiga} / 5',
                icone: FLucideIcons.batteryWarning,
                cor: Colors.orangeAccent,
              ),
              _CardIndicador(
                titulo: 'Estresse',
                valor: '${hoje.nivelEstresse} / 5',
                icone: FLucideIcons.brain,
                cor: Colors.orangeAccent,
              ),
              _CardIndicador(
                titulo: 'Disposição física',
                valor: '${hoje.disposicaoFisica} / 5',
                icone: FLucideIcons.zap,
                cor: _moveriaLima,
              ),
              _CardIndicador(
                titulo: 'Recup. muscular',
                valor: '${hoje.recuperacaoMuscular} / 5',
                icone: FLucideIcons.dumbbell,
                cor: _moveriaLima,
              ),
              _CardIndicador(
                titulo: 'Dor muscular',
                valor: '${hoje.dorMuscular} / 5',
                icone: FLucideIcons.bandage,
                cor: Colors.redAccent,
              ),
              _CardIndicador(
                titulo: resumo.mediaHistoricaFcRepouso != null
                    ? 'FC / HRV (média ${resumo.mediaHistoricaFcRepouso!.round()} bpm)'
                    : 'FC repouso / HRV',
                valor:
                    '${hoje.fcRepousoBpm ?? "--"} bpm · ${hoje.hrvMs ?? "--"} ms',
                icone: FLucideIcons.heart,
                cor: Colors.pinkAccent,
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],

        // Dias consecutivos (automático) & Descansos na semana
        Row(
          children: [
            Expanded(
              child: _CardIndicador(
                titulo: 'Dias seguidos treinando',
                valor: '$_diasConsecutivos dias',
                icone: FLucideIcons.flame,
                cor: Colors.orangeAccent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _CardIndicador(
                titulo: 'Descansos na semana',
                valor: '$_descansosSemana dia(s)',
                icone: FLucideIcons.activity,
                cor: Colors.tealAccent,
              ),
            ),
          ],
        ),

        if (_historico.isNotEmpty) ...[
          const SizedBox(height: 20),
          const _SecaoTitulo('Histórico de recuperação e check-ins'),
          const SizedBox(height: 10),
          for (final item in _historico)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _moveriaCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _moveriaBorda),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _corScore(item.scoreRecuperacao)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        '${item.scoreRecuperacao}%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: _corScore(item.scoreRecuperacao),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_formatarData(item.data)} · ${item.classificacao}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Sono ${item.horasDormidas.toStringAsFixed(1)}h · '
                          'Fadiga ${item.nivelFadiga}/5 · '
                          'Dor ${item.dorMuscular}/5'
                          '${item.hrvMs != null ? ' · HRV ${item.hrvMs}ms' : ''}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _moveriaTextoSuave,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FButton.icon(
                    variant: .outline,
                    onPress: () => _excluirCheckIn(item),
                    semanticsTooltip: 'Excluir check-in',
                    child: const Icon(FLucideIcons.trash2),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}

class _GraficoTendenciaRecuperacao extends StatelessWidget {
  const _GraficoTendenciaRecuperacao({
    required this.registros,
    required this.corScore,
    required this.formatarData,
  });

  final List<RegistroBemEstar> registros;
  final Color Function(int) corScore;
  final String Function(DateTime) formatarData;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _moveriaCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _moveriaBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TENDÊNCIA DOS ÚLTIMOS CHECK-INS',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
              color: _moveriaTextoSuave,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: registros.map((r) {
                final score = r.scoreRecuperacao;
                final cor = corScore(score);
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '$score%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: cor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: (score / 100).clamp(0.1, 1.0),
                            widthFactor: 0.48,
                            child: Container(
                              decoration: BoxDecoration(
                                color: cor.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatarData(r.data),
                        style: const TextStyle(
                          fontSize: 10,
                          color: _moveriaTextoSuave,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _EstadoVazioRecuperacao extends StatelessWidget {
  const _EstadoVazioRecuperacao({required this.onFazerCheckIn});
  final VoidCallback onFazerCheckIn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _moveriaCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _moveriaBorda),
      ),
      child: Column(
        children: [
          const Icon(FLucideIcons.heartPulse, size: 40, color: _moveriaLima),
          const SizedBox(height: 12),
          const Text(
            'Monitore sua prontidão diária',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          const Text(
            'Leva 15 segundos: avalie seu sono, fadiga e dor muscular para receber uma recomendação de carga ideal e prevenir lesões.',
            style: TextStyle(fontSize: 12.5, color: _moveriaTextoSuave),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          FButton(
            size: .sm,
            onPress: onFazerCheckIn,
            child: const Text('Fazer primeiro check-in'),
          ),
        ],
      ),
    );
  }
}

class _SecaoTitulo extends StatelessWidget {
  const _SecaoTitulo(this.titulo);
  final String titulo;

  @override
  Widget build(BuildContext context) {
    return Text(
      titulo.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        letterSpacing: 1.0,
        fontWeight: FontWeight.w700,
        color: _moveriaTextoSuave,
      ),
    );
  }
}

class _CardIndicador extends StatelessWidget {
  const _CardIndicador({
    required this.titulo,
    required this.valor,
    required this.icone,
    required this.cor,
  });

  final String titulo;
  final String valor;
  final IconData icone;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _moveriaCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _moveriaBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icone, size: 20, color: cor),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  valor,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: _moveriaTextoSuave),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
