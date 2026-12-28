import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/moveria_store.dart';
import '../../theme/moveria_design.dart';
import 'corrida_registro_modelos.dart';

const Color _corCard = Color(0xFF151E28);
const Color _corBorda = Color(0xFF2B3946);
const Color _corTextoSuave = Color(0xFFA0ADB9);
const Color _corLima = Color(0xFF70D8CB);

class MetaCorridaItem {
  MetaCorridaItem({
    required this.chave,
    required this.titulo,
    required this.unidade,
    this.menorEhMelhor = false,
    this.automatica = true,
    this.alvo = 0,
    this.atual = 0,
  });

  final String chave;
  final String titulo;
  final String unidade;

  /// Para ritmo (min/km) e tempos de prova, atingir a meta significa ser <= alvo
  final bool menorEhMelhor;

  /// Indica se o progresso atual é calculado automaticamente a partir do MoveriaStore
  final bool automatica;

  double alvo;
  double atual;

  double get percentual {
    if (alvo <= 0 || atual <= 0) return 0.0;
    if (menorEhMelhor) {
      return (alvo / atual).clamp(0.0, 1.0);
    }
    return (atual / alvo).clamp(0.0, 1.0);
  }

  bool get concluida {
    if (alvo <= 0 || atual <= 0) return false;
    return menorEhMelhor ? atual <= alvo : atual >= alvo;
  }
}

class CorridaMetasPage extends StatefulWidget {
  const CorridaMetasPage({super.key});

  @override
  State<CorridaMetasPage> createState() => _CorridaMetasPageState();
}

class _CorridaMetasPageState extends State<CorridaMetasPage> {
  static const String _prefsKey = 'moveria_corrida_metas_v1';

  late final List<MetaCorridaItem> _metas = [
    MetaCorridaItem(
      chave: 'dist_diaria',
      titulo: 'Distância diária',
      unidade: 'km',
    ),
    MetaCorridaItem(
      chave: 'dist_semanal',
      titulo: 'Distância semanal',
      unidade: 'km',
    ),
    MetaCorridaItem(
      chave: 'dist_mensal',
      titulo: 'Distância mensal',
      unidade: 'km',
    ),
    MetaCorridaItem(
      chave: 'dist_anual',
      titulo: 'Meta anual',
      unidade: 'km',
    ),
    MetaCorridaItem(
      chave: 'num_corridas',
      titulo: 'Número de corridas',
      unidade: 'corridas',
    ),
    MetaCorridaItem(
      chave: 'freq_semanal',
      titulo: 'Frequência semanal',
      unidade: 'x/sem',
    ),
    MetaCorridaItem(
      chave: 'ritmo_alvo',
      titulo: 'Ritmo alvo',
      unidade: 'min/km',
      menorEhMelhor: true,
    ),
    MetaCorridaItem(
      chave: 'vel_alvo',
      titulo: 'Velocidade alvo',
      unidade: 'km/h',
    ),
    MetaCorridaItem(
      chave: 'tempo_5k',
      titulo: 'Tempo nos 5 km',
      unidade: 'min',
      menorEhMelhor: true,
    ),
    MetaCorridaItem(
      chave: 'tempo_10k',
      titulo: 'Tempo nos 10 km',
      unidade: 'min',
      menorEhMelhor: true,
    ),
    MetaCorridaItem(
      chave: 'tempo_21k',
      titulo: 'Meia maratona',
      unidade: 'min',
      menorEhMelhor: true,
    ),
    MetaCorridaItem(
      chave: 'tempo_42k',
      titulo: 'Maratona',
      unidade: 'min',
      menorEhMelhor: true,
    ),
    MetaCorridaItem(
      chave: 'consistencia',
      titulo: 'Consistência',
      unidade: 'semanas',
    ),
    MetaCorridaItem(
      chave: 'provas',
      titulo: 'Participação em provas',
      unidade: 'provas',
      automatica: false,
    ),
    MetaCorridaItem(
      chave: 'elevacao',
      titulo: 'Elevação acumulada',
      unidade: 'm',
    ),
    MetaCorridaItem(
      chave: 'dist_ano_acum',
      titulo: 'Distância acumulada no ano',
      unidade: 'km',
    ),
  ];

  @override
  void initState() {
    super.initState();
    MoveriaStore.revision.addListener(_sincronizarTudo);
    _sincronizarTudo();
  }

  @override
  void dispose() {
    MoveriaStore.revision.removeListener(_sincronizarTudo);
    super.dispose();
  }

  Future<void> _sincronizarTudo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final salvoJson = prefs.getString(_prefsKey);
      final Map<String, dynamic> dadosSalvos = salvoJson != null
          ? jsonDecode(salvoJson) as Map<String, dynamic>
          : {};

      final corridas = await MoveriaStore.instance.listarCorridas();

      if (!mounted) return;
      setState(() {
        for (final m in _metas) {
          final itemSalvo = dadosSalvos[m.chave] as Map<String, dynamic>?;
          if (itemSalvo != null) {
            m.alvo = (itemSalvo['alvo'] as num?)?.toDouble() ?? 0.0;
            if (!m.automatica) {
              m.atual = (itemSalvo['atual'] as num?)?.toDouble() ?? 0.0;
            }
          }
        }
        _recalcularProgressoReal(corridas);
      });
    } catch (_) {}
  }

  Future<void> _persistirMetas() async {
    final prefs = await SharedPreferences.getInstance();
    final mapa = <String, dynamic>{};
    for (final m in _metas) {
      mapa[m.chave] = {'alvo': m.alvo, 'atual': m.atual};
    }
    await prefs.setString(_prefsKey, jsonEncode(mapa));
  }

  void _recalcularProgressoReal(List<SessaoCorrida> corridas) {
    final agora = DateTime.now();
    final inicioHoje = DateTime(agora.year, agora.month, agora.day);
    final inicioSemana = inicioHoje.subtract(Duration(days: agora.weekday - 1));
    final inicioMes = DateTime(agora.year, agora.month, 1);
    final inicioAno = DateTime(agora.year, 1, 1);

    double kmHoje = 0;
    double kmSemana = 0;
    double kmMes = 0;
    double kmAno = 0;
    double elevacaoTotal = 0;
    int corridasSemana = 0;

    double melhorRitmoMinKm = 0;
    double melhorVelKmh = 0;
    double melhor5kMin = 0;
    double melhor10kMin = 0;
    double melhor21kMin = 0;
    double melhor42kMin = 0;

    final semanasAtivasSet = <String>{};

    for (final c in corridas) {
      elevacaoTotal += c.elevacaoAcumuladaM;

      if (!c.dataHora.isBefore(inicioHoje)) kmHoje += c.distanciaTotalKm;
      if (!c.dataHora.isBefore(inicioSemana)) {
        kmSemana += c.distanciaTotalKm;
        corridasSemana++;
      }
      if (!c.dataHora.isBefore(inicioMes)) kmMes += c.distanciaTotalKm;
      if (!c.dataHora.isBefore(inicioAno)) kmAno += c.distanciaTotalKm;

      // Melhor ritmo (min/km) e velocidade (km/h)
      if (c.ritmoMedioSegPorKm > 0) {
        final ritmoMin = c.ritmoMedioSegPorKm / 60.0;
        if (melhorRitmoMinKm == 0 || ritmoMin < melhorRitmoMinKm) {
          melhorRitmoMinKm = ritmoMin;
        }
      }
      if (c.velocidadeMediaKmh > melhorVelKmh) {
        melhorVelKmh = c.velocidadeMediaKmh;
      }

      // Melhores tempos em distâncias clássicas
      if (c.distanciaTotalKm > 0 && c.tempoTotal.inSeconds > 0) {
        final minPorKm = (c.tempoTotal.inSeconds / 60.0) / c.distanciaTotalKm;
        if (c.distanciaTotalKm >= 5.0) {
          final t5 = minPorKm * 5.0;
          if (melhor5kMin == 0 || t5 < melhor5kMin) melhor5kMin = t5;
        }
        if (c.distanciaTotalKm >= 10.0) {
          final t10 = minPorKm * 10.0;
          if (melhor10kMin == 0 || t10 < melhor10kMin) melhor10kMin = t10;
        }
        if (c.distanciaTotalKm >= 21.0) {
          final t21 = minPorKm * 21.0975;
          if (melhor21kMin == 0 || t21 < melhor21kMin) melhor21kMin = t21;
        }
        if (c.distanciaTotalKm >= 42.0) {
          final t42 = minPorKm * 42.195;
          if (melhor42kMin == 0 || t42 < melhor42kMin) melhor42kMin = t42;
        }
      }

      // Chave da semana para consistência
      final segDaSemana = DateTime(
        c.dataHora.year,
        c.dataHora.month,
        c.dataHora.day,
      ).subtract(Duration(days: c.dataHora.weekday - 1));
      semanasAtivasSet.add(
        '${segDaSemana.year}-${segDaSemana.month}-${segDaSemana.day}',
      );
    }

    double arred(double v) => double.parse(v.toStringAsFixed(1));

    for (final m in _metas) {
      switch (m.chave) {
        case 'dist_diaria':
          m.atual = arred(kmHoje);
          break;
        case 'dist_semanal':
          m.atual = arred(kmSemana);
          break;
        case 'dist_mensal':
          m.atual = arred(kmMes);
          break;
        case 'dist_anual':
        case 'dist_ano_acum':
          m.atual = arred(kmAno);
          break;
        case 'num_corridas':
          m.atual = corridas.length.toDouble();
          break;
        case 'freq_semanal':
          m.atual = corridasSemana.toDouble();
          break;
        case 'ritmo_alvo':
          m.atual = double.parse(melhorRitmoMinKm.toStringAsFixed(2));
          break;
        case 'vel_alvo':
          m.atual = arred(melhorVelKmh);
          break;
        case 'tempo_5k':
          m.atual = arred(melhor5kMin);
          break;
        case 'tempo_10k':
          m.atual = arred(melhor10kMin);
          break;
        case 'tempo_21k':
          m.atual = arred(melhor21kMin);
          break;
        case 'tempo_42k':
          m.atual = arred(melhor42kMin);
          break;
        case 'consistencia':
          m.atual = semanasAtivasSet.length.toDouble();
          break;
        case 'elevacao':
          m.atual = math.max(0, elevacaoTotal).roundToDouble();
          break;
      }
    }
  }

  Future<void> _editarMeta(MetaCorridaItem meta) async {
    final alvoCtrl = TextEditingController(
      text: meta.alvo == 0 ? '' : meta.alvo.toString(),
    );
    final atualCtrl = TextEditingController(
      text: meta.atual == 0 ? '' : meta.atual.toString(),
    );

    await showFDialog<void>(
      context: context,
      builder: (ctx, style, animation) => MoveriaDialog(
        title: Text(
          meta.titulo,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FTextField(
              control: .managed(controller: alvoCtrl),
              label: Text('Meta (${meta.unidade})'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 10),
            if (meta.automatica)
              Text(
                'Progresso atual (${meta.atual} ${meta.unidade}) sincronizado automaticamente com suas corridas.',
                style: const TextStyle(fontSize: 12, color: _corTextoSuave),
              )
            else
              FTextField(
                control: .managed(controller: atualCtrl),
                label: Text('Progresso atual (${meta.unidade})'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
          ],
        ),
        actions: [
          FButton(
            variant: .ghost,
            onPress: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FButton(
            variant: .primary,
            onPress: () async {
              setState(() {
                meta.alvo =
                    double.tryParse(alvoCtrl.text.replaceAll(',', '.')) ?? 0;
                if (!meta.automatica) {
                  meta.atual =
                      double.tryParse(atualCtrl.text.replaceAll(',', '.')) ?? 0;
                }
              });
              await _persistirMetas();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final concluidas = _metas.where((m) => m.concluida).toList();

    return FScaffold(
      childPad: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Medalhas e conquistas
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _corCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _corBorda),
            ),
            child: Row(
              children: [
                const Icon(
                  FLucideIcons.medal,
                  color: Colors.amberAccent,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Medalhas desbloqueadas: ${concluidas.length} / ${_metas.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Progresso atualizado automaticamente com suas corridas.',
                        style: TextStyle(fontSize: 11, color: _corTextoSuave),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Lista de metas com percentual
          for (final m in _metas)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _corCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: m.concluida
                      ? _corLima.withValues(alpha: 0.6)
                      : _corBorda,
                ),
              ),
              child: FTappable(
                onPress: () => _editarMeta(m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              m.titulo,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            if (m.automatica) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                FLucideIcons.refreshCw,
                                size: 11,
                                color: _corTextoSuave,
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '${(m.percentual * 100).round()}%',
                          style: TextStyle(
                            color: m.concluida
                                ? _corLima
                                : Colors.lightBlueAccent,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      m.alvo <= 0
                          ? 'Atual: ${m.atual} ${m.unidade} · Toque para definir meta'
                          : '${m.atual} / ${m.alvo} ${m.unidade}',
                      style: const TextStyle(
                        color: _corTextoSuave,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: m.percentual,
                        minHeight: 6,
                        color: m.concluida ? _corLima : Colors.lightBlueAccent,
                        backgroundColor: const Color(0xFF262D38),
                      ),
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
