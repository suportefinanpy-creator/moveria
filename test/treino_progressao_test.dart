import 'package:flutter_test/flutter_test.dart';
import 'package:moveria/features/treinos/treinos_modelos.dart';

void main() {
  test('recomenda aumento pequeno quando RIR foi pelo menos dois', () {
    expect(sugerirProgressaoCarga(60, 2), 61.5);
    expect(sugerirProgressaoCarga(40, 4), 41.0);
  });

  test('nao recomenda aumento sem margem registrada', () {
    expect(sugerirProgressaoCarga(60, null), isNull);
    expect(sugerirProgressaoCarga(60, 1), isNull);
    expect(sugerirProgressaoCarga(0, 4), isNull);
  });

  test('sinaliza reducao de volume apos treino recente de RPE alto', () {
    final agora = DateTime(2026, 12, 26);
    final treino = RegistroTreino(
      id: 'rpe-alto',
      nome: 'Forca',
      grupoMuscular: 'Superior',
      dataHora: agora.subtract(const Duration(days: 2)),
      duracaoMinutos: 50,
      intensidade: 9,
      volumeKg: 4000,
      status: StatusTreino.concluido,
    );

    expect(sugerirReducaoVolumePorFadiga(treino, agora), isTrue);
    expect(
      sugerirReducaoVolumePorFadiga(
        treino,
        agora.add(const Duration(days: 2)),
      ),
      isFalse,
    );
  });
}
