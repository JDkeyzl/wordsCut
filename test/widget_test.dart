import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:words_cut/library.dart';
import 'package:words_cut/main.dart';

class MemoryLibrary extends Fake implements Library {
  MemoryLibrary(this.cards);
  final List<Clip> cards;
  @override
  Future<List<Clip>> all() async => cards;
  @override
  Future<void> classifyPending(void Function() changed) async {}
}

Clip card(String id, String body, String? category) => Clip({
  'id': id,
  'body': body,
  'category': category,
  'created': 123456,
  'draft': 0,
  'tags': '[]',
});

void main() {
  testWidgets(
    'uncategorized cards stay visible and categories filter the shelf',
    (tester) async {
      final library = MemoryLibrary([
        card('a', '收拾书桌\n1. 清空桌面', '方法步骤'),
        card('b', '这个以后再说', null),
      ]);
      await tester.pumpWidget(
        MaterialApp(home: Shelf(openLibrary: () async => library)),
      );
      await tester.pumpAndSettle();
      expect(find.text('这个以后再说'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '方法步骤'));
      await tester.pumpAndSettle();
      expect(find.text('这个以后再说'), findsNothing);
      await tester.tap(find.text('收拾书桌'));
      await tester.pumpAndSettle();
      expect(find.text('1. 清空桌面'), findsOneWidget);
      expect(find.text('复制正文'), findsOneWidget);
    },
  );
}
