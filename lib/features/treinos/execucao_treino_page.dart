import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/moveria_design.dart';

import 'package:forui/forui.dart';

import 'ficha_treino_modelos.dart';
import 'treinos_modelos.dart';

const Color _moveriaFundo = Color(0xFF0C1219);
const Color _moveriaCard = Color(0xFF151E28);
const Color _moveriaCardDestaque = Color(0xFF142724);
const Color _moveriaBorda = Color(0xFF2B3946);
const Color _moveriaTextoSuave = Color(0xFFA0ADB9);
const Color _moveriaLima = Color(0xFF70D8CB);

String _rotuloTipoSerie(TipoSerie tipo) => switch (tipo) {
  TipoSerie.aquecimento => 'Aquecimento',
  TipoSerie.trabalho => 'Trabalho',
  TipoSerie.falha => 'Falha',
  TipoSerie.dropSet => 'Drop-set',
};

String _rotuloTecnica(TecnicaExercicio tecnica) => switch (tecnica) {
  TecnicaExercicio.normal => 'Normal',
  TecnicaExercicio.biset => 'Bi-set',
  TecnicaExercicio.dropSet => 'Drop-set',
  TecnicaExercicio.restPause => 'Rest-pause',
  TecnicaExercicio.piramide => 'Pirâmide',
};

class SerieExecucao {
  SerieExecucao({
    required this.cargaKg,
    required this.repeticoes,
    this.tipo = TipoSerie.trabalho,
    this.concluida = false,
    this.rpe,
    this.rir,
    this.cargaSugeridaKg,
  });

  double cargaKg;
  int repeticoes;
  final TipoSerie tipo;
  bool concluida;
  int? rpe;
  int? rir;
  final double? cargaSugeridaKg;
}

class ExercicioExecucao {
  ExercicioExecucao({
    required this.nome,
    required this.descansoSegundos,
    this.tecnica = TecnicaExercicio.normal,
    required this.series,
  });

  final String nome;
  final int descansoSegundos;
  final TecnicaExercicio tecnica;
  final List<SerieExecucao> series;
}

class ExecucaoTreinoPage extends StatefulWidget {
  const ExecucaoTreinoPage({
    super.key,
    required this.nomeTreino,
    this.grupoMuscular = 'Superior',
    this.exerciciosIniciais,
    this.sugerirReduzirVolume = false,
  });

  final String nomeTreino;
  final String grupoMuscular;
  final List<ExercicioExecucao>? exerciciosIniciais;
  final bool sugerirReduzirVolume;

  @override
  State<ExecucaoTreinoPage> createState() => _ExecucaoTreinoPageState();
}

class _ExecucaoTreinoPageState extends State<ExecucaoTreinoPage> {
  late final List<ExercicioExecucao> _exercicios;

  Timer? _timerSessao;
  Timer? _timerDescanso;

  int _segundosSessao = 0;
  bool _pausado = false;

  int _descansoRestante = 0;
  int _descansoTotal = 0;

  @override
  void initState() {
    super.initState();
    _exercicios = widget.exerciciosIniciais ?? <ExercicioExecucao>[];
    _iniciarCronometroSessao();
  }

  @override
  void dispose() {
    _timerSessao?.cancel();
    _timerDescanso?.cancel();
    super.dispose();
  }

  void _iniciarCronometroSessao() {
    _timerSessao?.cancel();
    _timerSessao = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_pausado && mounted) {
        setState(() => _segundosSessao++);
      }
    });
  }

  void _iniciarDescanso(int segundos) {
    _timerDescanso?.cancel();
    setState(() {
      _descansoTotal = segundos;
      _descansoRestante = segundos;
    });

    _timerDescanso = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_descansoRestante <= 1) {
        timer.cancel();
        setState(() {
          _descansoRestante = 0;
          _descansoTotal = 0;
        });
      } else {
        setState(() => _descansoRestante--);
      }
    });
  }

  void _ajustarDescanso(int delta) {
    setState(() {
      final novo = _descansoRestante + delta;
      if (novo <= 0) {
        _timerDescanso?.cancel();
        _descansoRestante = 0;
        _descansoTotal = 0;
      } else {
        _descansoRestante = novo;
        if (_descansoRestante > _descansoTotal) {
          _descansoTotal = _descansoRestante;
        }
      }
    });
  }

  void _alternarSerie(ExercicioExecucao exercicio, SerieExecucao serie) {
    setState(() {
      serie.concluida = !serie.concluida;
    });
    if (serie.concluida) {
      _iniciarDescanso(exercicio.descansoSegundos);
    }
  }

  double get _volumeTotalKg {
    double total = 0;
    for (final ex in _exercicios) {
      for (final s in ex.series) {
        if (s.concluida) {
          total += s.cargaKg * s.repeticoes;
        }
      }
    }
    return total;
  }

  int get _seriesConcluidas {
    int total = 0;
    for (final ex in _exercicios) {
      total += ex.series.where((s) => s.concluida).length;
    }
    return total;
  }

  int get _totalSeries {
    int total = 0;
    for (final ex in _exercicios) {
      total += ex.series.length;
    }
    return total;
  }

  String _formatarTempo(int segundos) {
    final h = segundos ~/ 3600;
    final m = (segundos % 3600) ~/ 60;
    final s = segundos % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:'
          '${m.toString().padLeft(2, '0')}:'
          '${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }

  Future<void> _finalizarTreino() async {
    var rpe = 5.0;
    final rpeFinal = await showFDialog<double>(
      context: context,
      builder: (ctx, style, animation) => StatefulBuilder(
        builder: (ctx, setDialogState) => MoveriaDialog(
          title: const Text(
            'Finalizar treino?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Duracao: ${_formatarTempo(_segundosSessao)}\n'
                'Series concluidas: $_seriesConcluidas/$_totalSeries\n'
                'Volume total: ${_volumeTotalKg.round()} kg',
                style: const TextStyle(color: _moveriaTextoSuave),
              ),
              const SizedBox(height: 18),
              Text(
                'Esforco percebido (RPE): ${rpe.round()} / 10',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              MoveriaSlider(
                value: rpe,
                min: 1,
                max: 10,
                divisions: 9,
                label: rpe.round().toString(),
                onChanged: (valor) => setDialogState(() => rpe = valor),
              ),
            ],
          ),
          actions: [
            FButton(
              variant: .ghost,
              onPress: () => Navigator.pop(ctx),
              child: const Text('Continuar'),
            ),
            FButton(
              variant: .primary,
              onPress: () => Navigator.pop(ctx, rpe),
              child: const Text('Concluir'),
            ),
          ],
        ),
      ),
    );

    if (rpeFinal == null || !mounted) return;

    final registro = RegistroTreino(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      nome: widget.nomeTreino,
      grupoMuscular: widget.grupoMuscular,
      dataHora: DateTime.now(),
      duracaoMinutos: (_segundosSessao / 60).ceil().clamp(1, 999),
      intensidade: rpeFinal,
      volumeKg: _volumeTotalKg,
      status: StatusTreino.concluido,
      exercicios: _exercicios
          .map(
            (exercicio) => ExercicioRealizado(
              nome: exercicio.nome,
              tecnica: exercicio.tecnica,
              series: exercicio.series
                  .where((serie) => serie.concluida)
                  .map(
                    (serie) => SerieRealizada(
                      cargaKg: serie.cargaKg,
                      repeticoes: serie.repeticoes,
                      tipo: serie.tipo,
                      rpe: serie.rpe,
                      rir: serie.rir,
                    ),
                  )
                  .toList(),
            ),
          )
          .where((exercicio) => exercicio.series.isNotEmpty)
          .toList(),
    );

    Navigator.of(context).pop(registro);
  }

  Future<void> _adicionarExercicio() async {
    final nomeCtrl = TextEditingController();
    final cargaCtrl = TextEditingController();
    final repeticoesCtrl = TextEditingController();
    final seriesCtrl = TextEditingController();
    final descansoCtrl = TextEditingController(text: '90');

    final nome = await showFDialog<String>(
      context: context,
      builder: (ctx, style, animation) => MoveriaDialog(
        title: const Text('Adicionar exercicio'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FTextField(
                control: .managed(controller: nomeCtrl),
                label: Text('Nome do exercicio'),
                textCapitalization: TextCapitalization.sentences,
                autofocus: true,
              ),
              FTextField(
                control: .managed(controller: cargaCtrl),
                label: Text('Carga por serie (kg)'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              FTextField(
                control: .managed(controller: repeticoesCtrl),
                label: Text('Repeticoes por serie'),
                keyboardType: TextInputType.number,
              ),
              FTextField(
                control: .managed(controller: seriesCtrl),
                label: Text('Numero de series'),
                keyboardType: TextInputType.number,
              ),
              FTextField(
                control: .managed(controller: descansoCtrl),
                label: Text('Descanso (segundos)'),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        actions: [
          FButton(
            variant: .ghost,
            onPress: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FButton(
            variant: .primary,
            onPress: () {
              final nome = nomeCtrl.text.trim();
              final carga = double.tryParse(
                cargaCtrl.text.trim().replaceAll(',', '.'),
              );
              final repeticoes = int.tryParse(repeticoesCtrl.text.trim());
              final series = int.tryParse(seriesCtrl.text.trim());
              if (nome.isNotEmpty &&
                  carga != null &&
                  carga >= 0 &&
                  repeticoes != null &&
                  repeticoes > 0 &&
                  series != null &&
                  series > 0) {
                Navigator.pop(ctx, nome);
              } else {
                showFToast(
                  context: ctx,
                  title: Text('Preencha nome, carga, repeticoes e series.'),
                );
              }
            },
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );

    if (nome != null && mounted) {
      final carga = double.parse(cargaCtrl.text.trim().replaceAll(',', '.'));
      final repeticoes = int.parse(repeticoesCtrl.text.trim()).clamp(1, 200);
      final quantidade = int.parse(seriesCtrl.text.trim()).clamp(1, 30);
      final descanso = (int.tryParse(descansoCtrl.text.trim()) ?? 90).clamp(
        0,
        900,
      );
      setState(() {
        _exercicios.add(
          ExercicioExecucao(
            nome: nome,
            descansoSegundos: descanso,
            series: List.generate(
              quantidade,
              (_) => SerieExecucao(cargaKg: carga, repeticoes: repeticoes),
            ),
          ),
        );
      });
    }

    nomeCtrl.dispose();
    cargaCtrl.dispose();
    repeticoesCtrl.dispose();
    seriesCtrl.dispose();
    descansoCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progressoSeries = _totalSeries == 0
        ? 0.0
        : _seriesConcluidas / _totalSeries;

    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(
          widget.nomeTreino,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        prefixes: [
          FHeaderAction(
            icon: const Icon(FLucideIcons.arrowLeft),
            semanticsLabel: 'Voltar',
            onPress: Navigator.of(context).maybePop,
          ),
        ],
        suffixes: [
          FHeaderAction(
            icon: const Icon(FLucideIcons.check),
            semanticsTooltip: 'Salvar / finalizar',
            onPress: _finalizarTreino,
          ),
        ],
      ),
      child: Column(
        children: [
          // Painel superior com cronômetro e resumo ao vivo
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_moveriaCardDestaque, _moveriaCard],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _moveriaLima.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TEMPO DE TREINO',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                            color: _moveriaTextoSuave,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatarTempo(_segundosSessao),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: _moveriaLima,
                          ),
                        ),
                      ],
                    ),
                    FButton.icon(
                      variant: .primary,
                      onPress: () => setState(() => _pausado = !_pausado),
                      child: Icon(
                        _pausado ? FLucideIcons.play : FLucideIcons.pause,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progressoSeries,
                    minHeight: 7,
                    color: _moveriaLima,
                    backgroundColor: const Color(0xFF262D38),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Séries: $_seriesConcluidas / $_totalSeries',
                      style: const TextStyle(
                        fontSize: 12,
                        color: _moveriaTextoSuave,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Volume: ${_volumeTotalKg.round()} kg',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (widget.sugerirReduzirVolume)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.self_improvement, color: Colors.amberAccent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Seu treino recente teve esforco muito alto. Se ainda estiver cansado, considere retirar uma serie por exercicio ou reduzir um pouco a carga hoje.',
                      style: TextStyle(color: _moveriaTextoSuave, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: FButton(
                variant: .outline,
                onPress: _adicionarExercicio,
                prefix: const Icon(FLucideIcons.plus),
                child: const Text('Adicionar exercicio'),
              ),
            ),
          ),

          // Lista de exercícios e séries
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: _exercicios.length,
              itemBuilder: (context, index) {
                final exercicio = _exercicios[index];
                return _CardExercicioExecucao(
                  exercicio: exercicio,
                  onAlternarSerie: (serie) => _alternarSerie(exercicio, serie),
                  onAtualizarEsforco: (_) => setState(() {}),
                  onAdicionarSerie: () {
                    setState(() {
                      final ultima = exercicio.series.isNotEmpty
                          ? exercicio.series.last
                          : SerieExecucao(cargaKg: 20, repeticoes: 10);
                      exercicio.series.add(
                        SerieExecucao(
                          cargaKg: ultima.cargaKg,
                          repeticoes: ultima.repeticoes,
                          tipo: ultima.tipo,
                        ),
                      );
                    });
                  },
                );
              },
            ),
          ),

          // Barra do Timer de Descanso (só aparece quando está descansando)
          if (_descansoRestante > 0)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: _moveriaCard,
                border: Border(top: BorderSide(color: _moveriaBorda)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          FLucideIcons.timer,
                          color: _moveriaLima,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'DESCANSO',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w800,
                            color: _moveriaTextoSuave,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _formatarTempo(_descansoRestante),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: _moveriaLima,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _descansoTotal == 0
                            ? 0
                            : _descansoRestante / _descansoTotal,
                        minHeight: 5,
                        color: _moveriaLima,
                        backgroundColor: const Color(0xFF262D38),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FButton(
                          variant: .ghost,
                          onPress: () => _ajustarDescanso(-15),
                          child: const Text('-15s'),
                        ),
                        FButton(
                          variant: .ghost,
                          onPress: () => _ajustarDescanso(15),
                          child: const Text('+15s'),
                        ),
                        FButton(
                          variant: .primary,
                          onPress: () => _ajustarDescanso(-_descansoRestante),
                          child: const Text('Pular'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CardExercicioExecucao extends StatelessWidget {
  const _CardExercicioExecucao({
    required this.exercicio,
    required this.onAlternarSerie,
    required this.onAtualizarEsforco,
    required this.onAdicionarSerie,
  });

  final ExercicioExecucao exercicio;
  final ValueChanged<SerieExecucao> onAlternarSerie;
  final ValueChanged<SerieExecucao> onAtualizarEsforco;
  final VoidCallback onAdicionarSerie;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _moveriaCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _moveriaBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  exercicio.nome,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                '${exercicio.descansoSegundos}s desc.',
                style: const TextStyle(fontSize: 11, color: _moveriaTextoSuave),
              ),
            ],
          ),
          if (exercicio.tecnica != TecnicaExercicio.normal) ...[
            const SizedBox(height: 4),
            Text(
              'Técnica: ${_rotuloTecnica(exercicio.tecnica)}',
              style: const TextStyle(color: _moveriaTextoSuave, fontSize: 11),
            ),
          ],
          const SizedBox(height: 10),
          // Cabeçalho da tabela de séries
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    '#',
                    style: TextStyle(fontSize: 11, color: _moveriaTextoSuave),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Carga (kg)',
                    style: TextStyle(fontSize: 11, color: _moveriaTextoSuave),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Reps',
                    style: TextStyle(fontSize: 11, color: _moveriaTextoSuave),
                  ),
                ),
                SizedBox(width: 44),
              ],
            ),
          ),
          for (var i = 0; i < exercicio.series.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 2),
                    child: Text(
                      _rotuloTipoSerie(exercicio.series[i].tipo),
                      style: const TextStyle(
                        color: _moveriaTextoSuave,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: exercicio.series[i].concluida
                          ? _moveriaLima.withValues(alpha: 0.12)
                          : _moveriaFundo,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: exercicio.series[i].concluida
                            ? _moveriaLima.withValues(alpha: 0.45)
                            : _moveriaBorda,
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _moveriaTextoSuave,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            initialValue: exercicio.series[i].cargaKg
                                .toStringAsFixed(0),
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                            ),
                            onChanged: (v) {
                              final parsed = double.tryParse(
                                v.trim().replaceAll(',', '.'),
                              );
                              if (parsed != null) {
                                exercicio.series[i].cargaKg = parsed;
                              }
                            },
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            initialValue: '${exercicio.series[i].repeticoes}',
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                            ),
                            onChanged: (v) {
                              final parsed = int.tryParse(v.trim());
                              if (parsed != null) {
                                exercicio.series[i].repeticoes = parsed;
                              }
                            },
                          ),
                        ),
                        FButton.icon(
                          variant: .outline,
                          onPress: () => onAlternarSerie(exercicio.series[i]),
                          child: Icon(
                            exercicio.series[i].concluida
                                ? FLucideIcons.circleCheck
                                : FLucideIcons.circle,
                            color: exercicio.series[i].concluida
                                ? _moveriaLima
                                : _moveriaTextoSuave,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 34, top: 2),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownButton<int>(
                          isDense: true,
                          value: exercicio.series[i].rpe ?? -1,
                          dropdownColor: _moveriaCard,
                          underline: const SizedBox.shrink(),
                          style: const TextStyle(
                            color: _moveriaTextoSuave,
                            fontSize: 11,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: -1,
                              child: Text('RPE -'),
                            ),
                            for (var valor = 1; valor <= 10; valor++)
                              DropdownMenuItem(
                                value: valor,
                                child: Text('RPE $valor'),
                              ),
                          ],
                          onChanged: (valor) {
                            exercicio.series[i].rpe =
                                valor == null || valor < 1 ? null : valor;
                            onAtualizarEsforco(exercicio.series[i]);
                          },
                        ),
                        DropdownButton<int>(
                          isDense: true,
                          value: exercicio.series[i].rir ?? -1,
                          dropdownColor: _moveriaCard,
                          underline: const SizedBox.shrink(),
                          style: const TextStyle(
                            color: _moveriaTextoSuave,
                            fontSize: 11,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: -1,
                              child: Text('RIR -'),
                            ),
                            for (var valor = 0; valor <= 5; valor++)
                              DropdownMenuItem(
                                value: valor,
                                child: Text('RIR $valor'),
                              ),
                          ],
                          onChanged: (valor) {
                            exercicio.series[i].rir =
                                valor == null || valor < 0 ? null : valor;
                            onAtualizarEsforco(exercicio.series[i]);
                          },
                        ),
                        if (exercicio.series[i].cargaSugeridaKg != null &&
                            exercicio.series[i].cargaKg <
                                exercicio.series[i].cargaSugeridaKg! &&
                            !exercicio.series[i].concluida)
                          TextButton.icon(
                            onPressed: () {
                              exercicio.series[i].cargaKg =
                                  exercicio.series[i].cargaSugeridaKg!;
                              onAtualizarEsforco(exercicio.series[i]);
                            },
                            icon: const Icon(Icons.trending_up, size: 14),
                            label: Text(
                              'Sugestao: ' +
                                  exercicio.series[i].cargaSugeridaKg!
                                      .toStringAsFixed(1) +
                                  ' kg',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: FButton(
              variant: .ghost,
              onPress: onAdicionarSerie,
              prefix: const Icon(FLucideIcons.plus, size: 18),
              child: const Text('Adicionar série'),
            ),
          ),
        ],
      ),
    );
  }
}
