import 'package:bnw_mobile/screens/customer/ai_chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AI chat shows welcome message, prompts, and message input', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AiChatScreen(tripContext: 'Nama trip: Sipolha')),
    );

    expect(find.text('AI Trip Assistant'), findsOneWidget);
    expect(
      find.textContaining('asisten perjalanan BNW Mobile'),
      findsOneWidget,
    );
    expect(find.text('Rekomendasi itinerary 2 hari'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
