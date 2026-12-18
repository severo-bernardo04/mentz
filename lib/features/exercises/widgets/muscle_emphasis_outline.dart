import 'package:flutter/material.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

/// Contorno das regiões [muscles] do boneco, para destacar a parte do músculo
/// mais trabalhada sem mudar a cor dele.
///
/// Usa o mesmo desenho SVG do [MuscleMapper] (pacote `muscle_mapper`) e deve
/// ocupar o mesmo espaço, num [Stack], para ficar alinhado. Para trocar
/// músculo, sexo ou vista, use uma [key] diferente.
class MuscleEmphasisOutline extends StatefulWidget {
  final Set<Muscle> muscles;
  final AnatomyGender gender;
  final AnatomyView view;
  final AnatomyAssetProvider provider;
  final Color color;

  const MuscleEmphasisOutline({
    super.key,
    required this.muscles,
    required this.gender,
    required this.view,
    required this.provider,
    required this.color,
  });

  /// Espessura do traço, na escala do desenho (cerca de 1200 de altura).
  static const _strokeWidth = 9;

  static final _viewBox = RegExp(r'viewBox="([^"]+)"');
  static final _pathData = RegExp(r'\sd="([^"]+)"');

  /// Extrai de [svg] só as regiões [muscles], sem preenchimento e com a borda
  /// visível. Retorna null se a vista não tiver nenhuma delas.
  ///
  /// No desenho do pacote, cada região é um grupo `<g id="...">` sem grupos
  /// internos, só com formas `<path>`; por isso basta uma expressão regular.
  static String? outlineSvg(String svg, Set<Muscle> muscles) {
    final viewBox = _viewBox.firstMatch(svg)?.group(1);
    if (viewBox == null) return null;

    final shapes = [
      for (final id in {for (final muscle in muscles) ...muscle.svgIds})
        for (final region in RegExp(
          '<g id="${RegExp.escape(id)}"[^>]*>(.*?)</g>',
          dotAll: true,
        ).allMatches(svg))
          for (final path in _pathData.allMatches(region.group(1)!))
            path.group(1)!,
    ];
    if (shapes.isEmpty) return null;

    // Mantém o viewBox original para alinhar com o boneco
    return [
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="$viewBox">',
      for (final shape in shapes)
        '<path d="$shape" fill="none" stroke="#000000" '
            'stroke-width="$_strokeWidth" stroke-linejoin="round"/>',
      '</svg>',
    ].join();
  }

  @override
  State<MuscleEmphasisOutline> createState() => _MuscleEmphasisOutlineState();
}

class _MuscleEmphasisOutlineState extends State<MuscleEmphasisOutline> {
  late final Future<String?> _outline = _load();

  Future<String?> _load() async => MuscleEmphasisOutline.outlineSvg(
    await widget.provider.getAnatomySvgRawString(widget.gender, widget.view),
    widget.muscles,
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _outline,
      builder: (context, snapshot) {
        // Sem o contorno (carregando, falha ou outra vista), o boneco basta
        final svg = snapshot.data;
        if (svg == null) return const SizedBox.shrink();

        return IgnorePointer(
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn),
            child: widget.provider.buildSvgWidget(svg),
          ),
        );
      },
    );
  }
}
