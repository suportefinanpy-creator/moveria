import 'package:flutter_test/flutter_test.dart';
import 'package:moveria/features/corrida/corrida_qualidade_gps.dart';

void main() {
  test('sem amostras nao estima qualidade', () {
    final r = CorridaQualidadeGps.avaliar(recebidas: 0, descartadas: 0, lacunas: 0);
    expect(r.rotulo, 'Sem dados');
    expect(r.pontuacao, 0);
  });

  test('stream limpo recebe qualidade maxima', () {
    final r = CorridaQualidadeGps.avaliar(recebidas: 100, descartadas: 0, lacunas: 0);
    expect(r.rotulo, 'Boa');
    expect(r.pontuacao, 100);
  });

  test('descartes e lacunas reduzem a qualidade', () {
    final r = CorridaQualidadeGps.avaliar(recebidas: 20, descartadas: 10, lacunas: 2);
    expect(r.rotulo, 'Fraca');
    expect(r.pontuacao, 49);
  });

  test('resultado permanece limitado a zero', () {
    final r = CorridaQualidadeGps.avaliar(recebidas: 1, descartadas: 9, lacunas: 100);
    expect(r.pontuacao, 0);
  });
}
