import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:forui/forui.dart';

import 'ficha_treino_modelos.dart';
import 'treinos_modelos.dart';

class _TemaDetalhe {
  static const Color bgSheet = Color(0xFF151E28);
  static const Color bgInterno = Color(0xFF0C1219);
  static const Color bgInsight = Color(0xFF12232B);
  static const Color borda = Color(0xFF2B3946);
  static const Color textoSuave = Color(0xFFA0ADB9);
  static const Color lima = Color(0xFF70D8CB);
  static const Color ouroPR = Color(0xFFFFC857);
  static const Color alerta = Color(0xFFFF7B72);
}

Future<void> mostrarDetalheTreino(
  BuildContext context, {
  required RegistroTreino treino,
  List<RegistroTreino> historico = const [],
  List<RecordePessoal>? recordesAtuais,
  String? notasSessao,
  VoidCallback? onRepetirTreino,
  VoidCallback? onSalvarComoFicha,
  VoidCallback? onEditarTreino,
  VoidCallback? onExcluirTreino,
  Future<void> Function(Uint8List imagemPng)? onCompartilharImagem,
  Future<String> Function(RegistroTreino)? onGerarAnaliseAvancadaIA,
}) {
  return showFSheet<void>(
    context: context,
    side: FLayout.btt,
    mainAxisMaxRatio: null,
    useSafeArea: true,
    builder: (_) => _DetalheTreinoSheet(
      treino: treino,
      historico: historico,
      recordesAtuais: recordesAtuais,
      notasSessao: notasSessao,
      onRepetirTreino: onRepetirTreino,
      onSalvarComoFicha: onSalvarComoFicha,
      onEditarTreino: onEditarTreino,
      onExcluirTreino: onExcluirTreino,
      onCompartilharImagem: onCompartilharImagem,
      onGerarAnaliseAvancadaIA: onGerarAnaliseAvancadaIA,
    ),
  );
}

// ============================================================================
// CAMADA INTELIGENTE DE ANÁLISE & MÉTRICAS (100% DETERMINÍSTICA + GANCHO LLM)
// ============================================================================

class _AnaliseExercicio {
  const _AnaliseExercicio({
    required this.umRmEstimado,
    required this.temPR,
    required this.indiceSeriePR,
    this.sugestaoProximaSessao,
    this.alertaFadiga,
  });

  final double umRmEstimado;
  final bool temPR;
  final int? indiceSeriePR;
  final String? sugestaoProximaSessao;
  final String? alertaFadiga;
}

class _ResultadoAnaliseTreino {
  const _ResultadoAnaliseTreino({
    required this.nivelEsforco,
    required this.resumo,
    required this.destaque,
    required this.deltaVolumeKg,
    required this.totalPRsNaSessao,
    required this.analisesPorExercicio,
  });

  final String nivelEsforco;
  final String resumo;
  final String destaque;
  final double? deltaVolumeKg;
  final int totalPRsNaSessao;
  final Map<int, _AnaliseExercicio> analisesPorExercicio;
}

class _AnalisadorTreinoIA {
  static _ResultadoAnaliseTreino analisar({
    required RegistroTreino treino,
    required List<RegistroTreino> historico,
    List<RecordePessoal>? recordesAtuais,
  }) {
    // 1. Delta de volume comparado à última sessão concluída semelhante
    double? deltaVolume;
    final anteriores = historico
        .where(
          (t) =>
              t.id != treino.id &&
              t.status == StatusTreino.concluido &&
              t.dataHora.isBefore(treino.dataHora) &&
              (t.nome.toLowerCase() == treino.nome.toLowerCase() ||
                  t.grupoMuscular.toLowerCase() ==
                      treino.grupoMuscular.toLowerCase()),
        )
        .toList()
      ..sort((a, b) => b.dataHora.compareTo(a.dataHora));

    if (anteriores.isNotEmpty) {
      deltaVolume = treino.volumeKg - anteriores.first.volumeKg;
    }

    // 2. Mapa de Recordes Pessoais para detecção de PR
    final listaRecordes = recordesAtuais ??
        ResumoTreinamentos.calcularRecordesAutomaticos(historico);
    final mapaRecordes = {
      for (final r in listaRecordes) r.exercicio.toLowerCase(): r,
    };

    // 3. Análise individual por exercício (1RM, PR, Fadiga e Progressão)
    final analisesEx = <int, _AnaliseExercicio>{};
    int totalPRs = 0;
    int totalSeries = 0;
    int seriesFalhaOuRpeAlto = 0;

    for (var idx = 0; idx < treino.exercicios.length; idx++) {
      final ex = treino.exercicios[idx];
      final recordeEx = mapaRecordes[ex.nome.toLowerCase()];

      double melhor1RM = 0;
      bool bateuPR = false;
      int? indiceSeriePR;
      double maiorCargaHoje = 0;
      int repsNaMaiorCarga = 0;

      for (var i = 0; i < ex.series.length; i++) {
        final s = ex.series[i];
        totalSeries++;

        if (s.tipo == TipoSerie.falha || (s.rpe != null && s.rpe! >= 9)) {
          seriesFalhaOuRpeAlto++;
        }

        // Cálculo de 1RM via Epley (ignora aquecimento)
        if (s.tipo != TipoSerie.aquecimento &&
            s.cargaKg > 0 &&
            s.repeticoes > 0) {
          final umRm = s.repeticoes == 1
              ? s.cargaKg
              : s.cargaKg * (1 + (s.repeticoes / 30.0));
          if (umRm > melhor1RM) melhor1RM = umRm;

          if (s.cargaKg > maiorCargaHoje) {
            maiorCargaHoje = s.cargaKg;
            repsNaMaiorCarga = s.repeticoes;
          }
        }

        // Verifica Recorde Pessoal (PR)
        if (s.cargaKg > 0) {
          final ehPR = recordeEx == null
              ? historico.isNotEmpty
              : (s.cargaKg > recordeEx.cargaKg ||
                  (s.cargaKg == recordeEx.cargaKg &&
                      s.repeticoes >= recordeEx.repeticoes &&
                      _mesmoDia(treino.dataHora, recordeEx.data)));

          if (ehPR) {
            bateuPR = true;
            indiceSeriePR = i;
          }
        }
      }

      if (bateuPR) totalPRs++;

      // Detector de Fadiga Intra-Treino (queda >= 35% nas reps com mesma carga)
      String? alertaFadiga;
      final seriesTrabalho = ex.series
          .where((s) => s.tipo != TipoSerie.aquecimento && s.cargaKg > 0)
          .toList();
      if (seriesTrabalho.length >= 2) {
        final primeira = seriesTrabalho.first;
        final ultima = seriesTrabalho.last;
        if (primeira.cargaKg == ultima.cargaKg && primeira.repeticoes >= 6) {
          final queda =
              (primeira.repeticoes - ultima.repeticoes) / primeira.repeticoes;
          if (queda >= 0.35) {
            alertaFadiga =
                'Queda de ${(queda * 100).round()}% nas reps com ${primeira.cargaKg.round()} kg — avalie aumentar o descanso.';
          }
        }
      }

      // Sugestão de Progressão baseada em RIR/RPE e repetições
      String? sugestaoProxima;
      if (maiorCargaHoje > 0 && seriesTrabalho.isNotEmpty) {
        final ultimaSerie = seriesTrabalho.last;
        final sobrouReserva =
            (ultimaSerie.rir != null && ultimaSerie.rir! >= 2) ||
            (ultimaSerie.rpe != null && ultimaSerie.rpe! <= 8);

        if (sobrouReserva || repsNaMaiorCarga >= 12) {
          final incremento = maiorCargaHoje >= 40 ? 2.5 : 1.0;
          final proximaCarga = maiorCargaHoje + incremento;
          final cargaStr = proximaCarga == proximaCarga.roundToDouble()
              ? proximaCarga.round().toString()
              : proximaCarga.toStringAsFixed(1);
          sugestaoProxima = 'Próxima meta: tentar $cargaStr kg na 1ª série';
        } else if (repsNaMaiorCarga >= 8) {
          sugestaoProxima =
              'Próxima meta: consolidar ${repsNaMaiorCarga + 1} reps com ${_fmtKg(maiorCargaHoje)} kg';
        }
      }

      analisesEx[idx] = _AnaliseExercicio(
        umRmEstimado: melhor1RM,
        temPR: bateuPR,
        indiceSeriePR: indiceSeriePR,
        sugestaoProximaSessao: sugestaoProxima,
        alertaFadiga: alertaFadiga,
      );
    }

    if (treino.exercicios.isEmpty || totalSeries == 0) {
      return _ResultadoAnaliseTreino(
        nivelEsforco: 'Sem Detalhes',
        resumo: 'Registre séries e cargas para ativar diagnóstico e metas.',
        destaque: 'Sessão concluída sem séries detalhadas.',
        deltaVolumeKg: deltaVolume,
        totalPRsNaSessao: 0,
        analisesPorExercicio: const {},
      );
    }

    final densidadeKgMin = treino.duracaoMinutos > 0
        ? treino.volumeKg / treino.duracaoMinutos
        : 0.0;

    String nivelEsforco;
    String resumo;

    if (totalPRs > 0) {
      nivelEsforco = 'Evolução & Recorde';
      resumo =
          'Você bateu $totalPRs ${totalPRs == 1 ? 'recorde pessoal' : 'recordes pessoais'} nesta sessão! '
          'Mantenha o foco na recuperação para consolidar o ganho de força.';
    } else if (treino.intensidade >= 8.5 ||
        seriesFalhaOuRpeAlto >= (totalSeries * 0.4)) {
      nivelEsforco = 'Alta Demanda Neuromuscular';
      resumo =
          'Alta proximidade da falha ($seriesFalhaOuRpeAlto de $totalSeries séries). '
          'Garanta 48h–72h de descanso para ${treino.grupoMuscular.toLowerCase()}.';
    } else if (densidadeKgMin > 180) {
      nivelEsforco = 'Alta Densidade Metabólica';
      resumo =
          'Ritmo intenso de ${densidadeKgMin.round()} kg/min. Excelente estresse metabólico com pausas curtas.';
    } else {
      nivelEsforco = 'Volume Consolidado';
      resumo =
          'Média de ${(treino.volumeKg / totalSeries).round()} kg por série. '
          'Siga as metas sugeridas abaixo para progredir carga na próxima sessão.';
    }

    return _ResultadoAnaliseTreino(
      nivelEsforco: nivelEsforco,
      resumo: resumo,
      destaque:
          '$totalSeries séries · ${densidadeKgMin.round()} kg/min de densidade',
      deltaVolumeKg: deltaVolume,
      totalPRsNaSessao: totalPRs,
      analisesPorExercicio: analisesEx,
    );
  }

  static bool _mesmoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _fmtKg(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
}

// ============================================================================
// WIDGET PRINCIPAL DO BOTTOM SHEET
// ============================================================================

class _DetalheTreinoSheet extends StatefulWidget {
  const _DetalheTreinoSheet({
    required this.treino,
    required this.historico,
    this.recordesAtuais,
    this.notasSessao,
    this.onRepetirTreino,
    this.onSalvarComoFicha,
    this.onEditarTreino,
    this.onExcluirTreino,
    this.onCompartilharImagem,
    this.onGerarAnaliseAvancadaIA,
  });

  final RegistroTreino treino;
  final List<RegistroTreino> historico;
  final List<RecordePessoal>? recordesAtuais;
  final String? notasSessao;
  final VoidCallback? onRepetirTreino;
  final VoidCallback? onSalvarComoFicha;
  final VoidCallback? onEditarTreino;
  final VoidCallback? onExcluirTreino;
  final Future<void> Function(Uint8List imagemPng)? onCompartilharImagem;
  final Future<String> Function(RegistroTreino)? onGerarAnaliseAvancadaIA;

  @override
  State<_DetalheTreinoSheet> createState() => _DetalheTreinoSheetState();
}

class _DetalheTreinoSheetState extends State<_DetalheTreinoSheet> {
  late final _ResultadoAnaliseTreino _analise;
  final GlobalKey _shareCardKey = GlobalKey();

  String? _insightExterno;
  bool _carregandoIA = false;
  bool _exportandoImagem = false;

  @override
  void initState() {
    super.initState();
    _analise = _AnalisadorTreinoIA.analisar(
      treino: widget.treino,
      historico: widget.historico,
      recordesAtuais: widget.recordesAtuais,
    );
  }

  Future<void> _solicitarAnaliseProfunda() async {
    if (widget.onGerarAnaliseAvancadaIA == null || _carregandoIA) return;
    setState(() => _carregandoIA = true);
    try {
      final resposta = await widget.onGerarAnaliseAvancadaIA!(widget.treino);
      if (mounted) {
        setState(() {
          _insightExterno = resposta;
          _carregandoIA = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _insightExterno =
              'Coach IA indisponível no momento. Exibindo diagnóstico local.';
          _carregandoIA = false;
        });
      }
    }
  }

  Future<void> _compartilharCardVisual() async {
    if (widget.onCompartilharImagem == null || _exportandoImagem) return;
    setState(() => _exportandoImagem = true);
    try {
      await Future.delayed(const Duration(milliseconds: 50));
      final boundary = _shareCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 3.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          await widget.onCompartilharImagem!(byteData.buffer.asUint8List());
        }
      }
    } finally {
      if (mounted) setState(() => _exportandoImagem = false);
    }
  }

  void _confirmarExclusao() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _TemaDetalhe.bgSheet,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Excluir registro?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Esta sessão será removida permanentemente do seu histórico.',
          style: TextStyle(color: _TemaDetalhe.textoSuave, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: _TemaDetalhe.textoSuave),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
              widget.onExcluirTreino?.call();
            },
            child: const Text(
              'Excluir',
              style: TextStyle(
                color: _TemaDetalhe.alerta,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alturaMax = MediaQuery.sizeOf(context).height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: alturaMax),
      decoration: const BoxDecoration(
        color: _TemaDetalhe.bgSheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Stack(
          children: [
            // Card oculto renderizado fora da visão apenas para captura PNG limpa
            if (widget.onCompartilharImagem != null)
              Positioned(
                left: -1000,
                top: 0,
                child: RepaintBoundary(
                  key: _shareCardKey,
                  child: _CardCompartilhamentoSocial(
                    treino: widget.treino,
                    totalPRs: _analise.totalPRsNaSessao,
                  ),
                ),
              ),

            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: _TemaDetalhe.borda,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              _CabecalhoTreino(
                                treino: widget.treino,
                                totalPRs: _analise.totalPRsNaSessao,
                                onEditar: widget.onEditarTreino,
                                onExcluir: widget.onExcluirTreino != null
                                    ? _confirmarExclusao
                                    : null,
                                onCompartilhar:
                                    widget.onCompartilharImagem != null
                                        ? _compartilharCardVisual
                                        : null,
                              ),
                              const SizedBox(height: 16),
                              _ResumoMetricas(
                                treino: widget.treino,
                                deltaVolumeKg: _analise.deltaVolumeKg,
                              ),
                              const SizedBox(height: 14),
                              _CardInsightIA(
                                analise: _analise,
                                insightExterno: _insightExterno,
                                carregando: _carregandoIA,
                                habilitarBotaoExterno:
                                    widget.onGerarAnaliseAvancadaIA != null &&
                                    _insightExterno == null,
                                onSolicitarAnaliseProfunda:
                                    _solicitarAnaliseProfunda,
                              ),
                              if (widget.notasSessao != null &&
                                  widget.notasSessao!.trim().isNotEmpty) ...[
                                const SizedBox(height: 12),
                                _CardNotasSessao(nota: widget.notasSessao!),
                              ],
                              const SizedBox(height: 18),
                              const Text(
                                'EXERCÍCIOS REALIZADOS',
                                style: TextStyle(
                                  fontSize: 11,
                                  letterSpacing: 1.0,
                                  fontWeight: FontWeight.w700,
                                  color: _TemaDetalhe.textoSuave,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),
                      ),
                      if (widget.treino.exercicios.isEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          sliver: SliverToBoxAdapter(
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: _TemaDetalhe.bgInterno,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: _TemaDetalhe.borda),
                              ),
                              child: const Text(
                                'Nenhum exercício detalhado registrado nesta sessão.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _TemaDetalhe.textoSuave,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                          sliver: SliverList.builder(
                            itemCount: widget.treino.exercicios.length,
                            itemBuilder: (_, idx) => _CardExercicio(
                              exercicio: widget.treino.exercicios[idx],
                              analise: _analise.analisesPorExercicio[idx],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Barra de ações rápidas fixada no rodapé
                if (widget.onRepetirTreino != null ||
                    widget.onSalvarComoFicha != null)
                  _BarraAcoesRodape(
                    onRepetirTreino: widget.onRepetirTreino,
                    onSalvarComoFicha: widget.onSalvarComoFicha,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SUBCOMPONENTES DA INTERFACE
// ============================================================================

class _CabecalhoTreino extends StatelessWidget {
  const _CabecalhoTreino({
    required this.treino,
    required this.totalPRs,
    this.onEditar,
    this.onExcluir,
    this.onCompartilhar,
  });

  final RegistroTreino treino;
  final int totalPRs;
  final VoidCallback? onEditar;
  final VoidCallback? onExcluir;
  final VoidCallback? onCompartilhar;

  String _formatarData(DateTime d) {
    final dia = d.day.toString().padLeft(2, '0');
    final mes = d.month.toString().padLeft(2, '0');
    return '$dia/$mes/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final temMenu = onEditar != null || onExcluir != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      treino.nome,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (totalPRs > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _TemaDetalhe.ouroPR.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _TemaDetalhe.ouroPR.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.emoji_events_rounded,
                            size: 12,
                            color: _TemaDetalhe.ouroPR,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$totalPRs PR',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: _TemaDetalhe.ouroPR,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${treino.grupoMuscular} · ${_formatarData(treino.dataHora)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: _TemaDetalhe.textoSuave,
                ),
              ),
            ],
          ),
        ),
        if (onCompartilhar != null)
          IconButton(
            onPressed: onCompartilhar,
            tooltip: 'Compartilhar resumo',
            icon: const Icon(
              Icons.ios_share_rounded,
              size: 19,
              color: _TemaDetalhe.lima,
            ),
          ),
        if (temMenu)
          PopupMenuButton<String>(
            color: _TemaDetalhe.bgInterno,
            icon: const Icon(
              Icons.more_horiz_rounded,
              color: _TemaDetalhe.textoSuave,
            ),
            onSelected: (valor) {
              if (valor == 'editar') {
                Navigator.pop(context);
                onEditar?.call();
              } else if (valor == 'excluir') {
                onExcluir?.call();
              }
            },
            itemBuilder: (_) => [
              if (onEditar != null)
                const PopupMenuItem(
                  value: 'editar',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 16, color: Colors.white),
                      SizedBox(width: 8),
                      Text(
                        'Editar treino',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              if (onExcluir != null)
                const PopupMenuItem(
                  value: 'excluir',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: _TemaDetalhe.alerta,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Excluir registro',
                        style: TextStyle(
                          color: _TemaDetalhe.alerta,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _ResumoMetricas extends StatelessWidget {
  const _ResumoMetricas({
    required this.treino,
    this.deltaVolumeKg,
  });

  final RegistroTreino treino;
  final double? deltaVolumeKg;

  @override
  Widget build(BuildContext context) {
    String? badgeDelta;
    Color? corDelta;

    if (deltaVolumeKg != null && deltaVolumeKg!.abs() >= 1) {
      final positivo = deltaVolumeKg! > 0;
      final sinal = positivo ? '+' : '';
      badgeDelta = '$sinal${deltaVolumeKg!.round()} kg';
      corDelta = positivo ? _TemaDetalhe.lima : _TemaDetalhe.alerta;
    }

    return Row(
      children: [
        _MiniInfo(
          titulo: 'Duração',
          valor: '${treino.duracaoMinutos} min',
          cor: Colors.purpleAccent,
        ),
        const SizedBox(width: 10),
        _MiniInfo(
          titulo: 'Intensidade',
          valor: treino.intensidade > 0
              ? '${treino.intensidade.toStringAsFixed(1).replaceAll('.', ',')} / 10'
              : '--',
          cor: Colors.orangeAccent,
        ),
        const SizedBox(width: 10),
        _MiniInfo(
          titulo: 'Volume',
          valor: '${treino.volumeKg.round()} kg',
          cor: _TemaDetalhe.lima,
          subtexto: badgeDelta,
          corSubtexto: corDelta,
        ),
      ],
    );
  }
}

class _CardInsightIA extends StatelessWidget {
  const _CardInsightIA({
    required this.analise,
    required this.insightExterno,
    required this.carregando,
    required this.habilitarBotaoExterno,
    required this.onSolicitarAnaliseProfunda,
  });

  final _ResultadoAnaliseTreino analise;
  final String? insightExterno;
  final bool carregando;
  final bool habilitarBotaoExterno;
  final VoidCallback onSolicitarAnaliseProfunda;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _TemaDetalhe.bgInsight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _TemaDetalhe.lima.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome,
                size: 15,
                color: _TemaDetalhe.lima,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'COACH IA · ${analise.nivelEsforco.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: _TemaDetalhe.lima,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            insightExterno ?? analise.resumo,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            analise.destaque,
            style: const TextStyle(
              fontSize: 11,
              color: _TemaDetalhe.textoSuave,
            ),
          ),
          if (habilitarBotaoExterno) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: onSolicitarAnaliseProfunda,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (carregando)
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _TemaDetalhe.lima,
                      ),
                    )
                  else
                    const Icon(
                      Icons.psychology_outlined,
                      size: 15,
                      color: _TemaDetalhe.lima,
                    ),
                  const SizedBox(width: 6),
                  Text(
                    carregando
                        ? 'Gerando análise aprofundada...'
                        : 'Aprofundar análise com IA',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _TemaDetalhe.lima,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CardNotasSessao extends StatelessWidget {
  const _CardNotasSessao({required this.nota});

  final String nota;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _TemaDetalhe.bgInterno,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _TemaDetalhe.borda),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.sticky_note_2_outlined,
            size: 15,
            color: _TemaDetalhe.textoSuave,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              nota,
              style: const TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: _TemaDetalhe.textoSuave,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardExercicio extends StatelessWidget {
  const _CardExercicio({
    required this.exercicio,
    this.analise,
  });

  final ExercicioRealizado exercicio;
  final _AnaliseExercicio? analise;

  String _rotuloTecnica(TecnicaExercicio tecnica) => switch (tecnica) {
    TecnicaExercicio.normal => 'Normal',
    TecnicaExercicio.biset => 'Bi-set',
    TecnicaExercicio.dropSet => 'Drop-set',
    TecnicaExercicio.restPause => 'Rest-pause',
    TecnicaExercicio.piramide => 'Pirâmide',
  };

  @override
  Widget build(BuildContext context) {
    final temPR = analise?.temPR ?? false;
    final umRm = analise?.umRmEstimado ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _TemaDetalhe.bgInterno,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: temPR
              ? _TemaDetalhe.ouroPR.withValues(alpha: 0.55)
              : _TemaDetalhe.borda,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabeçalho do exercício + Badge PR + Volume e 1RM
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            exercicio.nome,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (temPR) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _TemaDetalhe.ouroPR.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'PR',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: _TemaDetalhe.ouroPR,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (exercicio.tecnica != TecnicaExercicio.normal ||
                        umRm > 0) ...[
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (exercicio.tecnica != TecnicaExercicio.normal)
                            'Técnica: ${_rotuloTecnica(exercicio.tecnica)}',
                          if (umRm > 0) '1RM est.: ${umRm.round()} kg',
                        ].join(' · '),
                        style: const TextStyle(
                          fontSize: 11,
                          color: _TemaDetalhe.textoSuave,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                '${exercicio.volumeTotalKg.round()} kg',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: _TemaDetalhe.lima,
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),
          const Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  'Série',
                  style: TextStyle(fontSize: 11, color: _TemaDetalhe.textoSuave),
                ),
              ),
              Expanded(
                child: Text(
                  'Carga',
                  style: TextStyle(fontSize: 11, color: _TemaDetalhe.textoSuave),
                ),
              ),
              Expanded(
                child: Text(
                  'Reps',
                  style: TextStyle(fontSize: 11, color: _TemaDetalhe.textoSuave),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  'Volume',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11, color: _TemaDetalhe.textoSuave),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < exercicio.series.length; i++)
            _LinhaSerie(
              indice: i,
              serie: exercicio.series[i],
              ehSeriePR: analise?.indiceSeriePR == i,
            ),

          // Alertas inteligentes de fadiga ou meta para o próximo treino
          if (analise?.alertaFadiga != null) ...[
            const SizedBox(height: 8),
            _PillOrientacao(
              icone: Icons.battery_alert_rounded,
              texto: analise!.alertaFadiga!,
              cor: _TemaDetalhe.alerta,
            ),
          ],
          if (analise?.sugestaoProximaSessao != null) ...[
            const SizedBox(height: 6),
            _PillOrientacao(
              icone: Icons.trending_up_rounded,
              texto: analise!.sugestaoProximaSessao!,
              cor: _TemaDetalhe.lima,
            ),
          ],
        ],
      ),
    );
  }
}

class _PillOrientacao extends StatelessWidget {
  const _PillOrientacao({
    required this.icone,
    required this.texto,
    required this.cor,
  });

  final IconData icone;
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icone, size: 13, color: cor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: cor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinhaSerie extends StatelessWidget {
  const _LinhaSerie({
    required this.indice,
    required this.serie,
    this.ehSeriePR = false,
  });

  final int indice;
  final SerieRealizada serie;
  final bool ehSeriePR;

  String? _rotuloTipoSerie(TipoSerie? tipo) => switch (tipo) {
    TipoSerie.aquecimento => 'Aquecimento',
    TipoSerie.trabalho => 'Trabalho',
    TipoSerie.falha => 'Falha',
    TipoSerie.dropSet => 'Drop-set',
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final rotuloTipo = _rotuloTipoSerie(serie.tipo);
    final cargaFormatada = serie.cargaKg.toStringAsFixed(
      serie.cargaKg == serie.cargaKg.roundToDouble() ? 0 : 1,
    );

    final detalhesEsforco = <String>[
      if (rotuloTipo != null) rotuloTipo,
      if (serie.rpe != null) 'RPE ${serie.rpe}',
      if (serie.rir != null) 'RIR ${serie.rir}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (detalhesEsforco.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                detalhesEsforco,
                style: const TextStyle(
                  fontSize: 9.5,
                  color: _TemaDetalhe.textoSuave,
                ),
              ),
            ),
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Row(
                  children: [
                    Text(
                      '${indice + 1}ª',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: ehSeriePR
                            ? _TemaDetalhe.ouroPR
                            : _TemaDetalhe.textoSuave,
                      ),
                    ),
                    if (ehSeriePR) ...[
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.emoji_events_rounded,
                        size: 12,
                        color: _TemaDetalhe.ouroPR,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  '$cargaFormatada kg',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ehSeriePR ? _TemaDetalhe.ouroPR : Colors.white,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${serie.repeticoes} reps',
                  style: const TextStyle(fontSize: 13, color: Colors.white),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  '${serie.volumeKg.round()} kg',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    color: _TemaDetalhe.textoSuave,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniInfo extends StatelessWidget {
  const _MiniInfo({
    required this.titulo,
    required this.valor,
    required this.cor,
    this.subtexto,
    this.corSubtexto,
  });

  final String titulo;
  final String valor;
  final Color cor;
  final String? subtexto;
  final Color? corSubtexto;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: _TemaDetalhe.bgInterno,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _TemaDetalhe.borda),
        ),
        child: Column(
          children: [
            Text(
              titulo,
              style: const TextStyle(
                fontSize: 11,
                color: _TemaDetalhe.textoSuave,
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                valor,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: cor,
                ),
              ),
            ),
            if (subtexto != null) ...[
              const SizedBox(height: 2),
              Text(
                subtexto!,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: corSubtexto ?? _TemaDetalhe.textoSuave,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BarraAcoesRodape extends StatelessWidget {
  const _BarraAcoesRodape({
    this.onRepetirTreino,
    this.onSalvarComoFicha,
  });

  final VoidCallback? onRepetirTreino;
  final VoidCallback? onSalvarComoFicha;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: _TemaDetalhe.bgSheet,
        border: Border(top: BorderSide(color: _TemaDetalhe.borda)),
      ),
      child: Row(
        children: [
          if (onSalvarComoFicha != null)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onSalvarComoFicha?.call();
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: _TemaDetalhe.borda),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                label: const Text(
                  'Salvar ficha',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          if (onSalvarComoFicha != null && onRepetirTreino != null)
            const SizedBox(width: 10),
          if (onRepetirTreino != null)
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onRepetirTreino?.call();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _TemaDetalhe.lima,
                  foregroundColor: _TemaDetalhe.bgInterno,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.replay_rounded, size: 18),
                label: const Text(
                  'Repetir este treino',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// TEMPLATE VISUAL PARA EXPORTAÇÃO DE IMAGEM (REDES SOCIAIS)
// ============================================================================

class _CardCompartilhamentoSocial extends StatelessWidget {
  const _CardCompartilhamentoSocial({
    required this.treino,
    required this.totalPRs,
  });

  final RegistroTreino treino;
  final int totalPRs;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF151E28), Color(0xFF0C1219)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _TemaDetalhe.lima.withValues(alpha: 0.4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                treino.grupoMuscular.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: _TemaDetalhe.lima,
                ),
              ),
              if (totalPRs > 0)
                Text(
                  '🏆 $totalPRs PR${totalPRs > 1 ? 's' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _TemaDetalhe.ouroPR,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            treino.nome,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _MetricaSocial(
                label: 'DURAÇÃO',
                valor: '${treino.duracaoMinutos} min',
              ),
              _MetricaSocial(
                label: 'VOLUME',
                valor: '${treino.volumeKg.round()} kg',
              ),
              _MetricaSocial(
                label: 'EXERCÍCIOS',
                valor: '${treino.exercicios.length}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricaSocial extends StatelessWidget {
  const _MetricaSocial({required this.label, required this.valor});

  final String label;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: _TemaDetalhe.textoSuave,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          valor,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}
