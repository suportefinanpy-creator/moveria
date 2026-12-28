import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'painel_modelos.dart';

const Color _bgSheet = Color(0xFF151E28);
const Color _bgBarraFundo = Color(0xFF212834);
const Color _bordaSheet = Color(0xFF2B3946);
const Color _textoSuave = Color(0xFFA0ADB9);

Future<void> mostrarDetalheIndicador(
  BuildContext context, {
  required DetalheIndicador detalhe,
  required Color corDestaque,
}) {
  return showFSheet<void>(
    context: context,
    side: FLayout.btt,
    mainAxisMaxRatio: null,
    useSafeArea: true,
    builder: (ctx) =>
        _PainelDetalheSheet(detalhe: detalhe, corDestaque: corDestaque),
  );
}

class _PainelDetalheSheet extends StatefulWidget {
  const _PainelDetalheSheet({required this.detalhe, required this.corDestaque});

  final DetalheIndicador detalhe;
  final Color corDestaque;

  @override
  State<_PainelDetalheSheet> createState() => _PainelDetalheSheetState();
}

class _PainelDetalheSheetState extends State<_PainelDetalheSheet> {
  int? _indiceSelecionado;

  @override
  Widget build(BuildContext context) {
    final detalhe = widget.detalhe;
    final cor = widget.corDestaque;
    final pontos = detalhe.pontos;
    final divisor = detalhe.maxEscala;

    final pontoAtivo =
        _indiceSelecionado != null &&
            _indiceSelecionado! >= 0 &&
            _indiceSelecionado! < pontos.length
        ? pontos[_indiceSelecionado!]
        : null;

    // Calcula posição vertical da linha de meta (0.0 = base, 1.0 = topo)
    final double? fatorMeta = detalhe.metaReferencia != null && divisor > 0
        ? (detalhe.metaReferencia! / divisor).clamp(0.0, 1.0)
        : null;

    return Container(
      decoration: const BoxDecoration(
        color: _bgSheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _bordaSheet,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detalhe.titulo,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detalhe.subtitulo,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _textoSuave,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (detalhe.metaReferencia != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: cor.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        'Meta: ${DetalheIndicador.formatarNumero(detalhe.metaReferencia!)} ${detalhe.unidade}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cor,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pontoAtivo != null
                        ? DetalheIndicador.formatarNumero(pontoAtivo.valor)
                        : detalhe.valorPrincipal,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: cor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      pontoAtivo != null
                          ? '${detalhe.unidade} · ${pontoAtivo.rotulo}'
                          : detalhe.unidade,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _textoSuave,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Gráfico de barras clicável com linha de meta tracejada
              Container(
                height: 185,
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0C1219),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _bordaSheet),
                ),
                child: pontos.isEmpty
                    ? const Center(
                        child: Text(
                          'Sem dados suficientes para exibir o gráfico.',
                          style: TextStyle(fontSize: 12, color: _textoSuave),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          // Espaço útil das barras descontando rótulo inferior (22px)
                          final alturaBarras = constraints.maxHeight - 22;

                          return Stack(
                            children: [
                              if (fatorMeta != null)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 22 + (alturaBarras * fatorMeta),
                                  child: CustomPaint(
                                    size: const Size(double.infinity, 1),
                                    painter: _LinhaTracejadaPainter(
                                      cor: cor.withValues(alpha: 0.55),
                                    ),
                                  ),
                                ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceAround,
                                children: [
                                  for (var i = 0; i < pontos.length; i++)
                                    Expanded(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          setState(() {
                                            _indiceSelecionado =
                                                _indiceSelecionado == i
                                                ? null
                                                : i;
                                          });
                                        },
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            Expanded(
                                              child: Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: FractionallySizedBox(
                                                  heightFactor:
                                                      (pontos[i].valor /
                                                              divisor)
                                                          .clamp(0.06, 1.0),
                                                  widthFactor: 0.55,
                                                  child: AnimatedContainer(
                                                    duration: const Duration(
                                                      milliseconds: 200,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color:
                                                          _indiceSelecionado ==
                                                              i
                                                          ? cor
                                                          : _indiceSelecionado ==
                                                                null
                                                          ? cor.withValues(
                                                              alpha: 0.85,
                                                            )
                                                          : _bgBarraFundo,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              pontos[i].rotulo,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight:
                                                    _indiceSelecionado == i
                                                    ? FontWeight.w800
                                                    : FontWeight.w500,
                                                color: _indiceSelecionado == i
                                                    ? Colors.white
                                                    : _textoSuave,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(height: 16),

              // Resumo numérico adaptativo (respeita exibirTotal)
              Row(
                children: [
                  _MiniResumo(
                    titulo: 'Média',
                    valor:
                        '${DetalheIndicador.formatarNumero(detalhe.media)} ${detalhe.unidade}',
                  ),
                  const SizedBox(width: 10),
                  _MiniResumo(
                    titulo: 'Maior',
                    valor:
                        '${DetalheIndicador.formatarNumero(detalhe.maior)} ${detalhe.unidade}',
                  ),
                  const SizedBox(width: 10),
                  _MiniResumo(
                    titulo: detalhe.exibirTotal ? 'Total' : 'Menor',
                    valor: detalhe.exibirTotal
                        ? '${DetalheIndicador.formatarNumero(detalhe.soma)} ${detalhe.unidade}'
                        : '${DetalheIndicador.formatarNumero(detalhe.menor)} ${detalhe.unidade}',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Toque em uma barra para ver o valor detalhado.',
                  style: TextStyle(fontSize: 11, color: _textoSuave),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinhaTracejadaPainter extends CustomPainter {
  const _LinhaTracejadaPainter({required this.cor});
  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = cor
      ..strokeWidth = 1.2;

    const dashWidth = 5.0;
    const dashSpace = 4.0;
    double startX = 0;

    while (startX < size.width) {
      canvas.drawLine(Offset(startX, 0), Offset(startX + dashWidth, 0), paint);
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _LinhaTracejadaPainter oldDelegate) =>
      oldDelegate.cor != cor;
}

class _MiniResumo extends StatelessWidget {
  const _MiniResumo({required this.titulo, required this.valor});

  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF0C1219),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _bordaSheet),
        ),
        child: Column(
          children: [
            Text(
              titulo,
              style: const TextStyle(fontSize: 11, color: _textoSuave),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                valor,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
