import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ouvre le sélecteur de fichiers du système, comme `openFile` de
/// file_selector ; les tests en donnent un autre.
typedef OpenFile = Future<XFile?> Function({
  List<XTypeGroup> acceptedTypeGroups,
});

/// Choix d'un relevé CSV dans les fichiers du téléphone (file_selector :
/// le sélecteur du système, sans permission). Ne lit que le fichier choisi.
class StatementFilePicker {
  const StatementFilePicker([OpenFile? open]) : _open = open ?? _systemOpen;

  final OpenFile _open;

  /// Types proposés : un CSV, quel que soit le type que lui donne le
  /// fournisseur de fichiers (beaucoup l'annoncent en texte ou en octets).
  static const csv = XTypeGroup(
    label: 'CSV',
    extensions: ['csv'],
    mimeTypes: [
      'text/csv',
      'text/comma-separated-values',
      'application/csv',
      'text/plain',
      'application/vnd.ms-excel',
      'application/octet-stream',
    ],
    uniformTypeIdentifiers: [
      'public.comma-separated-values-text',
      'public.plain-text',
    ],
  );

  /// Octets du relevé choisi ; null si l'utilisateur renonce. Lève
  /// [FinanceFailure.fileTooLarge] au-delà de [maxStatementBytes],
  /// [FinanceFailure.unreadableFile] quand il ne se lit pas.
  Future<Uint8List?> pickStatement() async {
    final XFile? file;
    try {
      file = await _open(acceptedTypeGroups: const [csv]);
    } on PlatformException catch (_, stackTrace) {
      Error.throwWithStackTrace(FinanceFailure.unreadableFile, stackTrace);
    }
    if (file == null) return null;
    try {
      if (await file.length() > maxStatementBytes) {
        throw FinanceFailure.fileTooLarge;
      }
      return await file.readAsBytes();
    } on FinanceFailure {
      rethrow;
    } on Exception catch (_, stackTrace) {
      Error.throwWithStackTrace(FinanceFailure.unreadableFile, stackTrace);
    }
  }

  static Future<XFile?> _systemOpen({
    List<XTypeGroup> acceptedTypeGroups = const [],
  }) => openFile(acceptedTypeGroups: acceptedTypeGroups);
}

/// Choix d'un relevé ; les tests le remplacent.
final statementFilePickerProvider = Provider<StatementFilePicker>(
  (ref) => const StatementFilePicker(),
);
