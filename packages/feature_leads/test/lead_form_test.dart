import 'package:feature_leads/feature_leads.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lead_list_bloc_test.dart' show FakeLeads;

void main() {
  testWidgets('form requires name, company and a valid Indian mobile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = FakeLeads();
    addTearDown(repo.events.close);
    await tester.pumpWidget(MaterialApp(home: LeadForm(repository: repo)));
    await tester.ensureVisible(find.text('Save lead'));
    await tester.tap(find.text('Save lead'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Enter a company'), findsOneWidget);
    expect(
      find.text('Enter a valid 10-digit Indian mobile number'),
      findsOneWidget,
    );
  });
}
