import 'package:file_selector/file_selector.dart';

Future<XFile?> pickPdf() {
  const group = XTypeGroup(
    label: 'PDF',
    extensions: <String>['pdf'],
    mimeTypes: <String>['application/pdf'],
    uniformTypeIdentifiers: <String>['com.adobe.pdf'],
  );
  return openFile(acceptedTypeGroups: <XTypeGroup>[group]);
}
