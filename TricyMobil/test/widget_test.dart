import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tricy_mobil/widgets/evolution_character.dart';
import 'package:tricy_mobil/widgets/tricy_logo.dart';

void main() {
  testWidgets('TricyLogoBadge and EvolutionCharacter render all 3 totems cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              TricyLogoBadge(size: 120),
              Row(
                children: [
                  EvolutionCharacter(
                    isFemale: false,
                    totem: 'gorilla',
                    level: 5,
                    growthFactor: 0.4,
                    levelProgress: 0.5,
                    maxHeight: 100,
                  ),
                  EvolutionCharacter(
                    isFemale: true,
                    totem: 'flamingo',
                    level: 10,
                    growthFactor: 0.8,
                    levelProgress: 0.75,
                    maxHeight: 100,
                  ),
                  EvolutionCharacter(
                    isFemale: false,
                    totem: 'summit',
                    level: 14,
                    growthFactor: 0.95,
                    levelProgress: 0.9,
                    maxHeight: 100,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(TricyLogoBadge), findsOneWidget);
    expect(find.byType(EvolutionCharacter), findsNWidgets(3));
  });
}
