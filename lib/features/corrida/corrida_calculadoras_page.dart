import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../data/moveria_store.dart';

const Color _corCard = Color(0xFF151E28);
const Color _corBorda = Color(0xFF2B3946);
const Color _corTextoSuave = Color(0xFFA0ADB9);
const Color _corLima = Color(0xFF70D8CB);

enum _CategoriaCalc { basicas, provas, fisiologia }

class CorridaCalculadorasPage extends StatefulWidget {
  const CorridaCalculadorasPage({super.key});

  @override
  State<CorridaCalculadorasPage> createState() =>
      _CorridaCalculadorasPageState();
}

class _CorridaCalculadorasPageState extends State<CorridaCalculadorasPage> {
  _CategoriaCalc _categoria = _CategoriaCalc.basicas;

  final _distCtrl = TextEditingController(text: '10');
  final _tempoMinCtrl = TextEditingController(text: '50');
  final _paceMinCtrl = TextEditingController(text: '5.0');
  final _velKmhCtrl = TextEditingController(text: '12.0');
  final _fcMaxCtrl = TextEditingController(text: '190');
  final _elevacaoCtrl = TextEditingController(text: '150');
  final _diasSemanaCtrl = TextEditingController(text: '4');
  final _kmTreinoCtrl = TextEditingController(text: '8');

  @override
  void dispose() {
    _distCtrl.dispose();
    _tempoMinCtrl.dispose();
    _paceMinCtrl.dispose();
    _velKmhCtrl.dispose();
    _fcMaxCtrl.dispose();
    _elevacaoCtrl.dispose();
    _diasSemanaCtrl.dispose();
    _kmTreinoCtrl.dispose();
    super.dispose();
  }

  double _num(TextEditingController c, double padrao) {
    return double.tryParse(c.text.replaceAll(',', '.')) ?? padrao;
  }

  /// Mantém Distância, Tempo, Pace e Velocidade sincronizados automaticamente
  void _aoAlterarDistanciaOuTempo() {
    final d = _num(_distCtrl, 0);
    final t = _num(_tempoMinCtrl, 0);
    if (d > 0 && t > 0) {
      final novoPace = t / d;
      final novaVel = d / (t / 60.0);
      _paceMinCtrl.text = novoPace.toStringAsFixed(2);
      _velKmhCtrl.text = novaVel.toStringAsFixed(2);
    }
    setState(() {});
  }

  void _aoAlterarPace() {
    final p = _num(_paceMinCtrl, 0);
    final d = _num(_distCtrl, 0);
    if (p > 0) {
      _velKmhCtrl.text = (60.0 / p).toStringAsFixed(2);
      if (d > 0) {
        _tempoMinCtrl.text = (d * p).toStringAsFixed(1);
      }
    }
    setState(() {});
  }

  void _aoAlterarVelocidade() {
    final v = _num(_velKmhCtrl, 0);
    final d = _num(_distCtrl, 0);
    if (v > 0) {
      final p = 60.0 / v;
      _paceMinCtrl.text = p.toStringAsFixed(2);
      if (d > 0) {
        _tempoMinCtrl.text = (d * p).toStringAsFixed(1);
      }
    }
    setState(() {});
  }

  Future<void> _puxarUltimaCorrida() async {
    try {
      final corridas = await MoveriaStore.instance.listarCorridas();
      if (!mounted) return;
      if (corridas.isEmpty) {
        showFToast(
          context: context,
          title: const Text('Nenhuma corrida salva para importar ainda.'),
        );
        return;
      }

      final ultima = corridas.first;
      final dist = ultima.distanciaTotalKm;
      final min = ultima.tempoTotal.inSeconds / 60.0;

      setState(() {
        _distCtrl.text = dist.toStringAsFixed(2);
        _tempoMinCtrl.text = min.toStringAsFixed(1);
        _elevacaoCtrl.text = ultima.elevacaoAcumuladaM.round().toString();
        if (dist > 0 && min > 0) {
          _paceMinCtrl.text = (min / dist).toStringAsFixed(2);
          _velKmhCtrl.text = (dist / (min / 60.0)).toStringAsFixed(2);
        }
      });

      showFToast(
        context: context,
        title: Text(
          'Dados importados: ${dist.toStringAsFixed(2)} km em ${min.round()} min.',
        ),
      );
    } catch (_) {}
  }

  String _fmtTempoMin(double minutos) {
    if (minutos <= 0 || minutos.isNaN || minutos.isInfinite) return '--:--';
    final segTotal = (minutos * 60).round();
    final h = segTotal ~/ 3600;
    final m = (segTotal % 3600) ~/ 60;
    final s = segTotal % 60;
    final mStr = m.toString().padLeft(2, '0');
    final sStr = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mStr:$sStr' : '$mStr:$sStr';
  }

  String _fmtPace(double minPorKm) {
    if (minPorKm <= 0 || minPorKm.isNaN || minPorKm.isInfinite) {
      return '--:-- /km';
    }
    final seg = (minPorKm * 60).round();
    final m = seg ~/ 60;
    final s = (seg % 60).toString().padLeft(2, '0');
    return '$m:$s /km';
  }

  /// Fórmula de Riegel: T2 = T1 * (D2 / D1)^1.06
  double _preverRiegel(double distBaseKm, double tempoBaseMin, double alvoKm) {
    if (distBaseKm <= 0 || tempoBaseMin <= 0) return 0;
    return tempoBaseMin * math.pow(alvoKm / distBaseKm, 1.06);
  }

  /// Estimativa simplificada de VO2max / VDOT (Jack Daniels)
  double _estimarVdot(double distKm, double tempoMin) {
    if (distKm <= 0 || tempoMin <= 0) return 0;
    final v = (distKm * 1000) / tempoMin;
    final pctMax =
        0.8 +
        0.1894393 * math.exp(-0.012778 * tempoMin) +
        0.2989558 * math.exp(-0.1932605 * tempoMin);
    final vo2 = -4.60 + 0.182258 * v + 0.000104 * v * v;
    return (vo2 / pctMax).clamp(20, 85);
  }

  @override
  Widget build(BuildContext context) {
    final dist = _num(_distCtrl, 10);
    final tempoMin = _num(_tempoMinCtrl, 50);
    final paceMin = _num(_paceMinCtrl, 5.0);
    final velKmh = _num(_velKmhCtrl, 12);
    final fcMax = _num(_fcMaxCtrl, 190);
    final elevM = _num(_elevacaoCtrl, 150);
    final diasSem = _num(_diasSemanaCtrl, 4);
    final kmTreino = _num(_kmTreinoCtrl, 8);

    final paceCalc = dist > 0 ? tempoMin / dist : 0.0;
    final velCalc = tempoMin > 0 ? dist / (tempoMin / 60.0) : 0.0;
    final kmhDePace = paceMin > 0 ? 60.0 / paceMin : 0.0;
    final paceMilha = paceMin * 1.60934;
    final mphDeMilha = paceMilha > 0 ? 60.0 / paceMilha : 0.0;
    final distPorTempo = paceMin > 0 ? tempoMin / paceMin : 0.0;
    final tempoPorDist = dist * paceMin;
    final distNoRitmo = velKmh > 0 ? (velKmh * (tempoMin / 60.0)) : 0.0;

    final prev5k = _preverRiegel(dist, tempoMin, 5);
    final prev10k = _preverRiegel(dist, tempoMin, 10);
    final prev21k = _preverRiegel(dist, tempoMin, 21.0975);
    final prev42k = _preverRiegel(dist, tempoMin, 42.195);

    final vdot = _estimarVdot(dist, tempoMin);
    final volumeSemanal = diasSem * kmTreino;
    final ganhoPorKm = dist > 0 ? elevM / dist : 0.0;
    final pace1Metade = paceCalc * 1.02;
    final pace2Metade = paceCalc * 0.98;
    final recuperacaoIntervaloMin = (paceCalc * 0.5).clamp(0.5, 5.0);

    return FScaffold(
      childPad: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chipCat('Básicas & Conversões', _CategoriaCalc.basicas),
              _chipCat('Provas & Previsões', _CategoriaCalc.provas),
              _chipCat('Fisiologia & Treino', _CategoriaCalc.fisiologia),
            ],
          ),
          const SizedBox(height: 14),

          // Painel de entradas sincronizadas
          Container(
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'PARÂMETROS BASE',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w700,
                        color: _corTextoSuave,
                      ),
                    ),
                    FButton(
                      variant: .outline,
                      size: .sm,
                      onPress: _puxarUltimaCorrida,
                      prefix: const Icon(FLucideIcons.download, size: 13),
                      child: const Text(
                        'Puxar última corrida',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _campo(
                        'Distância (km)',
                        _distCtrl,
                        onChange: _aoAlterarDistanciaOuTempo,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _campo(
                        'Tempo (min)',
                        _tempoMinCtrl,
                        onChange: _aoAlterarDistanciaOuTempo,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _campo(
                        'Pace (min/km)',
                        _paceMinCtrl,
                        onChange: _aoAlterarPace,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _campo(
                        'Velocidade (km/h)',
                        _velKmhCtrl,
                        onChange: _aoAlterarVelocidade,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _campo('FC Máxima (bpm)', _fcMaxCtrl)),
                    const SizedBox(width: 10),
                    Expanded(child: _campo('Elevação + (m)', _elevacaoCtrl)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _campo('Dias / semana', _diasSemanaCtrl)),
                    const SizedBox(width: 10),
                    Expanded(child: _campo('Km / treino', _kmTreinoCtrl)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_categoria == _CategoriaCalc.basicas) ...[
            _cardRes('1. Ritmo (Pace)', _fmtPace(paceCalc)),
            _cardRes(
              '2. Velocidade média',
              '${velCalc.toStringAsFixed(2)} km/h',
            ),
            _cardRes(
              '3. Conversor min/km → km/h',
              '${kmhDePace.toStringAsFixed(2)} km/h',
            ),
            _cardRes(
              '4. Conversor min/milha → mph',
              '${_fmtPace(paceMilha).replaceAll('/km', '/mi')} · ${mphDeMilha.toStringAsFixed(2)} mph',
            ),
            _cardRes(
              '6. Distância por tempo (no pace base)',
              '${distPorTempo.toStringAsFixed(2)} km',
            ),
            _cardRes(
              '7. Tempo por distância (no pace base)',
              _fmtTempoMin(tempoPorDist),
            ),
            _cardRes(
              '8. Parciais por km (5 primeiros km)',
              List.generate(
                5,
                (i) => 'Km ${i + 1}: ${_fmtTempoMin(paceCalc * (i + 1))}',
              ).join('  |  '),
            ),
            _cardRes('9. Ritmo médio', _fmtPace(paceCalc)),
            _cardRes(
              '22. Distância em determinada velocidade',
              '${distNoRitmo.toStringAsFixed(2)} km',
            ),
          ] else if (_categoria == _CategoriaCalc.provas) ...[
            _cardRes(
              '5. Tempo estimado de prova (base)',
              _fmtTempoMin(tempoMin),
            ),
            _cardRes(
              '10. Ritmo necessário p/ bater recorde (-1 min)',
              _fmtPace((tempoMin - 1).clamp(1, 999) / (dist > 0 ? dist : 1)),
            ),
            _cardRes(
              '11. Previsão para 5 km (Riegel)',
              '${_fmtTempoMin(prev5k)} (${_fmtPace(prev5k / 5)})',
            ),
            _cardRes(
              '12. Previsão para 10 km (Riegel)',
              '${_fmtTempoMin(prev10k)} (${_fmtPace(prev10k / 10)})',
            ),
            _cardRes(
              '13. Previsão para Meia Maratona (21,1 km)',
              '${_fmtTempoMin(prev21k)} (${_fmtPace(prev21k / 21.0975)})',
            ),
            _cardRes(
              '14. Previsão para Maratona (42,2 km)',
              '${_fmtTempoMin(prev42k)} (${_fmtPace(prev42k / 42.195)})',
            ),
            _cardRes(
              '23. Estratégia de prova (saída controlada)',
              '1ª metade: ${_fmtPace(pace1Metade)} · Final: ${_fmtPace(pace2Metade)}',
            ),
            _cardRes(
              '24. Pace negativo (-2% na 2ª metade)',
              '1ª metade: ${_fmtTempoMin(tempoMin * 0.51)} · 2ª metade: ${_fmtTempoMin(tempoMin * 0.49)}',
            ),
          ] else ...[
            _cardRes(
              '15. Zonas de Frequência Cardíaca (FC Máx: ${fcMax.round()})',
              'Z1: ${(fcMax * 0.50).round()}-${(fcMax * 0.60).round()} bpm\n'
                  'Z2: ${(fcMax * 0.60).round()}-${(fcMax * 0.70).round()} bpm\n'
                  'Z3: ${(fcMax * 0.70).round()}-${(fcMax * 0.80).round()} bpm\n'
                  'Z4: ${(fcMax * 0.80).round()}-${(fcMax * 0.90).round()} bpm\n'
                  'Z5: ${(fcMax * 0.90).round()}-${fcMax.round()} bpm',
            ),
            _cardRes(
              '16. Zonas de Ritmo (base: ${_fmtPace(paceCalc)})',
              'Leve/Z2: ${_fmtPace(paceCalc * 1.18)}\n'
                  'Ritmo/Z3: ${_fmtPace(paceCalc * 1.06)}\n'
                  'Limiar/Z4: ${_fmtPace(paceCalc * 0.98)}\n'
                  'Tiros/Z5: ${_fmtPace(paceCalc * 0.90)}',
            ),
            _cardRes('17. VDOT estimado', vdot.toStringAsFixed(1)),
            _cardRes(
              '18. VO₂ máximo estimado',
              '${vdot.toStringAsFixed(1)} ml/kg/min',
            ),
            _cardRes(
              '19. Ganho de elevação médio',
              '${ganhoPorKm.toStringAsFixed(1)} m/km',
            ),
            _cardRes(
              '20. Volume semanal planejado',
              '${volumeSemanal.toStringAsFixed(1)} km / semana',
            ),
            _cardRes(
              '25. Recuperação estimada entre intervalos',
              _fmtTempoMin(recuperacaoIntervaloMin),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chipCat(String label, _CategoriaCalc cat) {
    final ativo = _categoria == cat;
    return FButton(
      variant: ativo ? .primary : .outline,
      size: .sm,
      onPress: () => setState(() => _categoria = cat),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _campo(
    String label,
    TextEditingController ctrl, {
    VoidCallback? onChange,
  }) {
    return FTextField(
      control: .managed(
        controller: ctrl,
        onChange: (_) => onChange != null ? onChange() : setState(() {}),
      ),
      label: Text(label),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
  }

  Widget _cardRes(String titulo, String valor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _corCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _corBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _corTextoSuave,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            valor,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _corLima,
            ),
          ),
        ],
      ),
    );
  }
}
