import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mentz/features/exercises/widgets/muscle_emphasis_outline.dart';
import 'package:mentz/widgets/muscle_body_map.dart';
import 'package:mentz/features/workout_session/widgets/muscle_score_list.dart';
import 'package:mentz/models/profile_models.dart';
import 'package:mentz/services/muscle_analysis_service.dart';
import 'package:mentz/services/settings_service.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

void main() {
  MuscleContribution primary(String muscle) => MuscleContribution(
        exerciseName: 'Exercício',
        muscle: muscle,
        group: MuscleAnalysisService.groupOf(muscle),
        role: MuscleRole.primary,
      );

  // Peito com 6 pontos, Tríceps com 3
  final scores = [
    MuscleScore('Peito', [primary('Peitoral maior'), primary('Peitoral maior')]),
    MuscleScore('Tríceps', [primary('Tríceps')]),
  ];

  group('Grupamentos no boneco', () {
    test('todo grupamento conhecido tem região no boneco', () {
      for (final group in MuscleAnalysisService.knownGroups) {
        expect(
          MuscleMapperGroups.musclesOf(group),
          isNotEmpty,
          reason: '$group não tem região no boneco',
        );
      }
    });

    test('lombar fica em Costas e trapézio separado', () {
      expect(MuscleMapperGroups.groupOf(Muscle.lowerBack), 'Costas');
      expect(MuscleMapperGroups.groupOf(Muscle.lats), 'Costas');
      expect(MuscleMapperGroups.groupOf(Muscle.upperTrapezius), 'Trapézio');
    });

    test('adutores acendem a região da virilha do boneco', () {
      expect(MuscleMapperGroups.musclesOfName('Adutores'), {Muscle.groin});
      expect(MuscleMapperGroups.groupOf(Muscle.groin), 'Adutores');
    });

    test('regiões sem grupamento no app não respondem ao toque', () {
      expect(MuscleMapperGroups.groupOf(Muscle.neck), isNull);
      expect(MuscleMapperGroups.groupOf(Muscle.tibialis), isNull);
    });

    test('o mais pontuado fica com cor cheia e os outros proporcionais', () {
      final intensities = MuscleMapperGroups.intensitiesOf(scores);

      expect(intensities[Muscle.upperPectoralis], 1.0);
      // 0,25 + 0,75 × (3 / 6)
      expect(intensities[Muscle.longHeadTriceps], closeTo(0.625, 0.001));
      expect(intensities.containsKey(Muscle.lats), isFalse);
    });

    test('nomes específicos acendem só a parte certa do músculo', () {
      expect(
        MuscleMapperGroups.musclesOfName('Deltoide posterior'),
        {Muscle.posteriorDeltoid},
      );
      expect(MuscleMapperGroups.musclesOfName('Grande dorsal'), {Muscle.lats});
      // Sem nome específico, acende o grupamento inteiro
      expect(
        MuscleMapperGroups.musclesOfName('Tríceps'),
        MuscleGroup.triceps.subMuscles,
      );
    });

    test('no exercício, cada região fica com o papel mais forte', () {
      final bench = Exercise(
        id: 'supino',
        name: 'Supino reto',
        muscle: 'Peito',
        primaryMuscle: 'Peitoral maior',
        highActivationMuscles: ['Tríceps', 'Deltoide anterior'],
        // O peitoral aparece de novo como secundário: vale o principal
        secondaryMuscles: ['Peitoral superior', 'Core'],
      );

      final roles = MuscleMapperGroups.rolesOf(bench);

      expect(roles[Muscle.upperPectoralis], MuscleRole.primary);
      expect(roles[Muscle.longHeadTriceps], MuscleRole.highActivation);
      expect(roles[Muscle.anteriorDeltoid], MuscleRole.highActivation);
      expect(roles.containsKey(Muscle.posteriorDeltoid), isFalse);
      expect(roles[Muscle.upperAbdominals], MuscleRole.secondary);
    });

    test('a ênfase destaca uma parte sem tirar o resto do peitoral', () {
      final incline = Exercise(
        name: 'Supino inclinado',
        primaryMuscle: 'Peitoral maior (ênfase superior)',
      );
      final dips = Exercise(
        name: 'Paralelas',
        primaryMuscle: 'Tríceps',
        highActivationMuscles: ['Peitoral maior (ênfase inferior)'],
      );

      final roles = MuscleMapperGroups.rolesOf(incline);
      expect(roles[Muscle.upperPectoralis], MuscleRole.primary);
      expect(roles[Muscle.midLowerPectoralis], MuscleRole.primary);
      expect(MuscleMapperGroups.emphasisOf(incline), {Muscle.upperPectoralis});
      expect(MuscleMapperGroups.emphasisOf(dips), {Muscle.midLowerPectoralis});
      expect(
        MuscleMapperGroups.emphasisOf(
          Exercise(name: 'Supino reto', primaryMuscle: 'Peitoral maior'),
        ),
        isEmpty,
      );
    });

    test('o contorno traz só a região com ênfase, sem preenchimento', () {
      const svg =
          '<svg viewBox="0 0 10 20"><g id="upper-pectoralis">'
          '<path d="M0,0L1,1Z" fill="currentColor"/></g>'
          '<g id="neck"><path d="M2,2L3,3Z"/></g></svg>';

      final outline = MuscleEmphasisOutline.outlineSvg(svg, {
        Muscle.upperPectoralis,
      })!;

      expect(outline, contains('viewBox="0 0 10 20"'));
      expect(outline, contains('fill="none"'));
      expect(outline, isNot(contains('neck')));
      // Vista sem a região (ex: costas): nada a desenhar
      expect(
        MuscleEmphasisOutline.outlineSvg(svg, {Muscle.midLowerPectoralis}),
        isNull,
      );
    });

    testWidgets('os desenhos do pacote têm as regiões do peitoral', (
      tester,
    ) async {
      // Protege contra mudanças no desenho ao atualizar o muscle_mapper
      const provider = DefaultAnatomyProvider(style: AnatomyStyle.minimal);
      for (final gender in AnatomyGender.values) {
        final svg = await tester.runAsync(
          () => provider.getAnatomySvgRawString(gender, AnatomyView.front),
        );
        for (final muscle in [
          Muscle.upperPectoralis,
          Muscle.midLowerPectoralis,
        ]) {
          final outline = MuscleEmphasisOutline.outlineSvg(svg!, {muscle})!;
          // Lado esquerdo e direito
          expect('<path'.allMatches(outline), hasLength(2));
        }
      }
    });

    test('grupamento fora da lista conhecida não pinta nada', () {
      final intensities = MuscleMapperGroups.intensitiesOf([
        MuscleScore('Pescoço', [primary('Pescoço')]),
      ]);

      expect(intensities, isEmpty);
    });
  });

  group('Tela', () {
    tearDown(() => SettingsService().resetForTest());

    Future<void> pumpOverview(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MuscleScoreOverview(scores: scores),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('mostra o boneco de frente e de costas acima da lista', (
      tester,
    ) async {
      await pumpOverview(tester);

      expect(find.byKey(const Key('muscle_body_map_front')), findsOneWidget);
      expect(find.byKey(const Key('muscle_body_map_back')), findsOneWidget);
      expect(find.byType(MuscleScoreList), findsOneWidget);

      final front = tester.widget<MuscleMapper>(
        find.byKey(const Key('muscle_body_map_front')),
      );
      expect(front.gender, AnatomyGender.male);
      expect(front.activeMuscles, contains(Muscle.upperPectoralis));
    });

    testWidgets('usa o boneco feminino quando o perfil é feminino', (
      tester,
    ) async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('users').doc('u1').set({'sex': 'Feminino'});
      SettingsService().startForTest(firestore, uid: 'u1');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));

      await pumpOverview(tester);

      final back = tester.widget<MuscleMapper>(
        find.byKey(const Key('muscle_body_map_back')),
      );
      expect(back.gender, AnatomyGender.female);
    });
  });
}
