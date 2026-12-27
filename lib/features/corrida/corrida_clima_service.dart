import 'dart:convert';

import 'package:http/http.dart' as http;

class ClimaCorrida {
  const ClimaCorrida({
    required this.temperaturaC,
    required this.sensacaoC,
    required this.ventoKmh,
    required this.precipitacaoMm,
    required this.indiceUv,
  });

  final double temperaturaC;
  final double sensacaoC;
  final double ventoKmh;
  final double precipitacaoMm;
  final double indiceUv;

  String get recomendacao {
    final avisos = <String>[];
    if (sensacaoC >= 35) {
      avisos.add(
        'Sensacao de calor muito alta. Reavalie duracao e intensidade e escolha um horario mais fresco.',
      );
    } else if (sensacaoC >= 32) {
      avisos.add(
        'Calor elevado. Mantenha esforco confortavel, hidrate-se e evite o sol mais forte.',
      );
    }
    if (indiceUv >= 8) {
      avisos.add('Indice UV muito alto. Prefira sombra e protecao solar.');
    }
    if (precipitacaoMm >= 1) {
      avisos.add('Ha precipitacao no local. Considere piso escorregadio.');
    }
    if (ventoKmh >= 35) {
      avisos.add('Vento forte pode alterar o esforco e o ritmo.');
    }
    return avisos.isEmpty
        ? 'Sem alerta forte de calor ou tempo neste momento.'
        : avisos.join(' ');
  }
}

class CorridaClimaService {
  CorridaClimaService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  Future<ClimaCorrida> consultar({
    required double latitude,
    required double longitude,
  }) async {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const FormatException('Coordenadas invalidas para consulta do clima.');
    }

    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toStringAsFixed(5),
      'longitude': longitude.toStringAsFixed(5),
      'current':
          'temperature_2m,apparent_temperature,precipitation,wind_speed_10m,uv_index',
      'timezone': 'auto',
      'forecast_days': '1',
    });
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw FormatException(
        'Servico de clima respondeu ' + response.statusCode.toString() + '.',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['current'] is! Map<String, dynamic>) {
      throw const FormatException('Resposta de clima em formato invalido.');
    }
    final current = decoded['current'] as Map<String, dynamic>;
    double value(String key, {double? fallback}) {
      final raw = current[key];
      if (raw is num && raw.isFinite) return raw.toDouble();
      if (fallback != null) return fallback;
      throw FormatException('Campo de clima ausente: ' + key + '.');
    }

    final temperatura = value('temperature_2m');
    return ClimaCorrida(
      temperaturaC: temperatura,
      sensacaoC: value('apparent_temperature', fallback: temperatura),
      precipitacaoMm: value('precipitation', fallback: 0),
      ventoKmh: value('wind_speed_10m', fallback: 0),
      indiceUv: value('uv_index', fallback: 0),
    );
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
