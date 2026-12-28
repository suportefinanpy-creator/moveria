import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../theme/moveria_design.dart';
import 'recuperacao_modelos.dart';

const Color _moveriaBorda = Color(0xFF2B3946);
const Color _moveriaTextoSuave = Color(0xFFA0ADB9);
const Color _moveriaLima = Color(0xFF70D8CB);

const List<String> _habitosDisponiveis = [
  'Hidratação OK',
  'Alongamento / Mobilidade',
  'Proteína atingida',
  'Álcool / Noite ruim',
];

Future<RegistroBemEstar?> abrirCheckInBemEstar(
  BuildContext context, {
  RegistroBemEstar? registroExistente,
}) {
  return showFSheet<RegistroBemEstar>(
    context: context,
    side: FLayout.btt,
    mainAxisMaxRatio: null,
    useSafeArea: true,
    builder: (_) =>
        _CheckInBemEstarSheet(registroExistente: registroExistente),
  );
}

class _CheckInBemEstarSheet extends StatefulWidget {
  const _CheckInBemEstarSheet({this.registroExistente});

  final RegistroBemEstar? registroExistente;

  @override
  State<_CheckInBemEstarSheet> createState() => _CheckInBemEstarSheetState();
}

class _CheckInBemEstarSheetState extends State<_CheckInBemEstarSheet> {
  late double _horasDormidas;
  late int _qualidadeSono;
  late int _fadiga;
  late int _estresse;
  late int _disposicao;
  late int _recuperacaoMuscular;
  late int _dorMuscular;
  late Set<String> _habitosSelecionados;

  late final TextEditingController _fcCtrl;
  late final TextEditingController _hrvCtrl;
  late final TextEditingController _obsCtrl;

  @override
  void initState() {
    super.initState();
    final existente = widget.registroExistente;
    _horasDormidas = existente?.horasDormidas ?? 7.0;
    _qualidadeSono = existente?.qualidadeSono ?? 4;
    _fadiga = existente?.nivelFadiga ?? 2;
    _estresse = existente?.nivelEstresse ?? 2;
    _disposicao = existente?.disposicaoFisica ?? 4;
    _recuperacaoMuscular = existente?.recuperacaoMuscular ?? 4;
    _dorMuscular = existente?.dorMuscular ?? 2;

    _fcCtrl = TextEditingController(
      text: existente?.fcRepousoBpm?.toString() ?? '',
    );
    _hrvCtrl = TextEditingController(text: existente?.hrvMs?.toString() ?? '');

    // Extrai hábitos salvos anteriormente na observação (se estiver editando)
    final obsBruta = existente?.observacao ?? '';
    _habitosSelecionados = {};
    String obsLimpa = obsBruta;

    final match = RegExp(r'\[Hábitos:\s*(.*?)\]').firstMatch(obsBruta);
    if (match != null) {
      final itens = match
          .group(1)!
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty);
      _habitosSelecionados.addAll(itens);
      obsLimpa = obsBruta.replaceFirst(match.group(0)!, '').trim();
    }

    _obsCtrl = TextEditingController(text: obsLimpa);
  }

  @override
  void dispose() {
    _fcCtrl.dispose();
    _hrvCtrl.dispose();
    _obsCtrl.dispose();
    super.dispose();
  }

  void _salvar() {
    final existente = widget.registroExistente;
    final textoObs = _obsCtrl.text.trim();
    final blocoHabitos = _habitosSelecionados.isNotEmpty
        ? '[Hábitos: ${_habitosSelecionados.join(', ')}]'
        : '';

    final observacaoFinal = [
      if (blocoHabitos.isNotEmpty) blocoHabitos,
      if (textoObs.isNotEmpty) textoObs,
    ].join(' ');

    final registro = RegistroBemEstar(
      id: existente?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      data: existente?.data ?? DateTime.now(),
      qualidadeSono: _qualidadeSono,
      horasDormidas: _horasDormidas,
      nivelFadiga: _fadiga,
      nivelEstresse: _estresse,
      disposicaoFisica: _disposicao,
      recuperacaoMuscular: _recuperacaoMuscular,
      dorMuscular: _dorMuscular,
      fcRepousoBpm: int.tryParse(_fcCtrl.text.trim()),
      hrvMs: int.tryParse(_hrvCtrl.text.trim()),
      observacao: observacaoFinal,
    );
    Navigator.pop(context, registro);
  }

  Widget _sliderItem({
    required String titulo,
    required int valor,
    required ValueChanged<int> onChanged,
    Color corAtiva = _moveriaLima,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            Text(
              '$valor / 5',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: corAtiva,
              ),
            ),
          ],
        ),
        MoveriaSlider(
          value: valor.toDouble(),
          min: 1,
          max: 5,
          divisions: 4,
          onChanged: (v) => onChanged(v.round()),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final editando = widget.registroExistente != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _moveriaBorda,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              editando
                  ? 'Atualizar check-in de hoje'
                  : 'Check-in diário de bem-estar',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Responda rápido para ajustar a intensidade ideal de hoje.',
              style: TextStyle(fontSize: 12, color: _moveriaTextoSuave),
            ),
            const SizedBox(height: 16),

            // Horas dormidas
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Horas dormidas',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                Text(
                  '${_horasDormidas.toStringAsFixed(1)} h',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.lightBlueAccent,
                  ),
                ),
              ],
            ),
            MoveriaSlider(
              value: _horasDormidas,
              min: 2,
              max: 12,
              divisions: 20,
              onChanged: (v) => setState(() => _horasDormidas = v),
            ),

            _sliderItem(
              titulo: 'Qualidade do sono',
              valor: _qualidadeSono,
              onChanged: (v) => setState(() => _qualidadeSono = v),
              corAtiva: Colors.lightBlueAccent,
            ),
            _sliderItem(
              titulo: 'Disposição física',
              valor: _disposicao,
              onChanged: (v) => setState(() => _disposicao = v),
            ),
            _sliderItem(
              titulo: 'Percepção de recuperação muscular',
              valor: _recuperacaoMuscular,
              onChanged: (v) => setState(() => _recuperacaoMuscular = v),
            ),
            _sliderItem(
              titulo: 'Nível de fadiga',
              valor: _fadiga,
              onChanged: (v) => setState(() => _fadiga = v),
              corAtiva: Colors.orangeAccent,
            ),
            _sliderItem(
              titulo: 'Nível de estresse',
              valor: _estresse,
              onChanged: (v) => setState(() => _estresse = v),
              corAtiva: Colors.orangeAccent,
            ),
            _sliderItem(
              titulo: 'Dor muscular relatada',
              valor: _dorMuscular,
              onChanged: (v) => setState(() => _dorMuscular = v),
              corAtiva: Colors.redAccent,
            ),
            const SizedBox(height: 10),

            // Checklist rápido de hábitos
            const Text(
              'Hábitos recentes (opcional)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _moveriaTextoSuave,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _habitosDisponiveis.map((habito) {
                final ativo = _habitosSelecionados.contains(habito);
                final negativo = habito.contains('Álcool');
                final corChip = negativo ? Colors.orangeAccent : _moveriaLima;

                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (ativo) {
                        _habitosSelecionados.remove(habito);
                      } else {
                        _habitosSelecionados.add(habito);
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: ativo
                          ? corChip.withValues(alpha: 0.18)
                          : const Color(0xFF151E28),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: ativo ? corChip : _moveriaBorda,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          ativo
                              ? FLucideIcons.check
                              : FLucideIcons.plus,
                          size: 13,
                          color: ativo ? corChip : _moveriaTextoSuave,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          habito,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: ativo ? Colors.white : _moveriaTextoSuave,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // FC de repouso e HRV (opcionais)
            Row(
              children: [
                Expanded(
                  child: FTextField(
                    control: .managed(controller: _fcCtrl),
                    label: const Text('FC repouso (bpm)'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FTextField(
                    control: .managed(controller: _hrvCtrl),
                    label: const Text('HRV (ms)'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FTextField(
              control: .managed(controller: _obsCtrl),
              label: const Text('Observações (opcional)'),
              maxLines: 2,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FButton(
                variant: .primary,
                onPress: _salvar,
                child: Text(
                  editando ? 'Atualizar check-in' : 'Salvar check-in',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
