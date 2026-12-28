import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../data/moveria_store.dart';
import '../../theme/moveria_design.dart';
import '../corrida/corrida_registro_modelos.dart';
import '../recuperacao/recuperacao_modelos.dart';
import '../treinos/detalhe_treino_sheet.dart';
import '../treinos/treinos_modelos.dart';
import 'painel_detalhe_sheet.dart';
import 'painel_modelos.dart';

const Color _corFundo = Color(0xFF0C1219);
const Color _corCard = Color(0xFF151E28);
const Color _corBorda = Color(0xFF2B3946);
const Color _corTextoSuave = Color(0xFFA0ADB9);
const Color _corLima = Color(0xFF70D8CB);

enum _PeriodoPainel {
  seteDias('7D', 7),
  trintaDias('30D', 30),
  noventaDias('90D', 90),
  tudo('Tudo', null);

  const _PeriodoPainel(this.rotulo, this.dias);
  final String rotulo;
  final int? dias;
}

enum _FiltroAtividade {
  todos('Todos'),
  treinos('Treinos'),
  corridas('Corridas'),
  bemEstar('Bem-estar');

  const _FiltroAtividade(this.rotulo);
  final String rotulo;
}

class PainelPage extends StatefulWidget {
  const PainelPage({
    super.key,
    this.onRegistrarCorrida,
    this.onRegistrarTreino,
    this.onRegistrarCheckIn,
    this.onAbrirCorrida,
    this.onRepetirTreino,
    this.onSalvarTreinoComoFicha,
  });

  final VoidCallback? onRegistrarCorrida;
  final VoidCallback? onRegistrarTreino;
  final VoidCallback? onRegistrarCheckIn;
  final void Function(SessaoCorrida)? onAbrirCorrida;
  final void Function(RegistroTreino)? onRepetirTreino;
  final void Function(RegistroTreino)? onSalvarTreinoComoFicha;

  @override
  State<PainelPage> createState() => _PainelPageState();
}

class _PainelPageState extends State<PainelPage> {
  _PeriodoPainel _periodo = _PeriodoPainel.trintaDias;
  _FiltroAtividade _filtroAtividade = _FiltroAtividade.todos;

  List<SessaoCorrida> _corridas = [];
  List<RegistroTreino> _treinos = [];
  List<RegistroBemEstar> _checkIns = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    MoveriaStore.revision.addListener(_aoMudarDados);
    _carregar();
  }

  @override
  void dispose() {
    MoveriaStore.revision.removeListener(_aoMudarDados);
    super.dispose();
  }

  void _aoMudarDados() => _carregar();

  Future<void> _carregar() async {
    try {
      final dados = await Future.wait([
        MoveriaStore.instance.listarCorridas(),
        MoveriaStore.instance.listarTreinos(),
        MoveriaStore.instance.listarCheckIns(),
      ]);
      if (!mounted) return;
      setState(() {
        _corridas = dados[0] as List<SessaoCorrida>;
        _treinos = dados[1] as List<RegistroTreino>;
        _checkIns = dados[2] as List<RegistroBemEstar>;
        _carregando = false;
      });
    } catch (_) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  DateTime? get _dataCorte {
    final dias = _periodo.dias;
    if (dias == null) return null;
    final agora = DateTime.now();
    return DateTime(
      agora.year,
      agora.month,
      agora.day,
    ).subtract(Duration(days: dias - 1));
  }

  List<SessaoCorrida> get _corridasFiltradas {
    final corte = _dataCorte;
    if (corte == null) return _corridas;
    return _corridas.where((c) => !c.dataHora.isBefore(corte)).toList();
  }

  List<RegistroTreino> get _treinosFiltrados {
    final corte = _dataCorte;
    if (corte == null) return _treinos;
    return _treinos.where((t) => !t.dataHora.isBefore(corte)).toList();
  }

  List<RegistroBemEstar> get _checkInsFiltrados {
    final corte = _dataCorte;
    if (corte == null) return _checkIns;
    return _checkIns.where((c) => !c.data.isBefore(corte)).toList();
  }

  /// Calcula a variação % de tempo ativo comparando o período atual com o anterior equivalente
  double? _calcularEvolucaoPeriodo(int minutosAtual) {
    final dias = _periodo.dias;
    final corteAtual = _dataCorte;
    if (dias == null || corteAtual == null) return null;

    final corteAnterior = corteAtual.subtract(Duration(days: dias));

    final minCorridasAnt = _corridas
        .where(
          (c) =>
              !c.dataHora.isBefore(corteAnterior) &&
              c.dataHora.isBefore(corteAtual),
        )
        .fold<int>(0, (s, c) => s + c.tempoTotal.inMinutes);

    final minTreinosAnt = _treinos
        .where(
          (t) =>
              !t.dataHora.isBefore(corteAnterior) &&
              t.dataHora.isBefore(corteAtual),
        )
        .fold<int>(0, (s, t) => s + t.duracaoMinutos);

    final minutosAnterior = minCorridasAnt + minTreinosAnt;
    if (minutosAnterior <= 0) return null;

    return ((minutosAtual - minutosAnterior) / minutosAnterior) * 100;
  }

  /// Consolida o ResumoPainel aproveitando o modelo oficial
  ResumoPainel _gerarResumoPainel({
    required List<SessaoCorrida> corridas,
    required List<RegistroTreino> treinos,
    required List<RegistroBemEstar> checkIns,
    required int minutosTotal,
    required double volumeKg,
    required int tempoMedio,
    required int streak,
    required Set<int> diasSemanaAtivos,
    required double? evolucaoPercent,
  }) {
    final km = corridas.fold<double>(0, (s, c) => s + c.distanciaTotalKm);
    final calorias = corridas.fold<double>(
      0,
      (s, c) => s + c.caloriasEstimadas,
    );
    final recordes = ResumoTreinamentos.calcularRecordesAutomaticos(_treinos);

    final pendentes = treinos
        .where(
          (t) =>
              t.status == StatusTreino.agendado ||
              t.status == StatusTreino.aguardandoConclusao,
        )
        .length;

    return ResumoPainel(
      treinosNoMes: corridas.length + treinos.length,
      horasAtividade: minutosTotal / 60.0,
      caloriasGastas: calorias,
      distanciaKm: km,
      treinosConcluidosSemana: diasSemanaAtivos.length,
      treinosPendentes: pendentes,
      taxaFrequenciaPercent: (diasSemanaAtivos.length / 7.0) * 100,
      sequenciaDias: streak,
      cumprimentoMetasPercent: ((diasSemanaAtivos.length / 5.0) * 100).clamp(
        0,
        100,
      ),
      evolucaoDesempenhoPercent: evolucaoPercent ?? 0.0,
      recordesPessoais: recordes.length,
      tempoMedioMinutos: tempoMedio,
      volumeTotalKg: volumeKg,
      diasDescanso: (7 - diasSemanaAtivos.length).clamp(0, 7),
      proximoObjetivo: _gerarInsightCruzado(
        corridas: corridas,
        treinos: treinos,
        checkIns: checkIns,
        streak: streak,
      ),
    );
  }

  /// Inteligência cruzada entre Treinos, Corridas e Bem-estar
  String _gerarInsightCruzado({
    required List<SessaoCorrida> corridas,
    required List<RegistroTreino> treinos,
    required List<RegistroBemEstar> checkIns,
    required int streak,
  }) {
    if (checkIns.length >= 2) {
      final ordenados = [...checkIns]..sort((a, b) => b.data.compareTo(a.data));
      final sonoRecenteBaixo =
          ordenados[0].qualidadeSono < 3 && ordenados[1].qualidadeSono < 3;
      final cargaAlta = treinos.length >= 3 || corridas.length >= 3;

      if (sonoRecenteBaixo && cargaAlta) {
        return 'Sono abaixo de 3/5 nos últimos check-ins com alto volume de treino. Priorize recuperação hoje.';
      }
    }

    if (streak >= 5) {
      return 'Sequência de $streak dias ativos! Considere uma sessão regenerativa ou mobilidade para manter a consistência.';
    }

    if (treinos.isNotEmpty && corridas.isEmpty) {
      return 'Bom volume de força no período. Adicionar 1 corrida leve pode acelerar sua recuperação cardiovascular.';
    }

    if (corridas.isNotEmpty && treinos.isEmpty) {
      return 'Ótima constância na corrida! Incluir treinos de força ajuda a proteger articulações e melhorar o pace.';
    }

    return 'Equilíbrio sólido entre treino, corrida e recuperação. Continue registrando para acompanhar sua evolução.';
  }

  int _calcularSequenciaDias() {
    final diasAtivos = <String>{};
    for (final c in _corridas) {
      diasAtivos.add(
        '${c.dataHora.year}-${c.dataHora.month}-${c.dataHora.day}',
      );
    }
    for (final t in _treinos) {
      diasAtivos.add(
        '${t.dataHora.year}-${t.dataHora.month}-${t.dataHora.day}',
      );
    }
    if (diasAtivos.isEmpty) return 0;

    final hoje = DateTime.now();
    var cursor = DateTime(hoje.year, hoje.month, hoje.day);
    var streak = 0;

    String chave(DateTime d) => '${d.year}-${d.month}-${d.day}';
    if (!diasAtivos.contains(chave(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (diasAtivos.contains(chave(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Set<int> _diasAtivosUltimaSemana() {
    final agora = DateTime.now();
    final inicioSemana = DateTime(
      agora.year,
      agora.month,
      agora.day,
    ).subtract(Duration(days: agora.weekday - 1));
    final dias = <int>{};

    for (final c in _corridas) {
      if (!c.dataHora.isBefore(inicioSemana)) dias.add(c.dataHora.weekday);
    }
    for (final t in _treinos) {
      if (!t.dataHora.isBefore(inicioSemana)) dias.add(t.dataHora.weekday);
    }
    return dias;
  }

  List<PontoGrafico> _pontosDistanciaPorDia(List<SessaoCorrida> lista) {
    final mapa = <String, double>{};
    for (final c in lista.take(7).toList().reversed) {
      final rotulo =
          '${c.dataHora.day.toString().padLeft(2, '0')}/${c.dataHora.month.toString().padLeft(2, '0')}';
      mapa[rotulo] = (mapa[rotulo] ?? 0) + c.distanciaTotalKm;
    }
    return mapa.entries
        .map((e) => PontoGrafico(rotulo: e.key, valor: e.value))
        .toList();
  }

  List<PontoGrafico> _pontosTempoPorDia(
    List<SessaoCorrida> corridas,
    List<RegistroTreino> treinos,
  ) {
    final mapa = <String, double>{};
    for (final c in corridas) {
      final rotulo =
          '${c.dataHora.day.toString().padLeft(2, '0')}/${c.dataHora.month.toString().padLeft(2, '0')}';
      mapa[rotulo] = (mapa[rotulo] ?? 0) + c.tempoTotal.inMinutes.toDouble();
    }
    for (final t in treinos) {
      final rotulo =
          '${t.dataHora.day.toString().padLeft(2, '0')}/${t.dataHora.month.toString().padLeft(2, '0')}';
      mapa[rotulo] = (mapa[rotulo] ?? 0) + t.duracaoMinutos.toDouble();
    }
    final entradas = mapa.entries.toList();
    final recentes = entradas.length > 7
        ? entradas.sublist(entradas.length - 7)
        : entradas;
    return recentes
        .map((e) => PontoGrafico(rotulo: e.key, valor: e.value))
        .toList();
  }

  List<PontoGrafico> _pontosVolumeTreino(List<RegistroTreino> treinos) {
    return treinos
        .take(7)
        .toList()
        .reversed
        .map(
          (t) => PontoGrafico(
            rotulo:
                '${t.dataHora.day.toString().padLeft(2, '0')}/${t.dataHora.month.toString().padLeft(2, '0')}',
            valor: t.volumeKg,
          ),
        )
        .toList();
  }

  List<_ItemAtividade> _ultimasAtividades() {
    final itens = <_ItemAtividade>[];

    if (_filtroAtividade == _FiltroAtividade.todos ||
        _filtroAtividade == _FiltroAtividade.corridas) {
      for (final c in _corridas) {
        itens.add(
          _ItemAtividade(
            titulo: c.tipo.rotulo,
            subtitulo:
                '${c.distanciaTotalKm.toStringAsFixed(2)} km · ${_fmtMinutos(c.tempoTotal.inMinutes)}',
            data: c.dataHora,
            icone: FLucideIcons.footprints,
            cor: _corLima,
            onTap: widget.onAbrirCorrida != null
                ? () => widget.onAbrirCorrida!(c)
                : null,
          ),
        );
      }
    }

    if (_filtroAtividade == _FiltroAtividade.todos ||
        _filtroAtividade == _FiltroAtividade.treinos) {
      for (final t in _treinos) {
        itens.add(
          _ItemAtividade(
            titulo: t.nome,
            subtitulo:
                '${t.grupoMuscular} · ${t.duracaoMinutos} min · ${t.volumeKg.round()} kg',
            data: t.dataHora,
            icone: FLucideIcons.dumbbell,
            cor: Colors.lightBlueAccent,
            onTap: () {
              mostrarDetalheTreino(
                context,
                treino: t,
                historico: _treinos,
                onRepetirTreino: widget.onRepetirTreino != null
                    ? () => widget.onRepetirTreino!(t)
                    : null,
                onSalvarComoFicha: widget.onSalvarTreinoComoFicha != null
                    ? () => widget.onSalvarTreinoComoFicha!(t)
                    : null,
              );
            },
          ),
        );
      }
    }

    if (_filtroAtividade == _FiltroAtividade.todos ||
        _filtroAtividade == _FiltroAtividade.bemEstar) {
      for (final ci in _checkIns) {
        itens.add(
          _ItemAtividade(
            titulo: 'Check-in de bem-estar',
            subtitulo:
                'Sono ${ci.qualidadeSono}/5 · Disposição ${ci.disposicaoFisica}/5',
            data: ci.data,
            icone: FLucideIcons.heart,
            cor: Colors.pinkAccent,
          ),
        );
      }
    }

    itens.sort((a, b) => b.data.compareTo(a.data));
    return itens.take(8).toList();
  }

  String _fmtMinutos(int min) {
    final h = min ~/ 60;
    final m = min % 60;
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
    return '$m min';
  }

  String _fmtDataCurta(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final corridas = _corridasFiltradas;
    final treinos = _treinosFiltrados;
    final checkIns = _checkInsFiltrados;

    final minutosCorrida = corridas.fold<int>(
      0,
      (s, c) => s + c.tempoTotal.inMinutes,
    );
    final minutosTreino = treinos.fold<int>(0, (s, t) => s + t.duracaoMinutos);
    final minutosTotal = minutosCorrida + minutosTreino;
    final volumeKg = treinos.fold<double>(0, (s, t) => s + t.volumeKg);
    final totalSessoes = corridas.length + treinos.length;
    final tempoMedio = totalSessoes > 0
        ? (minutosTotal / totalSessoes).round()
        : 0;

    final streak = _calcularSequenciaDias();
    final diasSemanaAtivos = _diasAtivosUltimaSemana();
    final evolucaoPercent = _calcularEvolucaoPeriodo(minutosTotal);

    final resumo = _gerarResumoPainel(
      corridas: corridas,
      treinos: treinos,
      checkIns: checkIns,
      minutosTotal: minutosTotal,
      volumeKg: volumeKg,
      tempoMedio: tempoMedio,
      streak: streak,
      diasSemanaAtivos: diasSemanaAtivos,
      evolucaoPercent: evolucaoPercent,
    );

    final recentes = _ultimasAtividades();
    final semDadosGeral =
        _corridas.isEmpty && _treinos.isEmpty && _checkIns.isEmpty;

    return FScaffold(
      childPad: false,
      child: RefreshIndicator(
        color: _corLima,
        backgroundColor: _corCard,
        onRefresh: _carregar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            // Cabeçalho
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Painel Moveria',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.9,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Seu movimento, em perspectiva.',
                        style: TextStyle(fontSize: 13, color: _corTextoSuave),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _corCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _corBorda),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        FLucideIcons.flame,
                        size: 16,
                        color: Colors.orangeAccent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${resumo.sequenciaDias} d',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Seletor de período
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _corCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _corBorda),
              ),
              child: Row(
                children: _PeriodoPainel.values.map((p) {
                  final ativo = _periodo == p;
                  return Expanded(
                    child: FButton(
                      variant: ativo ? .primary : .ghost,
                      size: .sm,
                      onPress: () => setState(() => _periodo = p),
                      child: Text(p.rotulo),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            if (_carregando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: Center(
                  child: CircularProgressIndicator(color: _corLima),
                ),
              )
            else if (semDadosGeral)
              _EstadoVazioProfissional(
                onRegistrarCorrida: widget.onRegistrarCorrida,
                onRegistrarTreino: widget.onRegistrarTreino,
                onRegistrarCheckIn: widget.onRegistrarCheckIn,
              )
            else ...[
              // Hero Card de Resumo com Comparativo de Período
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1B2A27), Color(0xFF151E28)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _corLima.withValues(alpha: 0.24)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'TEMPO ATIVO (${_periodo.rotulo})',
                          style: const TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.9,
                            fontWeight: FontWeight.w800,
                            color: _corLima,
                          ),
                        ),
                        if (evolucaoPercent != null &&
                            evolucaoPercent.abs() >= 1)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (evolucaoPercent >= 0
                                          ? _corLima
                                          : Colors.orangeAccent)
                                      .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${evolucaoPercent >= 0 ? '+' : ''}${evolucaoPercent.round()}% vs. ${_periodo.rotulo} ant.',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: evolucaoPercent >= 0
                                    ? _corLima
                                    : Colors.orangeAccent,
                              ),
                            ),
                          )
                        else
                          const Icon(FLucideIcons.zap, color: _corLima, size: 20),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _fmtMinutos(minutosTotal),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: _corBorda),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _MiniHeroStat('SESSÕES', '${resumo.treinosNoMes}'),
                        _MiniHeroStat('RECORDES', '${resumo.recordesPessoais} PR'),
                        _MiniHeroStat('TREINOS', '${treinos.length}'),
                        _MiniHeroStat(
                          'CALORIAS',
                          '${(resumo.caloriasGastas ?? 0).round()} kcal',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card de Insight Cruzado (Treino + Corrida + Recuperação)
              _CardInsightCruzado(mensagem: resumo.proximoObjetivo),
              const SizedBox(height: 14),

              // Consistência Semanal
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _corCard,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _corBorda),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'CONSISTÊNCIA DA SEMANA',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                            color: _corTextoSuave,
                          ),
                        ),
                        Text(
                          '${diasSemanaAtivos.length} / 7 dias',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _corLima,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 1; i <= 7; i++)
                          _BolhaDiaSemana(
                            letra: const [
                              'S',
                              'T',
                              'Q',
                              'Q',
                              'S',
                              'S',
                              'D',
                            ][i - 1],
                            ativo: diasSemanaAtivos.contains(i),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Grid de KPIs clicáveis
              const Text(
                'INDICADORES (TOQUE PARA DETALHAR)',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.9,
                  fontWeight: FontWeight.w700,
                  color: _corTextoSuave,
                ),
              ),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.45,
                children: [
                  _CardKpiClicavel(
                    titulo: 'Distância',
                    valor: '${resumo.distanciaKm.toStringAsFixed(1)} km',
                    subtitulo: '${corridas.length} corrida(s)',
                    icone: FLucideIcons.footprints,
                    cor: _corLima,
                    onTap: () {
                      mostrarDetalheIndicador(
                        context,
                        corDestaque: _corLima,
                        detalhe: DetalheIndicador(
                          titulo: 'Distância percorrida',
                          subtitulo: 'Evolução recente das suas corridas',
                          valorPrincipal: resumo.distanciaKm.toStringAsFixed(2),
                          unidade: 'km',
                          pontos: _pontosDistanciaPorDia(corridas),
                        ),
                      );
                    },
                  ),
                  _CardKpiClicavel(
                    titulo: 'Tempo médio',
                    valor: '${resumo.tempoMedioMinutos} min',
                    subtitulo: 'por sessão',
                    icone: FLucideIcons.timer,
                    cor: Colors.orangeAccent,
                    onTap: () {
                      mostrarDetalheIndicador(
                        context,
                        corDestaque: Colors.orangeAccent,
                        detalhe: DetalheIndicador(
                          titulo: 'Tempo de atividade',
                          subtitulo: 'Minutos somados por dia',
                          valorPrincipal: '$minutosTotal',
                          unidade: 'min',
                          pontos: _pontosTempoPorDia(corridas, treinos),
                        ),
                      );
                    },
                  ),
                  _CardKpiClicavel(
                    titulo: 'Volume total',
                    valor: '${resumo.volumeTotalKg.round()} kg',
                    subtitulo: '${treinos.length} treino(s)',
                    icone: FLucideIcons.dumbbell,
                    cor: Colors.lightBlueAccent,
                    onTap: () {
                      mostrarDetalheIndicador(
                        context,
                        corDestaque: Colors.lightBlueAccent,
                        detalhe: DetalheIndicador(
                          titulo: 'Volume de musculação',
                          subtitulo: 'Carga total movida nos últimos treinos',
                          valorPrincipal: resumo.volumeTotalKg.round().toString(),
                          unidade: 'kg',
                          pontos: _pontosVolumeTreino(treinos),
                        ),
                      );
                    },
                  ),
                  _CardKpiClicavel(
                    titulo: 'Bem-estar',
                    valor: '${checkIns.length}',
                    subtitulo: 'check-in(s) no período',
                    icone: FLucideIcons.heart,
                    cor: Colors.pinkAccent,
                    onTap: () {
                      mostrarDetalheIndicador(
                        context,
                        corDestaque: Colors.pinkAccent,
                        detalhe: DetalheIndicador(
                          titulo: 'Check-ins de bem-estar',
                          subtitulo: 'Qualidade do sono nos últimos registros',
                          valorPrincipal: '${checkIns.length}',
                          unidade: 'pts',
                          pontos: checkIns
                              .take(7)
                              .toList()
                              .reversed
                              .map(
                                (c) => PontoGrafico(
                                  rotulo: _fmtDataCurta(c.data),
                                  valor: c.qualidadeSono.toDouble(),
                                ),
                              )
                              .toList(),
                          metaReferencia: 5,
                          exibirTotal: false,
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Cabeçalho + Pílulas de filtro da Atividade Recente
              const Text(
                'ATIVIDADE RECENTE',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.9,
                  fontWeight: FontWeight.w700,
                  color: _corTextoSuave,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _FiltroAtividade.values.map((filtro) {
                    final ativo = _filtroAtividade == filtro;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _filtroAtividade = filtro),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: ativo ? _corLima : _corCard,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: ativo ? _corLima : _corBorda,
                            ),
                          ),
                          child: Text(
                            filtro.rotulo,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: ativo ? _corFundo : _corTextoSuave,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              if (recentes.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _corCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _corBorda),
                  ),
                  child: const Text(
                    'Nenhuma atividade encontrada neste filtro.',
                    style: TextStyle(color: _corTextoSuave, fontSize: 13),
                  ),
                )
              else
                for (final item in recentes)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: _corCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _corBorda),
                    ),
                    child: MoveriaActionTile(
                      onPress: item.onTap,
                      title: Text(
                        item.titulo,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        item.subtitulo,
                        style: const TextStyle(
                          color: _corTextoSuave,
                          fontSize: 12,
                        ),
                      ),
                      leading: CircleAvatar(
                        backgroundColor: item.cor.withValues(alpha: 0.14),
                        child: Icon(item.icone, color: item.cor, size: 18),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _fmtDataCurta(item.data),
                            style: const TextStyle(
                              color: _corTextoSuave,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (item.onTap != null) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              FLucideIcons.chevronRight,
                              size: 14,
                              color: _corTextoSuave,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CardInsightCruzado extends StatelessWidget {
  const _CardInsightCruzado({required this.mensagem});
  final String mensagem;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF12232B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _corLima.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(FLucideIcons.sparkles, size: 16, color: _corLima),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'INSIGHT MOVERIA',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: _corLima,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  mensagem,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: Colors.white,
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

class _MiniHeroStat extends StatelessWidget {
  const _MiniHeroStat(this.rotulo, this.valor);
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rotulo,
          style: const TextStyle(
            fontSize: 9,
            letterSpacing: 0.5,
            fontWeight: FontWeight.w700,
            color: _corTextoSuave,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          valor,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _BolhaDiaSemana extends StatelessWidget {
  const _BolhaDiaSemana({required this.letra, required this.ativo});
  final String letra;
  final bool ativo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ativo ? _corLima : _corFundo,
        shape: BoxShape.circle,
        border: Border.all(color: ativo ? _corLima : _corBorda),
      ),
      child: Text(
        letra,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: ativo ? _corFundo : _corTextoSuave,
        ),
      ),
    );
  }
}

class _CardKpiClicavel extends StatelessWidget {
  const _CardKpiClicavel({
    required this.titulo,
    required this.valor,
    required this.subtitulo,
    required this.icone,
    required this.cor,
    required this.onTap,
  });

  final String titulo;
  final String valor;
  final String subtitulo;
  final IconData icone;
  final Color cor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FCard(
      child: FTappable(
        onPress: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icone, size: 18, color: cor),
                  const Icon(
                    FLucideIcons.chevronRight,
                    size: 16,
                    color: _corTextoSuave,
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      valor,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Text(
                    '$titulo · $subtitulo',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: _corTextoSuave),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemAtividade {
  const _ItemAtividade({
    required this.titulo,
    required this.subtitulo,
    required this.data,
    required this.icone,
    required this.cor,
    this.onTap,
  });

  final String titulo;
  final String subtitulo;
  final DateTime data;
  final IconData icone;
  final Color cor;
  final VoidCallback? onTap;
}

class _EstadoVazioProfissional extends StatelessWidget {
  const _EstadoVazioProfissional({
    this.onRegistrarCorrida,
    this.onRegistrarTreino,
    this.onRegistrarCheckIn,
  });

  final VoidCallback? onRegistrarCorrida;
  final VoidCallback? onRegistrarTreino;
  final VoidCallback? onRegistrarCheckIn;

  @override
  Widget build(BuildContext context) {
    final temAtalhos =
        onRegistrarCorrida != null ||
        onRegistrarTreino != null ||
        onRegistrarCheckIn != null;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _corBorda),
      ),
      child: Column(
        children: [
          const Icon(FLucideIcons.chartNoAxesCombined, size: 46, color: _corLima),
          const SizedBox(height: 14),
          const Text(
            'Seu painel está pronto',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Assim que você registrar uma corrida, treino ou check-in de bem-estar, seus gráficos e indicadores aparecerão aqui.',
            style: TextStyle(fontSize: 13, color: _corTextoSuave),
            textAlign: TextAlign.center,
          ),
          if (temAtalhos) ...[
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (onRegistrarTreino != null)
                  FButton(
                    size: .sm,
                    onPress: onRegistrarTreino,
                    child: const Text('+ Treino'),
                  ),
                if (onRegistrarCorrida != null)
                  FButton(
                    variant: .secondary,
                    size: .sm,
                    onPress: onRegistrarCorrida,
                    child: const Text('+ Corrida'),
                  ),
                if (onRegistrarCheckIn != null)
                  FButton(
                    variant: .outline,
                    size: .sm,
                    onPress: onRegistrarCheckIn,
                    child: const Text('+ Check-in'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
