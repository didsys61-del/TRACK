import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:track_delivery/main.dart';

void main() {
  testWidgets('TRACK app starts and shows its loading state', (tester) async {
    await tester.pumpWidget(const TrackApp());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
