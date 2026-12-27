import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moveria/features/corrida/corrida_clima_service.dart';

void main() {
  test('usa endpoint publico e recomenda cautela para calor alto', () async {
    Uri? requisitada;
    final service = CorridaClimaService(
      client: MockClient((request) async {
        requisitada = request.url;
        return http.Response(
          jsonEncode({
            'current': {
              'temperature_2m': 31,
              'apparent_temperature': 36,
              'precipitation': 0,
              'wind_speed_10m': 12,
              'uv_index': 9,
            },
          }),
          200,
        );
      }),
    );

    final clima = await service.consultar(latitude: -23.55, longitude: -46.63);

    expect(requisitada?.host, 'api.open-meteo.com');
    expect(clima.temperaturaC, 31);
    expect(clima.sensacaoC, 36);
    expect(clima.recomendacao, contains('calor muito alta'));
    expect(clima.recomendacao, contains('UV muito alto'));
  });

  test('rejeita coordenadas invalidas antes da requisicao', () async {
    final service = CorridaClimaService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );

    expect(
      () => service.consultar(latitude: 100, longitude: 0),
      throwsFormatException,
    );
  });

  test('retorna erro para status HTTP sem sucesso', () async {
    final service = CorridaClimaService(
      client: MockClient((_) async => http.Response('{}', 503)),
    );

    expect(
      () => service.consultar(latitude: 1, longitude: 1),
      throwsFormatException,
    );
  });
}
