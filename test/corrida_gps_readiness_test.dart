import 'package:flutter_test/flutter_test.dart';
import 'package:moveria/features/corrida/corrida_gps_readiness.dart';

void main() {
  test('requires three fresh usable stream samples', () {
    final gate = CorridaGpsReadiness();
    final start = DateTime(2026, 12, 26, 12);

    expect(gate.observar(utilizavel: true, timestamp: start), isFalse);
    expect(
      gate.observar(
        utilizavel: true,
        timestamp: start.add(const Duration(seconds: 1)),
      ),
      isFalse,
    );
    expect(
      gate.observar(
        utilizavel: true,
        timestamp: start.add(const Duration(seconds: 2)),
      ),
      isTrue,
    );
  });

  test('invalid fixes reset the consecutive sample count', () {
    final gate = CorridaGpsReadiness();
    final start = DateTime(2026, 12, 26, 12);
    gate.observar(utilizavel: true, timestamp: start);
    gate.observar(utilizavel: true, timestamp: start.add(const Duration(seconds: 1)));

    expect(
      gate.observar(
        utilizavel: false,
        timestamp: start.add(const Duration(seconds: 2)),
      ),
      isFalse,
    );
    expect(gate.amostrasValidas, 0);
  });

  test('a gap over ten seconds starts a new sequence', () {
    final gate = CorridaGpsReadiness();
    final start = DateTime(2026, 12, 26, 12);
    gate.observar(utilizavel: true, timestamp: start);
    gate.observar(utilizavel: true, timestamp: start.add(const Duration(seconds: 1)));

    expect(
      gate.observar(
        utilizavel: true,
        timestamp: start.add(const Duration(seconds: 12)),
      ),
      isFalse,
    );
    expect(gate.amostrasValidas, 1);
  });
}
