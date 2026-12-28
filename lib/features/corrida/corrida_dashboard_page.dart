import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../data/moveria_store.dart';
import '../../theme/moveria_design.dart';
import 'corrida_clima_service.dart';
import 'corrida_graficos.dart';
import 'corrida_mapa_resumo_page.dart';
import 'corrida_modelos.dart';
import 'corrida_registro_modelos.dart';
import 'execucao_corrida_page.dart';

const Color _corCard = Color(0xFF151E28);
const Color _corBorda = Color(0xFF2B3946);
const Color _corTextoSuave = Color(0xFFA0ADB9);
const Color _corLima = Color(0xFF70D8CB);
const Color _corOuroPR = Color(0xFFFFC857);

String _formatarRitmoRecorde(int segundosPorKm) {
  final minutos = segundosPorKm ~/ 60;
  final segundos = (segundosPorKm % 60).toString().padLeft(2, '0');
  return '$minutos:$segundos /km';
}

enum _FiltroGrafico { volume, desempenho, comparativos, distribuicao }

class CorridaDashboardPage extends StatefulWidget {
  const CorridaDashboardPage({super.key, this.resumo, this.onIniciarCorrida});

  final ResumoDashboardCorrida? resumo;
  final VoidCallback? onIniciarCorrida;

  @override
  State<CorridaDashboardPage> createState() => _CorridaDashboardPageState();
}

class _CorridaDashboardPageState extends State<CorridaDashboardPage> {
  _FiltroGrafico _filtroAtivo = _FiltroGrafico.volume;
  final List<SessaoCorrida> _corridasSalvas = [];

  final CorridaClimaService _climaService = CorridaClimaService();
  ClimaCorrida? _climaAtual;
  bool _carregandoClima = false;

  @override
  void initState() {
    super.initState();
    MoveriaStore.revision.addListener(_aoMudarDados);
    _carregarCorridas();
  }

  @override
  void dispose() {
    MoveriaStore.revision.removeListener(_aoMudarDados);
    _climaService.dispose();
    super.dispose();
  }

  void _aoMudarDados() => _carregarCorridas();

  Future<void> _carregarCorridas() async {
    try {
      final corridas = await MoveriaStore.instance.listarCorridas();
      if (!mounted) return;
      setState(() {
        _corridasSalvas
          ..clear()
          ..addAll(corridas);
      });
      await _atualizarClima();
    } catch (erro) {
      if (mounted) _mostrarErroArmazenamento(erro);
    }
  }

  Future<void> _atualizarClima() async {
    if (_carregandoClima) return;
    setState(() => _carregandoClima = true);

    try {
      // Usa a última coordenada registrada pelo usuário ou padrão Jacareí/SP
      double lat = -23.3050;
      double lon = -45.9658;
      for (final c in _corridasSalvas) {
        if (c.pontos.isNotEmpty) {
          lat = c.pontos.last.coordenada.latitude;
          lon = c.pontos.last.coordenada.longitude;
          break;
        }
      }

      final clima = await _climaService.consultar(
        latitude: lat,
        longitude: lon,
      );
      if (mounted) {
        setState(() {
          _climaAtual = clima;
          _carregandoClima = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _carregandoClima = false);
    }
  }

  void _mostrarErroArmazenamento(Object erro) {
    showFToast(
      context: context,
      title: Text('Não foi possível salvar/carregar os dados locais: $erro'),
    );
  }

  String _formatarData(DateTime d) {
    final dia = d.day.toString().padLeft(2, '0');
    final mes = d.month.toString().padLeft(2, '0');
    return '$dia/$mes';
  }

  String _formatarTempo(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Future<void> _iniciarNovaCorrida() async {
    if (widget.onIniciarCorrida != null) {
      widget.onIniciarCorrida!.call();
      return;
    }

    final sessao = await Navigator.of(context).push<SessaoCorrida>(
      MaterialPageRoute(builder: (_) => const ExecucaoCorridaPage()),
    );

    if (sessao != null && mounted) {
      try {
        await MoveriaStore.instance.salvarCorrida(sessao);
      } catch (erro) {
        if (!mounted) return;
        _mostrarErroArmazenamento(erro);
        return;
      }
      if (!mounted) return;
      setState(() {
        _corridasSalvas.removeWhere((corrida) => corrida.id == sessao.id);
        _corridasSalvas.insert(0, sessao);
      });
      showFToast(
        context: context,
        title: Text(
          'Corrida salva! ${sessao.distanciaTotalKm.toStringAsFixed(2)} km · '
          '${sessao.tipo.rotulo}',
        ),
      );
    }
  }

  Future<void> _confirmarExclusaoCorrida(int index) async {
    final corrida = _corridasSalvas[index];
    final confirmar = await showFDialog<bool>(
      context: context,
      builder: (ctx, style, animation) => MoveriaDialog(
        title: const Text(
          'Excluir corrida?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Deseja remover "${corrida.tipo.rotulo}" (${corrida.distanciaTotalKm.toStringAsFixed(2)} km)?',
          style: const TextStyle(color: _corTextoSuave),
        ),
        actions: [
          FButton(
            variant: .ghost,
            onPress: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FButton(
            variant: .destructive,
            onPress: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;
    try {
      await MoveriaStore.instance.excluirCorrida(corrida.id);
    } catch (erro) {
      if (!mounted) return;
      _mostrarErroArmazenamento(erro);
      return;
    }
    if (!mounted) return;
    setState(() => _corridasSalvas.removeAt(index));
    showFToast(context: context, title: const Text('Corrida excluída.'));
  }

  /// Extrai recordes pessoais automáticos (1 km, 5 km, 10 km) das corridas salvas
  List<RecordeCorrida> _calcularRecordesAutomaticos() {
    int? melhor1kSeg;
    DateTime? data1k;
    int? melhor5kSeg;
    DateTime? data5k;
    int? melhor10kSeg;
    DateTime? data10k;

    for (final c in _corridasSalvas) {
      // Melhor 1 km via parciais ou ritmo médio
      for (final p in c.parciaisKm) {
        if (p.ritmoSegPorKm > 0 &&
            (melhor1kSeg == null || p.ritmoSegPorKm < melhor1kSeg)) {
          melhor1kSeg = p.ritmoSegPorKm;
          data1k = c.dataHora;
        }
      }
      if (c.distanciaTotalKm >= 1.0 && c.ritmoMedioSegPorKm > 0) {
        if (melhor1kSeg == null || c.ritmoMedioSegPorKm < melhor1kSeg) {
          melhor1kSeg = c.ritmoMedioSegPorKm;
          data1k = c.dataHora;
        }
      }

      // Melhor 5 km (tempo proporcional se passou de 5 km)
      if (c.distanciaTotalKm >= 5.0 && c.tempoTotal.inSeconds > 0) {
        final tempo5k = ((c.tempoTotal.inSeconds / c.distanciaTotalKm) * 5.0)
            .round();
        if (melhor5kSeg == null || tempo5k < melhor5kSeg) {
          melhor5kSeg = tempo5k;
          data5k = c.dataHora;
        }
      }

      // Melhor 10 km
      if (c.distanciaTotalKm >= 10.0 && c.tempoTotal.inSeconds > 0) {
        final tempo10k = ((c.tempoTotal.inSeconds / c.distanciaTotalKm) * 10.0)
            .round();
        if (melhor10kSeg == null || tempo10k < melhor10kSeg) {
          melhor10kSeg = tempo10k;
          data10k = c.dataHora;
        }
      }
    }

    final recordes = <RecordeCorrida>[];
    if (melhor1kSeg != null && data1k != null) {
      recordes.add(
        RecordeCorrida(
          prova: '1 km',
          tempo: _formatarTempo(Duration(seconds: melhor1kSeg)),
          ritmo: _formatarRitmoRecorde(melhor1kSeg),
          data: data1k,
        ),
      );
    }
    if (melhor5kSeg != null && data5k != null) {
      recordes.add(
        RecordeCorrida(
          prova: '5 km',
          tempo: _formatarTempo(Duration(seconds: melhor5kSeg)),
          ritmo: _formatarRitmoRecorde(melhor5kSeg ~/ 5),
          data: data5k,
        ),
      );
    }
    if (melhor10kSeg != null && data10k != null) {
      recordes.add(
        RecordeCorrida(
          prova: '10 km',
          tempo: _formatarTempo(Duration(seconds: melhor10kSeg)),
          ritmo: _formatarRitmoRecorde(melhor10kSeg ~/ 10),
          data: data10k,
        ),
      );
    }
    return recordes;
  }

  ResumoDashboardCorrida _calcularResumoAtual() {
    if (widget.resumo != null && _corridasSalvas.isEmpty) {
      return widget.resumo!;
    }
    if (_corridasSalvas.isEmpty) {
      return ResumoDashboardCorrida.vazio();
    }

    final base = ResumoDashboardCorrida.vazio();
    final agora = DateTime.now();
    final inicioSemana = DateTime(
      agora.year,
      agora.month,
      agora.day,
    ).subtract(Duration(days: agora.weekday - 1));
    final inicioMes = DateTime(agora.year, agora.month, 1);
    final inicioAno = DateTime(agora.year, 1, 1);

    double kmSemana = 0;
    double kmMes = 0;
    double kmAno = 0;
    double kmTotal = 0;

    int tempoTotalSeg = 0;
    int melhorRitmo = 0;
    double maiorDist = 0;
    int maiorDuracaoMin = 0;
    int caloriasMes = 0;
    double elevacaoTotal = 0;
    final diasUnicosMes = <String>{};

    for (final c in _corridasSalvas) {
      kmTotal += c.distanciaTotalKm;
      tempoTotalSeg += c.tempoTotal.inSeconds;
      elevacaoTotal += c.elevacaoAcumuladaM;

      // Filtros reais por período
      if (!c.dataHora.isBefore(inicioSemana)) {
        kmSemana += c.distanciaTotalKm;
      }
      if (!c.dataHora.isBefore(inicioMes)) {
        kmMes += c.distanciaTotalKm;
        caloriasMes += c.caloriasEstimadas;
        diasUnicosMes.add(
          '${c.dataHora.year}-${c.dataHora.month}-${c.dataHora.day}',
        );
      }
      if (!c.dataHora.isBefore(inicioAno)) {
        kmAno += c.distanciaTotalKm;
      }

      if (c.distanciaTotalKm > maiorDist) maiorDist = c.distanciaTotalKm;
      final durMin = (c.tempoTotal.inSeconds / 60).round();
      if (durMin > maiorDuracaoMin) maiorDuracaoMin = durMin;

      final ritmo = c.ritmoMedioSegPorKm;
      if (ritmo > 0 && (melhorRitmo == 0 || ritmo < melhorRitmo)) {
        melhorRitmo = ritmo;
      }
    }

    final qtd = _corridasSalvas.length;
    final tempoTotalMin = (tempoTotalSeg / 60).round();
    final ritmoMedio = kmTotal > 0 ? (tempoTotalSeg / kmTotal).round() : 0;
    final velMedia = tempoTotalSeg > 0 ? kmTotal / (tempoTotalSeg / 3600) : 0.0;
    final ultima = _corridasSalvas.first;

    // Média real de treinos por semana desde a primeira corrida registrada
    final maisAntiga = _corridasSalvas.last.dataHora;
    final semanasAtivas =
        ((agora.difference(maisAntiga).inDays + 1) / 7.0).clamp(1.0, 520.0);

    return ResumoDashboardCorrida(
      kmMes: kmMes,
      kmSemana: kmSemana,
      kmAno: kmAno,
      totalCorridas: qtd,
      tempoTotalMin: tempoTotalMin,
      ritmoMedioSegPorKm: ritmoMedio,
      melhorRitmoSegPorKm: melhorRitmo,
      maiorDistanciaKm: maiorDist,
      maiorDuracaoMin: maiorDuracaoMin,
      mediaKmPorTreino: kmTotal / qtd,
      mediaTreinosPorSemana: qtd / semanasAtivas,
      caloriasTotaisMes: caloriasMes,
      fcMediaBpm: base.fcMediaBpm,
      fcMaxBpm: base.fcMaxBpm,
      velocidadeMediaKmh: velMedia,
      elevacaoPositivaM: elevacaoTotal.round(),
      diasAtivosMes: diasUnicosMes.length,
      sequenciaMetas: base.sequenciaMetas,
      percentualPlanejamento: base.percentualPlanejamento,
      recordesRecentes: _calcularRecordesAutomaticos(),
      kmPorDia: _corridasSalvas
          .take(7)
          .toList()
          .reversed
          .map((c) => PontoSerie(_formatarData(c.dataHora), c.distanciaTotalKm))
          .toList(),
      kmPorSemana: base.kmPorSemana,
      kmPorMes: base.kmPorMes,
      evolucaoRitmo: _corridasSalvas
          .take(6)
          .toList()
          .reversed
          .map(
            (c) => PontoSerie(
              _formatarData(c.dataHora),
              c.ritmoMedioSegPorKm / 60.0,
            ),
          )
          .toList(),
      evolucaoVelocidade: _corridasSalvas
          .take(6)
          .toList()
          .reversed
          .map(
            (c) => PontoSerie(_formatarData(c.dataHora), c.velocidadeMediaKmh),
          )
          .toList(),
      evolucaoFc: base.evolucaoFc,
      evolucaoVolume: _corridasSalvas
          .take(6)
          .toList()
          .reversed
          .map((c) => PontoSerie(_formatarData(c.dataHora), c.distanciaTotalKm))
          .toList(),
      evolucaoDistanciaMax: base.evolucaoDistanciaMax,
      evolucaoTempo: _corridasSalvas
          .take(6)
          .toList()
          .reversed
          .map(
            (c) => PontoSerie(
              _formatarData(c.dataHora),
              c.tempoTotal.inMinutes.toDouble(),
            ),
          )
          .toList(),
      comparativoSemanas: base.comparativoSemanas,
      comparativoMeses: base.comparativoMeses,
      comparativoAnos: base.comparativoAnos,
      distribuicaoTiposTreino: base.distribuicaoTiposTreino,
      distribuicaoZonasFc: base.distribuicaoZonasFc,
      evolucaoCarga: base.evolucaoCarga,
      proximoTreinoTitulo: base.proximoTreinoTitulo,
      proximoTreinoSubtitulo: base.proximoTreinoSubtitulo,
      ultimaCorridaTitulo:
          '${ultima.tipo.rotulo} — ${ultima.distanciaTotalKm.toStringAsFixed(2)} km',
      ultimaCorridaSubtitulo:
          '${_formatarData(ultima.dataHora)} · ${_formatarTempo(ultima.tempoTotal)} · '
          '${ResumoDashboardCorrida.formatarRitmo(ultima.ritmoMedioSegPorKm)}',
      metaSemanalKm: base.metaSemanalKm,
      metaMensalKm: base.metaMensalKm,
      proximaProvaNome: base.proximaProvaNome,
      diasParaProximaProva: base.diasParaProximaProva,
      progressoProximaProva: base.progressoProximaProva,
      proximoRecordeAlvo: base.proximoRecordeAlvo,
      alertas: base.alertas,
      sugestaoRecuperacao: base.sugestaoRecuperacao,
      resumoSemanaTexto:
          'Nesta semana você correu ${kmSemana.toStringAsFixed(2)} km '
          '(${kmMes.toStringAsFixed(1)} km no mês) com ritmo médio de '
          '${ResumoDashboardCorrida.formatarRitmo(ritmoMedio)}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _calcularResumoAtual();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Cabeçalho + Atalho para iniciar corrida
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Corrida',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Dashboard de desempenho, metas e evolução.',
                    style: TextStyle(fontSize: 13, color: _corTextoSuave),
                  ),
                ],
              ),
            ),
            FButton(
              onPress: _iniciarNovaCorrida,
              prefix: const Icon(FLucideIcons.play),
              child: const Text('Iniciar'),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Card de Clima em Tempo Real antes de correr
        if (_climaAtual != null) ...[
          _CardClimaAgora(clima: _climaAtual!),
          const SizedBox(height: 12),
        ],

        // Resumo da semana
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF142724),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _corLima.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              const Icon(FLucideIcons.zap, color: _corLima, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  d.resumoSemanaTexto,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Próximo treino & Última corrida
        Row(
          children: [
            Expanded(
              child: _CardDestaqueRapido(
                etiqueta: 'PRÓXIMO TREINO',
                titulo: d.proximoTreinoTitulo,
                subtitulo: d.proximoTreinoSubtitulo,
                icone: FLucideIcons.calendarDays,
                cor: Colors.lightBlueAccent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CardDestaqueRapido(
                etiqueta: 'ÚLTIMA CORRIDA',
                titulo: d.ultimaCorridaTitulo,
                subtitulo: d.ultimaCorridaSubtitulo,
                icone: FLucideIcons.footprints,
                cor: _corLima,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Meta semanal e mensal
        _CardMetas(
          kmSemana: d.kmSemana,
          metaSemana: d.metaSemanalKm,
          kmMes: d.kmMes,
          metaMes: d.metaMensalKm,
        ),
        const SizedBox(height: 16),

        // Recordes Pessoais (PRs) Automáticos
        if (d.recordesRecentes.isNotEmpty) ...[
          const _SecaoTitulo('Recordes pessoais (PRs)'),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < d.recordesRecentes.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _CardRecordePR(
                    recorde: d.recordesRecentes[i],
                    dataFormatada: _formatarData(d.recordesRecentes[i].data),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
        ],

        // Histórico de corridas salvas (com abrir mapa e excluir)
        if (_corridasSalvas.isNotEmpty) ...[
          const _SecaoTitulo('Corridas salvas'),
          const SizedBox(height: 10),
          for (var i = 0; i < _corridasSalvas.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: _corCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _corBorda),
              ),
              child: MoveriaActionTile(
                title: Text(
                  '${_corridasSalvas[i].tipo.rotulo} · '
                  '${_corridasSalvas[i].distanciaTotalKm.toStringAsFixed(2)} km',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  '${_formatarData(_corridasSalvas[i].dataHora)} · '
                  '${_formatarTempo(_corridasSalvas[i].tempoTotal)} · '
                  '${ResumoDashboardCorrida.formatarRitmo(_corridasSalvas[i].ritmoMedioSegPorKm)}',
                  style: const TextStyle(color: _corTextoSuave, fontSize: 12),
                ),
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF142724),
                  child: Icon(FLucideIcons.map, color: _corLima, size: 20),
                ),
                trailing: FButton.icon(
                  variant: .outline,
                  onPress: () => _confirmarExclusaoCorrida(i),
                  semanticsTooltip: 'Excluir corrida',
                  child: const Icon(
                    FLucideIcons.trash2,
                    color: Colors.redAccent,
                  ),
                ),
                onPress: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          CorridaMapaResumoPage(sessao: _corridasSalvas[i]),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
        ],

        // 1.1 Indicadores principais
        const _SecaoTitulo('Indicadores principais'),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            _CardKpi(
              'Km no mês',
              '${d.kmMes.toStringAsFixed(1)} km',
              FLucideIcons.calendarDays,
              _corLima,
            ),
            _CardKpi(
              'Km na semana',
              '${d.kmSemana.toStringAsFixed(1)} km',
              FLucideIcons.calendarRange,
              Colors.lightBlueAccent,
            ),
            _CardKpi(
              'Km no ano',
              '${d.kmAno.toStringAsFixed(1)} km',
              FLucideIcons.globe,
              _corLima,
            ),
            _CardKpi(
              'Corridas realizadas',
              '${d.totalCorridas}',
              FLucideIcons.footprints,
              Colors.purpleAccent,
            ),
            _CardKpi(
              'Tempo total',
              ResumoDashboardCorrida.formatarTempoTotal(d.tempoTotalMin),
              FLucideIcons.timer,
              Colors.orangeAccent,
            ),
            _CardKpi(
              'Ritmo médio geral',
              d.ritmoMedioSegPorKm > 0
                  ? ResumoDashboardCorrida.formatarRitmo(d.ritmoMedioSegPorKm)
                  : '--:-- /km',
              FLucideIcons.gauge,
              _corLima,
            ),
            _CardKpi(
              'Melhor ritmo',
              d.melhorRitmoSegPorKm > 0
                  ? ResumoDashboardCorrida.formatarRitmo(d.melhorRitmoSegPorKm)
                  : '--:-- /km',
              FLucideIcons.zap,
              Colors.amberAccent,
            ),
            _CardKpi(
              'Maior distância',
              '${d.maiorDistanciaKm.toStringAsFixed(1)} km',
              FLucideIcons.route,
              Colors.lightBlueAccent,
            ),
            _CardKpi(
              'Maior duração',
              ResumoDashboardCorrida.formatarTempoTotal(d.maiorDuracaoMin),
              FLucideIcons.hourglass,
              Colors.purpleAccent,
            ),
            _CardKpi(
              'Média km / treino',
              '${d.mediaKmPorTreino.toStringAsFixed(1)} km',
              FLucideIcons.ruler,
              Colors.tealAccent,
            ),
            _CardKpi(
              'Treinos / semana',
              '${d.mediaTreinosPorSemana.toStringAsFixed(1)}x',
              FLucideIcons.repeat,
              _corLima,
            ),
            _CardKpi(
              'Calorias no mês',
              '${d.caloriasTotaisMes} kcal',
              FLucideIcons.flame,
              Colors.deepOrangeAccent,
            ),
            _CardKpi(
              'FC média',
              d.fcMediaBpm > 0 ? '${d.fcMediaBpm} bpm' : '-- bpm',
              FLucideIcons.heart,
              Colors.pinkAccent,
            ),
            _CardKpi(
              'FC máxima',
              d.fcMaxBpm > 0 ? '${d.fcMaxBpm} bpm' : '-- bpm',
              FLucideIcons.heartPulse,
              Colors.redAccent,
            ),
            _CardKpi(
              'Velocidade média',
              '${d.velocidadeMediaKmh.toStringAsFixed(1)} km/h',
              FLucideIcons.wind,
              Colors.lightBlueAccent,
            ),
            _CardKpi(
              'Elevação positiva',
              '+${d.elevacaoPositivaM} m',
              FLucideIcons.mountain,
              Colors.greenAccent,
            ),
            _CardKpi(
              'Dias ativos (mês)',
              '${d.diasAtivosMes} dias',
              FLucideIcons.calendar,
              Colors.amberAccent,
            ),
            _CardKpi(
              'Sequência metas',
              '${d.sequenciaMetas} sem.',
              FLucideIcons.award,
              _corLima,
            ),
            _CardKpi(
              'Planejamento',
              '${d.percentualPlanejamento.round()}%',
              FLucideIcons.circleCheck,
              _corLima,
            ),
          ],
        ),
        const SizedBox(height: 22),

        // 1.2 Gráficos do dashboard
        const _SecaoTitulo('Gráficos de evolução'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chipFiltro('Volume (km)', _FiltroGrafico.volume),
            _chipFiltro('Desempenho', _FiltroGrafico.desempenho),
            _chipFiltro('Comparativos', _FiltroGrafico.comparativos),
            _chipFiltro('Distribuição', _FiltroGrafico.distribuicao),
          ],
        ),
        const SizedBox(height: 12),

        if (_filtroAtivo == _FiltroGrafico.volume) ...[
          CardGrafico(
            titulo: 'Quilometragem por corrida',
            subtitulo: 'Distância real registrada (km)',
            child: d.kmPorDia.isEmpty
                ? const _SemDadosGrafico()
                : GraficoBarras(dados: d.kmPorDia),
          ),
          const SizedBox(height: 12),
          CardGrafico(
            titulo: 'Evolução do volume de treinamento',
            subtitulo: 'Sessões recentes (km)',
            child: d.evolucaoVolume.length < 2
                ? const _SemDadosGrafico(
                    'Registre ao menos 2 corridas para ver a linha.',
                  )
                : GraficoLinha(dados: d.evolucaoVolume, unidade: 'km'),
          ),
          const SizedBox(height: 12),
          CardGrafico(
            titulo: 'Evolução do tempo de corrida',
            subtitulo: 'Minutos por sessão',
            child: d.evolucaoTempo.isEmpty
                ? const _SemDadosGrafico()
                : GraficoBarras(
                    dados: d.evolucaoTempo,
                    cor: Colors.purpleAccent,
                  ),
          ),
        ] else if (_filtroAtivo == _FiltroGrafico.desempenho) ...[
          CardGrafico(
            titulo: 'Evolução do ritmo médio',
            subtitulo: 'Minutos por km',
            child: d.evolucaoRitmo.length < 2
                ? const _SemDadosGrafico(
                    'Registre ao menos 2 corridas para ver a linha.',
                  )
                : GraficoLinha(dados: d.evolucaoRitmo, unidade: 'min/km'),
          ),
          const SizedBox(height: 12),
          CardGrafico(
            titulo: 'Evolução da velocidade',
            subtitulo: 'Velocidade média (km/h)',
            child: d.evolucaoVelocidade.length < 2
                ? const _SemDadosGrafico(
                    'Registre ao menos 2 corridas para ver a linha.',
                  )
                : GraficoLinha(
                    dados: d.evolucaoVelocidade,
                    cor: Colors.lightBlueAccent,
                    unidade: 'km/h',
                  ),
          ),
        ] else if (_filtroAtivo == _FiltroGrafico.comparativos) ...[
          CardGrafico(
            titulo: 'Comparativo entre semanas',
            subtitulo: 'Atual vs. anterior',
            child: d.comparativoSemanas.isEmpty
                ? const _SemDadosGrafico()
                : GraficoBarras(dados: d.comparativoSemanas, comparativo: true),
          ),
        ] else ...[
          CardGrafico(
            titulo: 'Distribuição dos tipos de treino',
            subtitulo: 'Proporção no mês atual',
            child: d.distribuicaoTiposTreino.isEmpty
                ? const _SemDadosGrafico()
                : GraficoDistribuicao(itens: d.distribuicaoTiposTreino),
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _chipFiltro(String rotulo, _FiltroGrafico filtro) {
    final ativo = _filtroAtivo == filtro;
    return FButton(
      variant: ativo ? .primary : .outline,
      size: .sm,
      onPress: () => setState(() => _filtroAtivo = filtro),
      child: Text(rotulo),
    );
  }
}

class _CardClimaAgora extends StatelessWidget {
  const _CardClimaAgora({required this.clima});
  final ClimaCorrida clima;

  @override
  Widget build(BuildContext context) {
    final calorAlto = clima.sensacaoC >= 32;
    final cor = calorAlto ? Colors.orangeAccent : Colors.lightBlueAccent;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            calorAlto ? FLucideIcons.sun : FLucideIcons.cloudSun,
            color: cor,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CLIMA AGORA · ${clima.temperaturaC.round()}°C (Sensação ${clima.sensacaoC.round()}°C)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: cor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  clima.recomendacao,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white70,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardRecordePR extends StatelessWidget {
  const _CardRecordePR({
    required this.recorde,
    required this.dataFormatada,
  });

  final RecordeCorrida recorde;
  final String dataFormatada;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _corOuroPR.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                FLucideIcons.trophy,
                size: 13,
                color: _corOuroPR,
              ),
              const SizedBox(width: 4),
              Text(
                recorde.prova,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: _corOuroPR,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              recorde.tempo,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            dataFormatada,
            style: const TextStyle(fontSize: 10, color: _corTextoSuave),
          ),
        ],
      ),
    );
  }
}

class _SemDadosGrafico extends StatelessWidget {
  const _SemDadosGrafico([this.mensagem = 'Nenhuma corrida registrada ainda.']);
  final String mensagem;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          mensagem,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: _corTextoSuave),
        ),
      ),
    );
  }
}

class _SecaoTitulo extends StatelessWidget {
  const _SecaoTitulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Text(
      texto.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        letterSpacing: 1.0,
        fontWeight: FontWeight.w700,
        color: _corTextoSuave,
      ),
    );
  }
}

class _CardDestaqueRapido extends StatelessWidget {
  const _CardDestaqueRapido({
    required this.etiqueta,
    required this.titulo,
    required this.subtitulo,
    required this.icone,
    required this.cor,
  });

  final String etiqueta;
  final String titulo;
  final String subtitulo;
  final IconData icone;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _corBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 16, color: cor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w800,
                    color: cor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            titulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: _corTextoSuave),
          ),
        ],
      ),
    );
  }
}

class _CardMetas extends StatelessWidget {
  const _CardMetas({
    required this.kmSemana,
    required this.metaSemana,
    required this.kmMes,
    required this.metaMes,
  });

  final double kmSemana;
  final double metaSemana;
  final double kmMes;
  final double metaMes;

  @override
  Widget build(BuildContext context) {
    final progSem = metaSemana <= 0
        ? 0.0
        : (kmSemana / metaSemana).clamp(0.0, 1.0);
    final progMes = metaMes <= 0 ? 0.0 : (kmMes / metaMes).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _corBorda),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Meta semanal',
                style: TextStyle(fontSize: 12, color: _corTextoSuave),
              ),
              Text(
                '${kmSemana.toStringAsFixed(1)} / ${metaSemana.toStringAsFixed(0)} km',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progSem,
              minHeight: 7,
              color: Colors.lightBlueAccent,
              backgroundColor: const Color(0xFF262D38),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Meta mensal',
                style: TextStyle(fontSize: 12, color: _corTextoSuave),
              ),
              Text(
                '${kmMes.toStringAsFixed(1)} / ${metaMes.toStringAsFixed(0)} km',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progMes,
              minHeight: 7,
              color: _corLima,
              backgroundColor: const Color(0xFF262D38),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardKpi extends StatelessWidget {
  const _CardKpi(this.titulo, this.valor, this.icone, this.cor);

  final String titulo;
  final String valor;
  final IconData icone;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _corBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icone, size: 18, color: cor),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  valor,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: _corTextoSuave),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
