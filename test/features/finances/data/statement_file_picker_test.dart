import 'package:an_ki/features/finances/data/statement_file_picker.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  StatementFilePicker pickerOf(
    Future<XFile?> Function() open, {
    void Function(List<XTypeGroup> groups)? onOpen,
  }) => StatementFilePicker(({acceptedTypeGroups = const []}) {
    onOpen?.call(acceptedTypeGroups);
    return open();
  });

  test('reads the chosen file, offering CSV files only', () async {
    List<XTypeGroup>? offered;
    final bytes = Uint8List.fromList([1, 2, 3]);
    final picker = pickerOf(
      () async => XFile.fromData(bytes, name: 'releve.csv'),
      onOpen: (groups) => offered = groups,
    );

    expect(await picker.pickStatement(), bytes);
    expect(offered, [StatementFilePicker.csv]);
    expect(StatementFilePicker.csv.extensions, ['csv']);
  });

  test('gives nothing when the user renounces', () async {
    expect(await pickerOf(() async => null).pickStatement(), isNull);
  });

  test('refuses a file too large to be a statement', () async {
    final picker = pickerOf(
      () async => XFile.fromData(Uint8List(maxStatementBytes + 1)),
    );

    await expectLater(
      picker.pickStatement(),
      throwsA(FinanceFailure.fileTooLarge),
    );
  });

  test('a picker or reading failure is an unreadable file', () async {
    await expectLater(
      pickerOf(() async => throw PlatformException(code: 'error'))
          .pickStatement(),
      throwsA(FinanceFailure.unreadableFile),
    );
    await expectLater(
      pickerOf(() async => XFile('/nowhere/releve.csv')).pickStatement(),
      throwsA(FinanceFailure.unreadableFile),
    );
  });
}
