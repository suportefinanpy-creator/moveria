// JSON transforma mapas Dart em texto para armazenar e os reconstrói na leitura.
import 'dart:convert';

// foundation fornece kIsWeb e ValueNotifier para plataforma e atualização reativa da UI.
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
// API SQLite comum para as plataformas nativas.
import 'package:sqflite/sqflite.dart';
// Implementação da API sqflite para banco SQLite no navegador.
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../features/corrida/corrida_config.dart';
import '../features/corrida/corrida_registro_modelos.dart';
import '../features/recuperacao/recuperacao_modelos.dart';
import '../features/treinos/ficha_treino_modelos.dart';
import '../features/treinos/treinos_modelos.dart';

/// Armazenamento privado e local do Moveria. Os dados desta classe ficam no dispositivo.
class MoveriaStore {
  // Construtor privado: telas não criam instâncias separadas do armazenamento.
  MoveriaStore._();

  // Singleton: o app inteiro compartilha a mesma instância e conexão.
  static final MoveriaStore instance = MoveriaStore._();
  // Widgets podem escutar este número e recarregar quando ele aumentar.
  static final ValueNotifier<int> revision = ValueNotifier(0);
  // A conexão é aberta sob demanda no primeiro acesso.
  static Database? _database;
  static Future<Database>? _databaseOpening;

  /// Configura a implementação SQLite da plataforma e abre o banco desde já.
  /// Isso antecipa erros de abertura para o início do app.
  Future<void> initialize() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
    }
    await _db;
  }

  /// Retorna a conexão compartilhada ou cria o banco se ainda não foi aberto.
  /// Na Web, o nome do arquivo fica isolado pela origem do navegador.
  Future<Database> get _db async {
    if (_database != null) return _database!;

    // Compartilha a mesma abertura caso varias telas solicitem o banco juntas.
    final pending = _databaseOpening ??= _abrirDatabase();
    try {
      final db = await pending;
      _database ??= db;
      return _database!;
    } catch (_) {
      if (identical(_databaseOpening, pending)) _databaseOpening = null;
      rethrow;
    }
  }

  Future<Database> _abrirDatabase() async {
    final path = kIsWeb
        ? 'moveria.db'
        : '${await getDatabasesPath()}/moveria.db';
    return openDatabase(
      path,
      version: 2,
      // A tabela guarda a chave, categoria, instante e mapa JSON do registro.
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE registros (
            id TEXT NOT NULL,
            tipo TEXT NOT NULL,
            data INTEGER NOT NULL,
            dados TEXT NOT NULL,
            PRIMARY KEY (tipo, id)
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_registros_tipo_data '
          'ON registros(tipo, data DESC)',
        );
      },
      // Banco v1 preserva os registros e recebe apenas um indice para consultas.
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_registros_tipo_data '
            'ON registros(tipo, data DESC)',
          );
        }
      },
    );
  }

  /// Insere ou substitui um registro da categoria [tipo].
  /// A tabela indexa tipo e data; o conteúdo detalhado fica em JSON na coluna dados.
  /// A chave composta (tipo, id) permite ids iguais em categorias diferentes.
  Future<void> _salvar(
    String tipo,
    String id,
    DateTime data,
    Map<String, Object?> dados,
  ) async {
    // Valores separados do SQL evitam concatenar texto dos dados na consulta.
    // replace sobrescreve a linha com a mesma chave composta.
    await (await _db).insert('registros', {
      'id': id,
      'tipo': tipo,
      // Epoch em milissegundos permite ordenar datas direto no SQLite.
      'data': data.millisecondsSinceEpoch,
      // jsonEncode aceita valores simples, listas e mapas; modelos Dart
      // precisam ser convertidos antes de chegar aqui.
      'dados': jsonEncode(dados),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    revision.value++;
  }

  /// Busca uma categoria do mais novo para o mais antigo e decodifica seu JSON.
  /// whereArgs parametriza o filtro sem concatenar texto no SQL.
  Future<List<Map<String, Object?>>> _listar(
    String tipo, {
    int? limit,
    int offset = 0,
  }) async {
    final rows = await (await _db).query(
      'registros',
      where: 'tipo = ?',
      whereArgs: [tipo],
      orderBy: 'data DESC',
      limit: limit,
      offset: limit == null ? null : offset,
    );
    // Aqui só decodificamos o JSON. Os conversores abaixo sabem quais
    // campos pertencem a cada tipo de registro.
    return rows
        .map(
          (row) => jsonDecode(row['dados']! as String) as Map<String, Object?>,
        )
        .toList();
  }

  /// Exclui pela chave composta tipo + id e avisa a UI para atualizar.
  /// Melhoria: o delete retorna quantas linhas removeu; só incremente revision
  /// quando esse número for maior que zero para evitar refresh sem mudança.
  Future<void> _excluir(String tipo, String id) async {
    final removidas = await (await _db).delete(
      'registros',
      where: 'tipo = ? AND id = ?',
      whereArgs: [tipo, id],
    );
    if (removidas > 0) revision.value++;
  }

  /// Converte uma sessão para um mapa JSON e o entrega ao gravador comum. Datas usam
  /// ISO 8601; listas aninhadas guardam pontos GPS, parciais, voltas e marcadores.
  Future<void> salvarCorrida(SessaoCorrida corrida) =>
      _salvar('corrida', corrida.id, corrida.dataHora, {
        'id': corrida.id,
        'tipo': corrida.tipo.name,
        'dataHora': corrida.dataHora.toIso8601String(),
        'tempoSegundos': corrida.tempoTotal.inSeconds,
        'distanciaKm': corrida.distanciaTotalKm,
        'elevacaoM': corrida.elevacaoAcumuladaM,
        'calorias': corrida.caloriasEstimadas,
        'ocultarInicioEFim': corrida.ocultarInicioEFim,
        'fcMediaBpm': corrida.fcMediaBpm,
        'cadenciaMediaSpm': corrida.cadenciaMediaSpm,
        'passos': corrida.passos,
        'distanciaPlanejadaKm': corrida.distanciaPlanejadaKm,
        'pausaAutomaticaDetectada': corrida.pausaAutomaticaDetectada,
        // Cada ponto vira um mapa; _corridaDoJson reconstrói LatLng e DateTime.
        'pontos': corrida.pontos
            .map(
              (p) => {
                'lat': p.coordenada.latitude,
                'lon': p.coordenada.longitude,
                'altitudeM': p.altitudeM,
                'velocidadeMs': p.velocidadeMs,
                'timestamp': p.timestamp.toIso8601String(),
                'fcBpm': p.fcBpm,
                'cadenciaSpm': p.cadenciaSpm,
              },
            )
            .toList(),
        'parciaisKm': corrida.parciaisKm.map(_parcialParaJson).toList(),
        'parciaisMilha': corrida.parciaisMilha.map(_parcialParaJson).toList(),
        'voltasManuais': corrida.voltasManuais.map(_parcialParaJson).toList(),
        'pontosInteresse': corrida.pontosInteresse
            .map(
              (p) => {
                'id': p.id,
                'tipo': p.tipo.name,
                'lat': p.coordenada.latitude,
                'lon': p.coordenada.longitude,
                'descricao': p.descricao,
                'criadoEm': p.criadoEm.toIso8601String(),
              },
            )
            .toList(),
      });

  /// Carrega e reconstrói todas as sessões de corrida persistidas.
  Future<List<SessaoCorrida>> listarCorridas() async =>
      (await _listar('corrida')).map(_corridaDoJson).toList();

  Future<List<SessaoCorrida>> listarCorridasPaginado({
    required int limite,
    required int offset,
  }) async =>
      (await _listar('corrida', limit: limite, offset: offset))
          .map(_corridaDoJson)
          .toList();
  /// Remove uma corrida pelo id dentro da categoria corrida.
  Future<void> excluirCorrida(String id) => _excluir('corrida', id);

  /// Salva um treino executado, incluindo exercícios e séries aninhados.
  Future<void> salvarTreino(RegistroTreino treino) =>
      _salvar('treino', treino.id, treino.dataHora, {
        'id': treino.id,
        'nome': treino.nome,
        'grupoMuscular': treino.grupoMuscular,
        'dataHora': treino.dataHora.toIso8601String(),
        'duracaoMinutos': treino.duracaoMinutos,
        'intensidade': treino.intensidade,
        'volumeKg': treino.volumeKg,
        'status': treino.status.name,
        'exercicios': treino.exercicios
            .map(
              (e) => {
                'nome': e.nome,
                'tecnica': e.tecnica.name,
                'series': e.series
                    .map(
                      (s) => {
                        'cargaKg': s.cargaKg,
                        'repeticoes': s.repeticoes,
                        'tipo': s.tipo?.name,
                        'rpe': s.rpe,
                        'rir': s.rir,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      });

  /// Converte cada mapa retornado pelo banco em RegistroTreino.
  Future<List<RegistroTreino>> listarTreinos() async =>
      (await _listar('treino')).map(_treinoDoJson).toList();

  Future<List<RegistroTreino>> listarTreinosPaginado({
    required int limite,
    required int offset,
  }) async =>
      (await _listar('treino', limit: limite, offset: offset))
          .map(_treinoDoJson)
          .toList();
  /// Remove um treino executado pelo id.
  Future<void> excluirTreino(String id) => _excluir('treino', id);

  /// Salva uma ficha planejada, separada de um treino já executado.
  /// Como o modelo não tem data, usa o instante em que a ficha foi salva.
  Future<void> salvarFicha(FichaTreino ficha) =>
      _salvar('ficha', ficha.id, DateTime.now(), {
        'id': ficha.id,
        'nome': ficha.nome,
        'grupoPrincipal': ficha.grupoPrincipal,
        'diasSemana': ficha.diasSemana,
        'duracaoEstimadaMin': ficha.duracaoEstimadaMin,
        'intensidadeAlvo': ficha.intensidadeAlvo,
        'observacoes': ficha.observacoes,
        'exercicios': ficha.exercicios
            .map(
              (exercicio) => {
                'id': exercicio.id,
                'nome': exercicio.nome,
                'grupoMuscular': exercicio.grupoMuscular,
                'equipamento': exercicio.equipamento,
                'descansoSegundos': exercicio.descansoSegundos,
                'tecnica': exercicio.tecnica.name,
                'observacoes': exercicio.observacoes,
                'series': exercicio.series
                    .map(
                      (serie) => {
                        'cargaKg': serie.cargaKg,
                        'repeticoes': serie.repeticoes,
                        'tipo': serie.tipo.name,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      });

  /// Reconstrói fichas planejadas a partir dos mapas JSON.
  Future<List<FichaTreino>> listarFichas() async =>
      (await _listar('ficha')).map(_fichaDoJson).toList();

  /// Remove uma ficha planejada pelo id.
  Future<void> excluirFicha(String id) => _excluir('ficha', id);

  /// Persiste uma avaliação de bem-estar com data, sono, fadiga e observação.
  Future<void> salvarCheckIn(RegistroBemEstar item) =>
      _salvar('checkin', item.id, item.data, {
        'id': item.id,
        'data': item.data.toIso8601String(),
        'qualidadeSono': item.qualidadeSono,
        'horasDormidas': item.horasDormidas,
        'nivelFadiga': item.nivelFadiga,
        'nivelEstresse': item.nivelEstresse,
        'disposicaoFisica': item.disposicaoFisica,
        'recuperacaoMuscular': item.recuperacaoMuscular,
        'dorMuscular': item.dorMuscular,
        'fcRepousoBpm': item.fcRepousoBpm,
        'hrvMs': item.hrvMs,
        'observacao': item.observacao,
      });

  /// Lista check-ins do mais recente para o mais antigo.
  Future<List<RegistroBemEstar>> listarCheckIns() async =>
      (await _listar('checkin')).map(_checkInDoJson).toList();
  /// Remove um check-in de bem-estar pelo id.
  Future<void> excluirCheckIn(String id) => _excluir('checkin', id);

  /// Lê o perfil principal; null significa que ainda não há perfil salvo.
  Future<CorridaConfig?> carregarConfigCorrida() async {
    final rows = await _listar('config_corrida');
    if (rows.isEmpty) return null;
    return CorridaConfig.fromJson(Map<String, dynamic>.from(rows.first));
  }

  Future<void> salvarConfigCorrida(CorridaConfig config) =>
      _salvar('config_corrida', 'atual', DateTime.now(), config.toJson());

  /// Lê o perfil principal; null significa que ainda não há perfil salvo.
  Future<Map<String, Object?>?> carregarPerfil() async {
    final perfis = await _listar('perfil');
    return perfis.isEmpty ? null : perfis.first;
  }

  /// Salva sob id fixo principal, substituindo o perfil anterior.
  Future<void> salvarPerfil(Map<String, Object?> perfil) =>
      _salvar('perfil', 'principal', DateTime.now(), perfil);

  /// Salva o resumo atual; o histórico de check-ins fica em outra categoria.
  Future<void> salvarEstadoRecuperacao({
    required int diasConsecutivos,
    required int descansosNaSemana,
  }) => _salvar('recuperacao_estado', 'atual', DateTime.now(), {
    'diasConsecutivos': diasConsecutivos,
    'descansosNaSemana': descansosNaSemana,
  });

  /// Lê o estado atual ou retorna null se nada foi persistido.
  Future<Map<String, int>?> carregarEstadoRecuperacao() async {
    final rows = await _listar('recuperacao_estado');
    if (rows.isEmpty) return null;
    return {
      'diasConsecutivos': rows.first['diasConsecutivos'] as int,
      'descansosNaSemana': rows.first['descansosNaSemana'] as int,
    };
  }

  /// Converte uma parcial para JSON. Durations ficam em segundos inteiros,
  /// portanto frações menores que um segundo não são preservadas.
  static Map<String, Object?> _parcialParaJson(ParcialCorrida p) => {
    'indice': p.indice,
    'unidade': p.unidade,
    'tempoParcial': p.tempoParcial.inSeconds,
    'tempoTotal': p.tempoTotal.inSeconds,
    'distanciaKm': p.distanciaKm,
  };

  /// Conversão inversa; campos ausentes ou casts incorretos causam erro.
  static ParcialCorrida _parcialDoJson(Map<String, dynamic> m) =>
      ParcialCorrida(
        indice: m['indice'] as int,
        unidade: m['unidade'] as String,
        tempoParcial: Duration(seconds: m['tempoParcial'] as int),
        tempoTotal: Duration(seconds: m['tempoTotal'] as int),
        distanciaKm: (m['distanciaKm'] as num).toDouble(),
      );

  /// Reconstrói a corrida. Casts e Enum.byName são estritos: renomear enums
  /// ou campos persistidos pede compatibilidade ou migração do banco.
  static SessaoCorrida _corridaDoJson(Map<String, Object?> raw) {
    final m = Map<String, dynamic>.from(raw);
    return SessaoCorrida(
      id: m['id'] as String,
      tipo: TipoCorrida.values.byName(m['tipo'] as String),
      dataHora: DateTime.parse(m['dataHora'] as String),
      tempoTotal: Duration(seconds: m['tempoSegundos'] as int),
      distanciaTotalKm: (m['distanciaKm'] as num).toDouble(),
      elevacaoAcumuladaM: (m['elevacaoM'] as num).toDouble(),
      caloriasEstimadas: m['calorias'] as int,
      ocultarInicioEFim: m['ocultarInicioEFim'] as bool,
      fcMediaBpm: m['fcMediaBpm'] as int?,
      cadenciaMediaSpm: m['cadenciaMediaSpm'] as int?,
      passos: m['passos'] as int?,
      distanciaPlanejadaKm: (m['distanciaPlanejadaKm'] as num?)?.toDouble(),
      pausaAutomaticaDetectada: m['pausaAutomaticaDetectada'] as bool,
      pontos: (m['pontos'] as List<dynamic>).map((v) {
        final p = Map<String, dynamic>.from(v as Map);
        return PontoRota(
          coordenada: LatLng(
            (p['lat'] as num).toDouble(),
            (p['lon'] as num).toDouble(),
          ),
          altitudeM: (p['altitudeM'] as num).toDouble(),
          velocidadeMs: (p['velocidadeMs'] as num).toDouble(),
          timestamp: DateTime.parse(p['timestamp'] as String),
          fcBpm: p['fcBpm'] as int?,
          cadenciaSpm: p['cadenciaSpm'] as int?,
        );
      }).toList(),
      parciaisKm: (m['parciaisKm'] as List<dynamic>)
          .map((v) => _parcialDoJson(Map<String, dynamic>.from(v as Map)))
          .toList(),
      parciaisMilha: (m['parciaisMilha'] as List<dynamic>)
          .map((v) => _parcialDoJson(Map<String, dynamic>.from(v as Map)))
          .toList(),
      voltasManuais: (m['voltasManuais'] as List<dynamic>)
          .map((v) => _parcialDoJson(Map<String, dynamic>.from(v as Map)))
          .toList(),
      pontosInteresse: (m['pontosInteresse'] as List<dynamic>).map((v) {
        final p = Map<String, dynamic>.from(v as Map);
        return PontoInteresse(
          id: p['id'] as String,
          tipo: TipoPontoMapa.values.byName(p['tipo'] as String),
          coordenada: LatLng(
            (p['lat'] as num).toDouble(),
            (p['lon'] as num).toDouble(),
          ),
          descricao: p['descricao'] as String,
          criadoEm: DateTime.parse(p['criadoEm'] as String),
        );
      }).toList(),
    );
  }

  /// Reconstrói treino e exercícios a partir dos mapas JSON.
  /// Se a técnica faltar em um dado antigo, usa TecnicaExercicio.normal.
  static RegistroTreino _treinoDoJson(Map<String, Object?> raw) {
    final m = Map<String, dynamic>.from(raw);
    return RegistroTreino(
      id: m['id'] as String,
      nome: m['nome'] as String,
      grupoMuscular: m['grupoMuscular'] as String,
      dataHora: DateTime.parse(m['dataHora'] as String),
      duracaoMinutos: m['duracaoMinutos'] as int,
      intensidade: (m['intensidade'] as num).toDouble(),
      volumeKg: (m['volumeKg'] as num).toDouble(),
      status: StatusTreino.values.byName(m['status'] as String),
      exercicios: (m['exercicios'] as List<dynamic>).map((v) {
        final e = Map<String, dynamic>.from(v as Map);
        return ExercicioRealizado(
          nome: e['nome'] as String,
          tecnica: e['tecnica'] is String
              ? TecnicaExercicio.values.byName(e['tecnica'] as String)
              : TecnicaExercicio.normal,
          series: (e['series'] as List<dynamic>).map((s) {
            final serie = Map<String, dynamic>.from(s as Map);
            return SerieRealizada(
              cargaKg: (serie['cargaKg'] as num).toDouble(),
              repeticoes: serie['repeticoes'] as int,
              tipo: serie['tipo'] is String
                  ? TipoSerie.values.byName(serie['tipo'] as String)
                  : null,
              rpe: serie['rpe'] as int?,
              rir: serie['rir'] as int?,
            );
          }).toList(),
        );
      }).toList(),
    );
  }

  /// Reconstrói check-in; campos obrigatórios precisam ter tipos compatíveis.
  static RegistroBemEstar _checkInDoJson(Map<String, Object?> raw) {
    final m = Map<String, dynamic>.from(raw);
    return RegistroBemEstar(
      id: m['id'] as String,
      data: DateTime.parse(m['data'] as String),
      qualidadeSono: m['qualidadeSono'] as int,
      horasDormidas: (m['horasDormidas'] as num).toDouble(),
      nivelFadiga: m['nivelFadiga'] as int,
      nivelEstresse: m['nivelEstresse'] as int,
      disposicaoFisica: m['disposicaoFisica'] as int,
      recuperacaoMuscular: m['recuperacaoMuscular'] as int,
      dorMuscular: m['dorMuscular'] as int,
      fcRepousoBpm: m['fcRepousoBpm'] as int?,
      hrvMs: m['hrvMs'] as int?,
      observacao: m['observacao'] as String,
    );
  }

  /// Reconstrói ficha, exercícios e séries; nomes de enum precisam existir.
  /// cast<int>() também valida que os dias da semana sejam inteiros.
  static FichaTreino _fichaDoJson(Map<String, Object?> raw) {
    final m = Map<String, dynamic>.from(raw);
    return FichaTreino(
      id: m['id'] as String,
      nome: m['nome'] as String,
      grupoPrincipal: m['grupoPrincipal'] as String,
      diasSemana: (m['diasSemana'] as List<dynamic>).cast<int>(),
      duracaoEstimadaMin: m['duracaoEstimadaMin'] as int,
      intensidadeAlvo: (m['intensidadeAlvo'] as num).toDouble(),
      observacoes: m['observacoes'] as String,
      exercicios: (m['exercicios'] as List<dynamic>).map((value) {
        final e = Map<String, dynamic>.from(value as Map);
        return ExercicioFicha(
          id: e['id'] as String,
          nome: e['nome'] as String,
          grupoMuscular: e['grupoMuscular'] as String,
          equipamento: e['equipamento'] as String,
          descansoSegundos: e['descansoSegundos'] as int,
          tecnica: TecnicaExercicio.values.byName(e['tecnica'] as String),
          observacoes: e['observacoes'] as String,
          series: (e['series'] as List<dynamic>).map((value) {
            final s = Map<String, dynamic>.from(value as Map);
            return SerieFicha(
              cargaKg: (s['cargaKg'] as num).toDouble(),
              repeticoes: s['repeticoes'] as int,
              tipo: TipoSerie.values.byName(s['tipo'] as String),
            );
          }).toList(),
        );
      }).toList(),
    );
  }
}
