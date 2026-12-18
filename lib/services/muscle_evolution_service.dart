import '../models/profile_models.dart';
import 'muscle_analysis_service.dart';

/// Evolução em uma data: variação percentual em relação ao ponto de partida.
class EvolutionPoint {
  final DateTime date;

  /// Ex: 12.5 significa 12,5% acima do primeiro treino; negativo é queda.
  final double percent;

  const EvolutionPoint(this.date, this.percent);
}

/// Evolução de uma planilha ao longo do tempo: visão geral e por grupamento.
class MuscleEvolution {
  /// Média das evoluções de todos os grupamentos, treino a treino.
  final List<EvolutionPoint> overall;

  /// Evolução de cada grupamento, treino a treino.
  final Map<String, List<EvolutionPoint>> byGroup;

  const MuscleEvolution({this.overall = const [], this.byGroup = const {}});

  /// Grupamentos com dados, em ordem alfabética.
  List<String> get groups => byGroup.keys.toList()..sort();

  /// Há pontos suficientes para desenhar uma linha.
  bool get hasData => overall.length >= 2;
}

/// Calcula a evolução muscular pela 1RM estimada. Não guarda estado nem
/// acessa o Firestore.
///
/// Regras:
/// - 1RM de uma série = carga × (1 + repetições / 30); com 1 repetição, é a
///   própria carga;
/// - só séries de Trabalho entram; em drop set, conta só a primeira etapa;
/// - séries com peso do corpo (BW) ficam de fora por enquanto, até ser
///   definido como estimar a carga delas;
/// - a evolução de um exercício é a variação da melhor 1RM do treino em
///   relação à do primeiro treino em que ele apareceu;
/// - cada modo (unilateral/bilateral) e cada equipamento têm pontos de partida
///   separados, porque as cargas não são comparáveis. Uma combinação que estreia
///   depois de outra parte da evolução atual do exercício, e não de 0%, para a
///   troca não parecer queda nem salto. O exercício continua contando uma vez
///   só, com o valor da última combinação feita;
/// - a evolução de um grupamento é a média das evoluções dos exercícios que
///   o trabalham, cada uma multiplicada (ponderada) pela pontuação do
///   músculo no exercício (3, 2 ou 1);
/// - a visão geral é a média das evoluções de todos os grupamentos;
/// - só entram sessões da planilha informada.
abstract final class MuscleEvolutionService {
  /// 1RM estimada de uma série. Retorna 0 sem carga ou sem repetições.
  static double oneRepMax(double loadKg, double reps) {
    if (loadKg <= 0 || reps <= 0) return 0;
    if (reps == 1) return loadKg;
    return loadKg * (1 + reps / 30);
  }

  /// Melhor 1RM do exercício no treino, entre as séries de Trabalho com
  /// carga. É null se nenhuma série entra no cálculo.
  static double? bestOneRepMax(ExecutedExercise exercise) =>
      _bestSet(exercise)?.oneRepMax;

  /// Melhor série de Trabalho com carga: a 1RM e o modo em que foi feita.
  static ({double oneRepMax, Laterality? laterality})? _bestSet(
    ExecutedExercise exercise,
  ) {
    ({double oneRepMax, Laterality? laterality})? best;
    for (final set in exercise.sets) {
      if (set.type != SetType.working || set.bodyWeight) continue;

      // loadKg e reps são os da primeira etapa, mesmo em drop set
      final value = oneRepMax(set.loadKg, set.reps);
      if (value > 0 && (best == null || value > best.oneRepMax)) {
        best = (oneRepMax: value, laterality: set.laterality);
      }
    }
    return best;
  }

  /// Evolução da planilha [chartId] a partir das [sessions]. [findExercise]
  /// busca o exercício no catálogo, de onde vêm os papéis dos músculos.
  static MuscleEvolution evolutionOf(
    String chartId,
    List<CompletedWorkout> sessions, {
    required ExerciseLookup findExercise,
  }) {
    final ordered = sessions.where((s) => s.chartId == chartId).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    // 1RM de partida de cada exercício em cada modo e equipamento
    final baseline = <(String, Laterality?, String?), double>{};
    // Por exercício: evolução mais recente e pesos por grupo
    final current = <String, double>{};
    final weights = <String, Map<String, int>>{};

    final overall = <EvolutionPoint>[];
    final byGroup = <String, List<EvolutionPoint>>{};

    for (final session in ordered) {
      for (final exercise in session.executedExercises) {
        final best = _bestSet(exercise);
        if (best == null) continue;

        final key = exercise.exerciseId ?? exercise.name;
        // Sem modo ou equipamento informado, valem os habituais do catálogo
        final id = exercise.exerciseId;
        final catalog = id == null ? null : findExercise(id);
        final mode = best.laterality ?? catalog?.usualLaterality;
        final equipment = exercise.equipment ?? catalog?.usualEquipment;
        // Na estreia da combinação, a partida é ajustada para que ela comece na
        // evolução atual do exercício (0% se for a primeira vez de todas)
        final start = baseline.putIfAbsent(
          (key, mode, equipment?.id),
          () => best.oneRepMax / (1 + (current[key] ?? 0) / 100),
        );
        current[key] = (best.oneRepMax / start - 1) * 100;
        weights.putIfAbsent(key, () => _groupWeights(exercise, findExercise));
      }
      if (current.isEmpty) continue;

      // Média ponderada por grupamento, com a evolução mais recente de cada
      // exercício (um exercício não treinado hoje mantém o último valor)
      final weightedSum = <String, double>{};
      final weightTotal = <String, int>{};
      current.forEach((key, percent) {
        weights[key]!.forEach((group, points) {
          weightedSum[group] = (weightedSum[group] ?? 0) + percent * points;
          weightTotal[group] = (weightTotal[group] ?? 0) + points;
        });
      });
      if (weightTotal.isEmpty) continue;

      var sum = 0.0;
      weightTotal.forEach((group, total) {
        final percent = weightedSum[group]! / total;
        sum += percent;
        _addPoint(byGroup.putIfAbsent(group, () => []), session.date, percent);
      });
      _addPoint(overall, session.date, sum / weightTotal.length);
    }

    return MuscleEvolution(overall: overall, byGroup: byGroup);
  }

  /// Pontos de cada grupamento no exercício (somando os músculos do grupo).
  /// Se o exercício saiu do catálogo, usa o músculo guardado na sessão.
  static Map<String, int> _groupWeights(
    ExecutedExercise executed,
    ExerciseLookup findExercise,
  ) {
    final id = executed.exerciseId;
    final exercise =
        (id == null ? null : findExercise(id)) ??
        Exercise(name: executed.name, muscle: executed.muscle);

    final result = <String, int>{};
    for (final c in MuscleAnalysisService.contributionsOf(exercise)) {
      result[c.group] = (result[c.group] ?? 0) + c.points;
    }
    return result;
  }

  /// Acrescenta o ponto; dois treinos no mesmo dia viram um ponto só.
  static void _addPoint(List<EvolutionPoint> points, DateTime date, double percent) {
    final point = EvolutionPoint(date, percent);
    if (points.isNotEmpty && _sameDay(points.last.date, date)) {
      points[points.length - 1] = point;
    } else {
      points.add(point);
    }
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
