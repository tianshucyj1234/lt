import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhiyi/core/ui/holo_panel.dart';

void main() {
  testWidgets('HoloBadge 能正常渲染', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: HoloBadge('自检'))),
    ));
    expect(find.text('自检'), findsOneWidget);
  });
}
