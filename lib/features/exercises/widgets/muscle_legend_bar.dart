import 'package:flutter/material.dart';
import 'muscle_anatomy_painter.dart';

/// Barra de legenda anatômica obrigatória conforme a especificação do Mentz:
/// - Vermelho: músculo principal
/// - Laranja: músculo de alta ativação
/// - Amarelo: músculo secundário
///
/// Com [showEmphasis], explica também o contorno da parte mais trabalhada.
class MuscleLegendBar extends StatelessWidget {
  final bool showEmphasis;

  const MuscleLegendBar({super.key, this.showEmphasis = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withAlpha(90),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withAlpha(80)),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _LegendItem(
            color: MuscleRole.primary.color,
            label: 'Músculo Principal',
          ),
          _LegendItem(
            color: MuscleRole.highActivation.color,
            label: 'Alta Ativação',
          ),
          _LegendItem(
            color: MuscleRole.secondary.color,
            label: 'Músculo Secundário',
          ),
          if (showEmphasis)
            _LegendItem(
              color: cs.onSurface,
              label: 'Ênfase (contorno)',
              outlined: true,
            ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  /// Mostra só o contorno do círculo, sem preenchimento.
  final bool outlined;

  const _LegendItem({
    required this.color,
    required this.label,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: outlined ? null : color,
            shape: BoxShape.circle,
            border: outlined ? Border.all(color: color, width: 2) : null,
            boxShadow: [
              if (!outlined)
                BoxShadow(
                  color: color.withAlpha(100),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
