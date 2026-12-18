import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mentz/features/training_history/widgets/executed_exercise_card.dart';
import 'package:mentz/features/workout_session/widgets/session_exercise_card.dart';
import 'package:mentz/models/profile_models.dart';
import 'package:mentz/services/training_history_service.dart';

void main() {
  const tBar = EquipmentVariant(id: 't-bar', name: 'Cavalinho');
  const machine = EquipmentVariant(id: 'machine', name: 'Serrote');
  final row = Exercise(
    id: 'remada',
    name: 'Remada',
    lateralities: const [Laterality.bilateral, Laterality.unilateral],
    equipmentVariants: const [tBar, machine],
  );
  final planned = WorkoutExercise(
    exercise: row,
    plannedSets: const [
      PlannedSet(type: SetType.warmup, minReps: 10, maxReps: 12),
      PlannedSet(minReps: 8, maxReps: 10),
    ],
  );

  /// Mostra o cartão do treino numa tela de celular e devolve o exercício atual.
  Future<ExecutedExercise Function()> pumpCard(
    WidgetTester tester,
    Exercise exercise, {
    List<ExecutedSet> previousSets = const [],
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var current = ExecutedExercise.fromPlanned(
      WorkoutExercise(exercise: exercise, plannedSets: planned.plannedSets),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SessionExerciseCard(
              index: 0,
              executed: current,
              catalogExercise: exercise,
              previousSets: previousSets,
              onChanged: (value) => setState(() => current = value),
            ),
          ),
        ),
      ),
    );
    return () => current;
  }

  test('o treino começa marcado com o modo e o equipamento habituais', () {
    final started = ExecutedExercise.fromPlanned(planned);

    expect(started.equipment?.id, 't-bar');
    expect(started.sets.map((s) => s.laterality), everyElement(Laterality.bilateral));
  });

  test('exercício sem escolha não recebe marca', () {
    final started = ExecutedExercise.fromPlanned(
      WorkoutExercise(exercise: Exercise(id: 'supino', name: 'Supino')),
    );

    expect(started.equipment, isNull);
    expect(started.sets.map((s) => s.laterality), everyElement(isNull));
  });

  testWidgets('escolhe o equipamento e o modo do exercício', (tester) async {
    final current = await pumpCard(tester, row);

    await tester.tap(find.byKey(const Key('equipment_0_machine')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('laterality_0_unilateral')));
    await tester.pump();

    expect(current().equipment?.id, 'machine');
    expect(
      current().sets.map((s) => s.laterality),
      everyElement(Laterality.unilateral),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('uma série pode ter modo diferente das outras', (tester) async {
    final current = await pumpCard(tester, row);

    await tester.tap(find.byKey(const Key('mode_0_2')));
    await tester.pump();

    expect(current().sets.map((s) => s.laterality), [
      Laterality.bilateral,
      Laterality.unilateral,
    ]);
    // Com modos misturados, nenhum aparece marcado para o exercício todo
    final chips = tester.widgetList<ChoiceChip>(
      find.byWidgetPredicate(
        (w) => w is ChoiceChip && '${w.key}'.contains('laterality_'),
      ),
    );
    expect(chips.map((c) => c.selected), everyElement(isFalse));
  });

  testWidgets('a dica de carga não vem de uma série em outro modo', (tester) async {
    await pumpCard(
      tester,
      row,
      previousSets: const [
        ExecutedSet(setNumber: 1, loadKg: 60, reps: 5),
        ExecutedSet(
          setNumber: 2,
          loadKg: 35,
          reps: 10,
          laterality: Laterality.unilateral,
        ),
      ],
    );

    expect(find.text('60'), findsOneWidget);
    expect(find.text('35'), findsNothing);
  });

  testWidgets('sem escolha no catálogo, o cartão não muda', (tester) async {
    await pumpCard(tester, Exercise(id: 'supino', name: 'Supino'));

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Modo'), findsNothing);
  });

  testWidgets('o histórico mostra o equipamento e o modo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ExecutedExerciseCard(
            index: 1,
            exercise: ExecutedExercise(
              name: 'Remada',
              equipment: machine,
              sets: [
                ExecutedSet(
                  setNumber: 1,
                  loadKg: 50,
                  reps: 10,
                  laterality: Laterality.unilateral,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Serrote'), findsOneWidget);
    expect(find.text('Unilateral'), findsOneWidget);
  });

  test('a referência de carga só usa treinos comparáveis', () {
    final history = TrainingHistoryService();
    addTearDown(history.clearForTest);
    CompletedWorkout on(int day, EquipmentVariant equipment, double load) =>
        CompletedWorkout(
          DateTime(2026, 11, day),
          'A',
          50,
          id: 's$day',
          executedExercises: [
            ExecutedExercise(
              exerciseId: 'remada',
              name: 'Remada',
              equipment: equipment,
              sets: [ExecutedSet(setNumber: 1, loadKg: load, reps: 10)],
            ),
          ],
        );
    history.setSessionsForTest([on(9, machine, 100), on(2, tBar, 48)]);

    final sets = history.previousSetsFor(
      'remada',
      matches: (e) => e.equipment?.id == 't-bar',
    );

    expect(sets.single.loadKg, 48);
  });
}
