import 'package:flutter_test/flutter_test.dart';
import 'package:moveria/features/recuperacao/recuperacao_modelos.dart';

RegistroBemEstar _registro({
  int sono = 5,
  double horas = 8,
  int fadiga = 1,
  int estresse = 1,
  int disposicao = 5,
  int recuperacao = 5,
  int dor = 1,
}) => RegistroBemEstar(
  id: 'teste',
  data: DateTime(2026, 1, 1),
  qualidadeSono: sono,
  horasDormidas: horas,
  nivelFadiga: fadiga,
  nivelEstresse: estresse,
  disposicaoFisica: disposicao,
  recuperacaoMuscular: recuperacao,
  dorMuscular: dor,
);

void main() {
  test('score maximo mostra os sete fatores e soma 100 pontos', () {
    final registro = _registro();

    expect(registro.scoreRecuperacao, 100);
    expect(registro.fatoresScore, hasLength(7));
    expect(
      registro.fatoresScore.fold<double>(0, (soma, fator) => soma + fator.maximo),
      100,
    );
  });

  test('score e soma dos fatores arredondada e limitada a 0..100', () {
    final registro = _registro(
      sono: 3,
      horas: 6,
      fadiga: 3,
      estresse: 2,
      disposicao: 4,
      recuperacao: 3,
      dor: 2,
    );
    final soma = registro.fatoresScore.fold<double>(
      0,
      (total, fator) => total + fator.pontos,
    );

    expect(registro.scoreRecuperacao, soma.round());
    expect(registro.scoreRecuperacao, 69);
    expect(registro.fatoresScore.every((fator) => fator.proporcao >= 0), isTrue);
    expect(registro.fatoresScore.every((fator) => fator.proporcao <= 1), isTrue);
  });
}
